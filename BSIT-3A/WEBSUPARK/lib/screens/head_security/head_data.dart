import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:websupark/models/pass_type.dart';
import 'package:websupark/screens/head_security/head_models.dart';
import 'package:websupark/screens/head_security/head_sample_data.dart';
import 'package:websupark/services/app_services.dart';
import 'package:websupark/utils/pass_number.dart';
import 'package:websupark/utils/validators.dart';

/// Everything the head-security pages read or write in Firestore that is
/// not already in FirestoreParkingRepository.
class HeadData {
  HeadData._();

  static FirebaseFirestore get _db => FirebaseFirestore.instance;

  // ---------- Live reads ----------

  /// Violations as HeadViolation objects (newest first).
  static Stream<List<HeadViolation>> watchViolations() {
    return AppServices.parking.watchViolations().map(
      (records) => records.map(HeadViolation.fromRecord).toList(),
    );
  }

  /// Joins drivers + vehicles + vehicle_passes + parking_sessions into one
  /// live list. It re-emits whenever ANY of the four collections changes,
  /// so an add/edit/delete in Vehicle Lists reaches every other page.
  static Stream<List<HeadVehicle>> watchVehicles() {
    late final StreamController<List<HeadVehicle>> controller;
    final subscriptions = <StreamSubscription<dynamic>>[];

    QuerySnapshot<Map<String, dynamic>>? drivers;
    QuerySnapshot<Map<String, dynamic>>? vehicles;
    QuerySnapshot<Map<String, dynamic>>? passes;
    QuerySnapshot<Map<String, dynamic>>? sessions;

    void emit() {
      if (drivers == null ||
          vehicles == null ||
          passes == null ||
          sessions == null) {
        return;
      }
      controller.add(_buildVehicles(drivers!, vehicles!, passes!, sessions!));
    }

    controller = StreamController<List<HeadVehicle>>.broadcast(
      onListen: () {
        subscriptions.addAll([
          _db.collection('drivers').snapshots().listen((s) {
            drivers = s;
            emit();
          }, onError: controller.addError),
          _db.collection('vehicles').snapshots().listen((s) {
            vehicles = s;
            emit();
          }, onError: controller.addError),
          _db.collection('vehicle_passes').snapshots().listen((s) {
            passes = s;
            emit();
          }, onError: controller.addError),
          _db.collection('parking_sessions').snapshots().listen((s) {
            sessions = s;
            emit();
          }, onError: controller.addError),
        ]);
      },
      onCancel: () async {
        for (final s in subscriptions) {
          await s.cancel();
        }
        subscriptions.clear();
      },
    );
    return controller.stream;
  }

  static List<HeadVehicle> _buildVehicles(
    QuerySnapshot<Map<String, dynamic>> driverSnap,
    QuerySnapshot<Map<String, dynamic>> vehicleSnap,
    QuerySnapshot<Map<String, dynamic>> passSnap,
    QuerySnapshot<Map<String, dynamic>> sessionSnap,
  ) {
    final drivers = {for (final d in driverSnap.docs) d.id: d.data()};
    final sessions = {for (final s in sessionSnap.docs) s.id: s.data()};

    // One pass per vehicle: if there are several, keep the latest expiry.
    final passByVehicle = <String, Map<String, dynamic>>{};
    final passIdByVehicle = <String, String>{};
    for (final p in passSnap.docs) {
      final data = p.data();
      final vehicleId = data['vehicleId'] as String?;
      if (vehicleId == null) continue;
      final current = passByVehicle[vehicleId];
      final newDate = timestampToDate(data['validUntil']) ?? DateTime(1970);
      final oldDate = current == null
          ? DateTime(1969)
          : (timestampToDate(current['validUntil']) ?? DateTime(1970));
      if (current == null || newDate.isAfter(oldDate)) {
        passByVehicle[vehicleId] = data;
        passIdByVehicle[vehicleId] = p.id;
      }
    }

    final result = <HeadVehicle>[];
    for (final v in vehicleSnap.docs) {
      final data = v.data();
      final driverId = (data['driverId'] as String?) ?? '';
      final driver = drivers[driverId];
      final pass = passByVehicle[v.id];
      final session = sessions[v.id];
      final typeName = pass?['passType'] as String?;
      final sessionActive = session?['status'] == 'active';

      result.add(
        HeadVehicle(
          vehicleId: v.id,
          driverId: driverId,
          driverName: (driver?['fullName'] as String?) ?? 'Unknown driver',
          mobile: (driver?['mobileNumber'] as String?) ?? '-',
          plate: (data['plateNumber'] as String?) ?? '-',
          makeModel: (data['makeModel'] as String?) ?? '-',
          color: (data['color'] as String?) ?? '-',
          passNumber: passIdByVehicle[v.id] ?? '-',
          passType: typeName == null
              ? null
              : PassType.values.asNameMap()[typeName],
          assignedAreaId: pass?['assignedAreaId'] as String?,
          assignedSlot: pass?['assignedSlot'] as String?,
          validUntil: timestampToDate(pass?['validUntil']),
          passStatus: (pass?['status'] as String?) ?? 'active',
          purpose: pass?['purpose'] as String?,
          inside: data['gateStatus'] == 'inside',
          sessionActive: sessionActive,
          enteredAt: timestampToDate(session?['enteredAt']),
          exitedAt: timestampToDate(session?['exitedAt']),
          currentAreaId: session?['currentAreaId'] as String?,
          currentSlotId: session?['currentSlotId'] as String?,
        ),
      );
    }

    result.sort((a, b) => a.plate.toLowerCase().compareTo(b.plate.toLowerCase()));
    return result;
  }

  static Stream<List<OutsideRecord>> watchOutside() {
    return _db.collection('outside_vehicle_sessions').snapshots().map((snap) {
      final list = snap.docs.map(OutsideRecord.fromDocument).toList();
      list.sort((a, b) {
        final x = a.entryAt ?? DateTime.now();
        final y = b.entryAt ?? DateTime.now();
        return y.compareTo(x); // newest first
      });
      return list;
    });
  }

  // ---------- Vehicle CRUD (driver + vehicle + pass together) ----------

  /// Creates (existing == null) or updates one registered vehicle.
  /// The three documents are written in ONE batch, so they are saved
  /// together or not at all.
  static Future<void> saveVehicle(
    VehicleInput input, {
    HeadVehicle? existing,
    required List<HeadVehicle> all,
  }) async {
    // A NEW pass number must follow the format of its pass type.
    if (existing == null || existing.passNumber == '-') {
      final problem = validatePassNumberForType(
        input.passNumber,
        input.passType,
      );
      if (problem != null) throw StateError(problem);
    }

    final plateKey = normalizePlate(input.plate);
    final plateTaken = all.any(
      (v) => v.plateKey == plateKey && v.vehicleId != existing?.vehicleId,
    );
    if (plateTaken) {
      throw StateError('Plate ${input.plate} is already registered.');
    }

    final hasParking = input.passType.hasParkingPrivilege;
    final slotTaken =
        hasParking &&
        input.slotId != null &&
        all.any(
          (v) =>
              v.assignedSlot == input.slotId &&
              v.vehicleId != existing?.vehicleId,
        );
    if (slotTaken) {
      throw StateError('Slot ${input.slotId} is already assigned to another pass.');
    }

    final passData = <String, dynamic>{
      'passType': input.passType.name,
      'assignedAreaId': hasParking ? input.areaId : null,
      'assignedSlot': hasParking ? input.slotId : null,
      'validUntil': Timestamp.fromDate(input.validUntil),
      'status': 'active',
      'purpose': hasParking ? null : input.purpose,
    };

    final batch = _db.batch();

    if (existing == null) {
      final passRef = _db.collection('vehicle_passes').doc(input.passNumber);
      if ((await passRef.get()).exists) {
        throw StateError('Pass ${input.passNumber} already exists.');
      }
      final driverRef = _db.collection('drivers').doc();
      final vehicleRef = _db.collection('vehicles').doc();

      batch.set(driverRef, {
        'fullName': input.driverName,
        'mobileNumber': input.mobile,
        'isSample': false,
        'createdAt': FieldValue.serverTimestamp(),
      });
      batch.set(vehicleRef, {
        'plateNumber': input.plate,
        'makeModel': input.makeModel,
        'color': input.color,
        'driverId': driverRef.id,
        'gateStatus': 'outside',
        'gateStatusUpdatedAt': FieldValue.serverTimestamp(),
        'createdAt': FieldValue.serverTimestamp(),
      });
      batch.set(passRef, {
        ...passData,
        'vehicleId': vehicleRef.id,
        'createdAt': FieldValue.serverTimestamp(),
      });
    } else {
      final changesLiveData =
          existing.sessionActive &&
          (normalizePlate(existing.plate) != plateKey ||
              existing.passType != input.passType ||
              existing.assignedAreaId != input.areaId ||
              existing.assignedSlot != input.slotId);
      if (changesLiveData) {
        throw StateError(
          'This vehicle is inside the campus. Record its exit before '
          'changing the plate, pass type or parking assignment.',
        );
      }

      if (existing.driverId.isNotEmpty) {
        batch.update(_db.collection('drivers').doc(existing.driverId), {
          'fullName': input.driverName,
          'mobileNumber': input.mobile,
        });
      }
      batch.update(_db.collection('vehicles').doc(existing.vehicleId), {
        'plateNumber': input.plate,
        'makeModel': input.makeModel,
        'color': input.color,
      });
      if (existing.passNumber == '-') {
        batch.set(_db.collection('vehicle_passes').doc(input.passNumber), {
          ...passData,
          'vehicleId': existing.vehicleId,
          'createdAt': FieldValue.serverTimestamp(),
        });
      } else {
        batch.update(
          _db.collection('vehicle_passes').doc(existing.passNumber),
          passData,
        );
      }
    }

    await batch.commit();
  }

  static Future<void> deleteVehicle(HeadVehicle vehicle) async {
    if (vehicle.sessionActive || vehicle.inside) {
      throw StateError(
        'This vehicle is currently inside. Record its exit first, then delete it.',
      );
    }

    final passes = await _db
        .collection('vehicle_passes')
        .where('vehicleId', isEqualTo: vehicle.vehicleId)
        .get();
    final sameDriver = vehicle.driverId.isEmpty
        ? null
        : await _db
              .collection('vehicles')
              .where('driverId', isEqualTo: vehicle.driverId)
              .get();

    final batch = _db.batch();
    for (final p in passes.docs) {
      batch.delete(p.reference);
    }
    batch.delete(_db.collection('vehicles').doc(vehicle.vehicleId));
    // Remove the driver only if this was their last vehicle.
    if (sameDriver != null && sameDriver.docs.length <= 1) {
      batch.delete(_db.collection('drivers').doc(vehicle.driverId));
    }
    await batch.commit();
  }

  // ---------- Outside vehicle CRUD ----------

  static Future<void> addOutside({
    required String plate,
    required String category,
    required String purpose,
    required String destination,
  }) async {
    await AppServices.parking.recordOutsideVehicleEntry(
      plate: plate,
      category: category,
      purpose: purpose,
      destination: destination,
    );
  }

  static Future<void> updateOutside(
    String id, {
    required String plate,
    required String category,
    required String purpose,
    required String destination,
  }) {
    return _db.collection('outside_vehicle_sessions').doc(id).update({
      'plate': plate,
      'category': category,
      'purpose': purpose,
      'destination': destination,
    });
  }

  static Future<void> deleteOutside(String id) {
    return _db.collection('outside_vehicle_sessions').doc(id).delete();
  }

  // ---------- Violation status ----------

  static Future<void> updateViolationStatus(
    String incidentId,
    ViolationStatus status,
  ) {
    return _db.collection('violations').doc(incidentId).update({
      'status': status.name,
      'statusUpdatedAt': FieldValue.serverTimestamp(),
      'statusUpdatedBy': FirebaseAuth.instance.currentUser?.uid,
    });
  }
}

/// Turns Firestore errors into a sentence a person can understand.
String friendlyError(Object error) {
  if (error is FirebaseException && error.code == 'permission-denied') {
    return 'Permission denied. Publish the updated Firestore rules, then try again.';
  }
  if (error is StateError) return error.message;
  return error.toString();
}