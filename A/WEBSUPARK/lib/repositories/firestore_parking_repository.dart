import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:websupark/data/sample_parking_areas.dart';
import 'package:websupark/models/pass_type.dart';
import 'package:flutter/foundation.dart';

class ParkingSlot {
  const ParkingSlot({
    required this.slotId,
    required this.areaId,
    required this.status,
    required this.countsTowardCapacity,
    this.plate,
    this.passNumber,
    this.vehicleId,
    this.sessionId,
  });

  final String slotId;
  final String areaId;
  final String status;
  final bool countsTowardCapacity;
  final String? plate;
  final String? passNumber;
  final String? vehicleId;
  final String? sessionId;

  factory ParkingSlot.fromDocument(
    QueryDocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data();

    return ParkingSlot(
      slotId: data['slotId'] as String,
      areaId: data['areaId'] as String,
      status: data['status'] as String,
      countsTowardCapacity: data['countsTowardCapacity'] as bool,
      plate: data['plate'] as String?,
      passNumber: data['passNumber'] as String?,
      vehicleId: data['vehicleId'] as String?,
      sessionId: data['sessionId'] as String?,
    );
  }
}

class ParkingActivity {
  const ParkingActivity({
    required this.type,
    required this.vehicleId,
    required this.plate,
    required this.passNumber,
    required this.areaId,
    required this.slotId,
    required this.occurredAt,
  });

  final String type;
  final String vehicleId;
  final String plate;
  final String passNumber;
  final String? areaId;
  final String? slotId;
  final DateTime? occurredAt;

  factory ParkingActivity.fromDocument(
    QueryDocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data();
    final type = data['type'] as String;

    if (type != 'entry' && type != 'exit') {
      throw StateError('Unknown parking activity type: $type');
    }

    final timestamp = data['occurredAt'];

    return ParkingActivity(
      type: type,
      vehicleId: data['vehicleId'] as String,
      plate: data['plate'] as String,
      passNumber: data['passNumber'] as String,
      areaId: data['areaId'] as String?,
      slotId: data['slotId'] as String?,
      occurredAt: timestamp is Timestamp ? timestamp.toDate() : null,
    );
  }

  String get timeLabel {
    final time = occurredAt;
    if (time == null) return 'Just now';

    final local = time.toLocal();
    return '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
  }
}

class ParkingViolationRecord {
  const ParkingViolationRecord({
    required this.id,
    required this.plate,
    required this.type,
    required this.observedAreaId,
    required this.status,
    this.assignedAreaId,
    this.guardName,
    this.notes,
    this.reportedAt,
  });

  final String id;
  final String plate;
  final String type;
  final String observedAreaId;
  final String status;
  final String? assignedAreaId;
  final String? guardName;
  final String? notes;
  final DateTime? reportedAt;

  factory ParkingViolationRecord.fromDocument(
    QueryDocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data();
    final timestamp = data['reportedAt'];

    return ParkingViolationRecord(
      id: document.id,
      plate: data['plate'] as String,
      type: data['violationType'] as String,
      assignedAreaId: data['assignedAreaId'] as String?,
      observedAreaId: data['observedAreaId'] as String,
      guardName: data['guardName'] as String?,
      notes: data['notes'] as String?,
      status: data['status'] as String,
      reportedAt: timestamp is Timestamp ? timestamp.toDate() : null,
    );
  }
}

class FirestoreParkingRepository {
  FirestoreParkingRepository({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  Future<void> debugProbe({
    required String passNumber,
    required String vehicleId,
  }) async {
    Future<void> probe(String name, Future<void> Function() run) async {
      try {
        await run();
        debugPrint('PROBE $name: OK');
      } on FirebaseException catch (e) {
        debugPrint('PROBE $name: DENIED (${e.code})');
      }
    }

    // Same fields recordEntry writes. 'outside' matches this vehicle's
    // current state (no open entry), so nothing real changes.
    await probe('vehicles.gateStatus', () {
      return _firestore.collection('vehicles').doc(vehicleId).update({
        'gateStatus': 'outside',
        'gateStatusUpdatedAt': FieldValue.serverTimestamp(),
      });
    });

    // Rewrites the slot's own current values, so nothing real changes.
    final pass = await _firestore
        .collection('vehicle_passes')
        .doc(passNumber.trim())
        .get();
    final slotId = pass.data()?['assignedSlot'] as String?;
    if (slotId != null) {
      final slot = (await _slots.doc(slotId).get()).data()!;
      await probe('parking_slots.update', () {
        return _slots.doc(slotId).update({
          'status': slot['status'],
          'countsTowardCapacity': slot['countsTowardCapacity'],
          'updatedAt': FieldValue.serverTimestamp(),
        });
      });
    }
  }

  Future<void> debugProbeExit({required String vehicleId}) async {
    Future<void> probe(String name, Future<void> Function() run) async {
      try {
        await run();
        debugPrint('PROBE $name: OK');
      } on FirebaseException catch (e) {
        debugPrint('PROBE $name: DENIED (${e.code})');
      }
    }

    final session = (await _sessions.doc(vehicleId).get()).data();
    if (session == null) {
      debugPrint('PROBE: no session found for $vehicleId');
      return;
    }

    // Vehicle is currently inside, so 'inside' changes nothing real.
    await probe('vehicles.gateStatus', () {
      return _firestore.collection('vehicles').doc(vehicleId).update({
        'gateStatus': 'inside',
        'gateStatusUpdatedAt': FieldValue.serverTimestamp(),
      });
    });

    final slotId = session['currentSlotId'] as String?;
    if (slotId != null) {
      final slot = (await _slots.doc(slotId).get()).data()!;
      await probe('parking_slots.update', () {
        return _slots.doc(slotId).update({
          'status': slot['status'],
          'countsTowardCapacity': slot['countsTowardCapacity'],
          'updatedAt': FieldValue.serverTimestamp(),
        });
      });
    }

    await probe('parking_sessions.update', () {
      return _sessions.doc(vehicleId).update({'status': session['status']});
    });
  }

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _slots =>
      _firestore.collection('parking_slots');

  CollectionReference<Map<String, dynamic>> get _sessions =>
      _firestore.collection('parking_sessions');

  CollectionReference<Map<String, dynamic>> get _violations =>
      _firestore.collection('violations');

  CollectionReference<Map<String, dynamic>> get _activity =>
      _firestore.collection('parking_activity');

  CollectionReference<Map<String, dynamic>> get _outsideSessions =>
      _firestore.collection('outside_vehicle_sessions');

  Stream<int> watchOutsideVehiclesOnSiteCount() {
    return _outsideSessions
        .where('status', isEqualTo: 'active')
        .snapshots()
        .map((snapshot) => snapshot.size);
  }

  Future<String> recordOutsideVehicleEntry({
    required String plate,
    required String category,
    required String purpose,
    required String destination,
  }) async {
    final document = _outsideSessions.doc();

    await document.set({
      'plate': plate,
      'category': category,
      'purpose': purpose,
      'destination': destination,
      'status': 'active',
      'entryAt': FieldValue.serverTimestamp(),
      'exitAt': null,
    });

    return document.id;
  }

  Future<void> recordOutsideVehicleExit(String documentId) async {
    await _outsideSessions.doc(documentId).update({
      'status': 'exited',
      'exitAt': FieldValue.serverTimestamp(),
    });
  }

  Stream<List<ParkingViolationRecord>> watchViolations() {
    return _violations
        .orderBy('reportedAt', descending: true)
        .snapshots()
        .map(
          (snapshot) =>
              snapshot.docs.map(ParkingViolationRecord.fromDocument).toList(),
        );
  }

  Future<bool> hasOpenEntry(String vehicleId) async {
    final session = await _sessions.doc(vehicleId).get();
    return session.exists && session.data()?['status'] == 'active';
  }

  Stream<int> watchActiveVehicleCount() {
    return _sessions
        .where('status', isEqualTo: 'active')
        .snapshots()
        .map((snapshot) => snapshot.size);
  }

  Stream<int> watchActiveYellowPassCount() {
    return _sessions
        .where('status', isEqualTo: 'active')
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .where((doc) => doc.data()['passType'] == 'withoutParking')
              .length,
        );
  }

  Stream<int> watchRegisteredVehicleCount() {
    return _firestore
        .collection('vehicles')
        .snapshots()
        .map((snapshot) => snapshot.size);
  }

  Stream<int> watchViolationCount() {
    return _violations.snapshots().map((snapshot) => snapshot.size);
  }

  Stream<int> watchVehiclesOutsideCount() {
    return _firestore
        .collection('vehicles')
        .where('gateStatus', isEqualTo: 'outside')
        .snapshots()
        .map((snapshot) => snapshot.size);
  }

  Stream<List<ParkingSlot>> watchAllSlots() {
    return _slots.snapshots().map(
      (snapshot) => snapshot.docs.map(ParkingSlot.fromDocument).toList(),
    );
  }

  Stream<List<ParkingActivity>> watchRecentActivity({int limit = 20}) {
    return _activity
        .orderBy('occurredAt', descending: true)
        .limit(limit)
        .snapshots()
        .map(
          (snapshot) =>
              snapshot.docs.map(ParkingActivity.fromDocument).toList(),
        );
  }

  /// Gate events since a moment in time (used for "today" and the 14-day
  /// history). One range filter + the same field for ordering, so Firestore
  /// needs no extra index.
  Stream<List<ParkingActivity>> watchActivitySince(DateTime since) {
    return _activity
        .where('occurredAt', isGreaterThanOrEqualTo: Timestamp.fromDate(since))
        .orderBy('occurredAt', descending: true)
        .snapshots()
        .map(
          (snapshot) =>
              snapshot.docs.map(ParkingActivity.fromDocument).toList(),
        );
  }

  Future<void> recordEntry({
    required String passNumber,
    required String vehicleId,
    required String plate,
  }) async {
    final passRef = _firestore
        .collection('vehicle_passes')
        .doc(passNumber.trim());
    final sessionRef = _sessions.doc(vehicleId);
    final activityRef = _activity.doc();

    await _firestore.runTransaction((transaction) async {
      final passSnapshot = await transaction.get(passRef);
      final sessionSnapshot = await transaction.get(sessionRef);

      if (!passSnapshot.exists) {
        throw StateError('The vehicle pass was not found.');
      }

      final pass = passSnapshot.data()!;
      if (pass['vehicleId'] != vehicleId) {
        throw StateError('The pass does not belong to this vehicle.');
      }
      if (pass['status'] != 'active') {
        throw StateError('The pass is not active.');
      }

      final validUntil = pass['validUntil'];
      if (validUntil is! Timestamp ||
          DateTime.now().isAfter(validUntil.toDate())) {
        throw StateError('The pass has expired or has an invalid expiry date.');
      }

      if (sessionSnapshot.exists &&
          sessionSnapshot.data()?['status'] == 'active') {
        throw StateError('This vehicle already has an active entry.');
      }

      final passType = PassType.values.byName(pass['passType'] as String);
      final isParkingPass = passType.hasParkingPrivilege;

      DocumentReference<Map<String, dynamic>>? slotRef;
      DocumentSnapshot<Map<String, dynamic>>? slotSnapshot;
      String? areaId;
      String? slotId;

      if (isParkingPass) {
        areaId = pass['assignedAreaId'] as String?;
        slotId = pass['assignedSlot'] as String?;

        if (areaId == null || slotId == null) {
          throw StateError('The parking pass has no assigned area or slot.');
        }

        final matchingAreas = sampleParkingAreas.where(
          (area) => area.id == areaId,
        );
        if (matchingAreas.isEmpty ||
            !matchingAreas.first.allowedPassTypes.contains(passType)) {
          throw StateError(
            'This pass type is not allowed in its assigned area.',
          );
        }

        slotRef = _slots.doc(slotId);
        slotSnapshot = await transaction.get(slotRef);

        if (!slotSnapshot.exists) {
          throw StateError('The assigned slot does not exist in Firestore.');
        }

        final slot = slotSnapshot.data()!;
        if (slot['areaId'] != areaId || slot['slotId'] != slotId) {
          throw StateError(
            'The assigned slot does not match the assigned area.',
          );
        }
        if (slot['status'] != 'available') {
          throw StateError('The assigned slot is not available.');
        }
      }

      // All transaction reads are complete before the writes begin.
      if (isParkingPass) {
        transaction.update(slotRef!, {
          'status': 'occupied',
          'plate': plate,
          'passNumber': passNumber,
          'vehicleId': vehicleId,
          'sessionId': vehicleId,
          'countsTowardCapacity': true,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }

      transaction.set(sessionRef, {
        'vehicleId': vehicleId,
        'plate': plate,
        'passNumber': passNumber,
        'passType': passType.name,
        'status': 'active',
        'assignedAreaId': areaId,
        'assignedSlot': slotId,
        'currentAreaId': areaId,
        'currentSlotId': slotId,
        'countsTowardCapacity': isParkingPass,
        'enteredAt': FieldValue.serverTimestamp(),
        'exitedAt': null,
      });

      transaction.update(_firestore.collection('vehicles').doc(vehicleId), {
        'gateStatus': 'inside',
        'gateStatusUpdatedAt': FieldValue.serverTimestamp(),
      });

      transaction.set(activityRef, {
        'type': 'entry',
        'vehicleId': vehicleId,
        'plate': plate,
        'passNumber': passNumber.trim(),
        'areaId': areaId,
        'slotId': slotId,
        'occurredAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> recordExit({required String vehicleId}) async {
    final sessionRef = _sessions.doc(vehicleId);
    final activityRef = _activity.doc();

    await _firestore.runTransaction((transaction) async {
      final sessionSnapshot = await transaction.get(sessionRef);

      if (!sessionSnapshot.exists ||
          sessionSnapshot.data()?['status'] != 'active') {
        throw StateError('This vehicle has no active entry to exit.');
      }

      final session = sessionSnapshot.data()!;
      final slotId = session['currentSlotId'] as String?;
      DocumentReference<Map<String, dynamic>>? slotRef;
      DocumentSnapshot<Map<String, dynamic>>? slotSnapshot;
      final areaId =
          (session['currentAreaId'] as String?) ??
          (session['assignedAreaId'] as String?);

      if (slotId != null) {
        slotRef = _slots.doc(slotId);
        slotSnapshot = await transaction.get(slotRef);

        if (!slotSnapshot.exists ||
            slotSnapshot.data()?['vehicleId'] != vehicleId) {
          throw StateError('The vehicle’s active slot could not be verified.');
        }
      }

      if (slotRef != null) {
        transaction.update(slotRef, {
          'status': 'available',
          'plate': null,
          'passNumber': null,
          'vehicleId': null,
          'sessionId': null,
          'countsTowardCapacity': false,
          'incidentRef': null,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }

      transaction.update(sessionRef, {
        'status': 'exited',
        'currentAreaId': null,
        'currentSlotId': null,
        'countsTowardCapacity': false,
        'exitedAt': FieldValue.serverTimestamp(),
      });

      transaction.update(_firestore.collection('vehicles').doc(vehicleId), {
        'gateStatus': 'outside',
        'gateStatusUpdatedAt': FieldValue.serverTimestamp(),
      });

      transaction.set(activityRef, {
        'type': 'exit',
        'vehicleId': vehicleId,
        'plate': session['plate'] as String,
        'passNumber': session['passNumber'] as String,
        'areaId': areaId,
        'slotId': slotId,
        'occurredAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> reportMismatch({
    required String vehicleId,
    required String observedAreaId,
    required String observedSlotId,
    required String incidentRef,
    required String violationType,
    required String guardUid,
    required String guardName,
    String? guardUnit,
    int? offenseNumber,
    int? photoCount,
    String? checkId,
    String? notes,
  }) async {
    final sessionRef = _sessions.doc(vehicleId);
    final observedSlotRef = _slots.doc(observedSlotId);
    final violationRef = _violations.doc(incidentRef);

    await _firestore.runTransaction((transaction) async {
      final sessionSnapshot = await transaction.get(sessionRef);
      final observedSlotSnapshot = await transaction.get(observedSlotRef);

      if (!sessionSnapshot.exists ||
          sessionSnapshot.data()?['status'] != 'active') {
        throw StateError('The vehicle has no active entry to report.');
      }
      if (!observedSlotSnapshot.exists) {
        throw StateError('The observed slot does not exist in Firestore.');
      }

      final session = sessionSnapshot.data()!;
      final observedSlot = observedSlotSnapshot.data()!;
      final countsTowardCapacity =
          session['countsTowardCapacity'] as bool? ?? false;
      final previousSlotId = session['currentSlotId'] as String?;

      DocumentReference<Map<String, dynamic>>? previousSlotRef;
      DocumentSnapshot<Map<String, dynamic>>? previousSlotSnapshot;

      if (previousSlotId != null && previousSlotId != observedSlotId) {
        previousSlotRef = _slots.doc(previousSlotId);
        previousSlotSnapshot = await transaction.get(previousSlotRef);
      }

      if (observedSlot['areaId'] != observedAreaId ||
          observedSlot['slotId'] != observedSlotId) {
        throw StateError('The observed slot does not belong to that area.');
      }

      if (observedSlot['status'] != 'available' &&
          observedSlot['vehicleId'] != vehicleId) {
        throw StateError(
          'The observed slot is already assigned to another vehicle.',
        );
      }

      if (previousSlotRef != null &&
          (previousSlotSnapshot == null ||
              !previousSlotSnapshot.exists ||
              previousSlotSnapshot.data()?['vehicleId'] != vehicleId)) {
        throw StateError(
          'The vehicle’s previously assigned slot could not be verified.',
        );
      }

      // Release the previous slot if the vehicle was moved to another slot.
      if (previousSlotRef != null) {
        transaction.update(previousSlotRef, {
          'status': 'available',
          'plate': null,
          'passNumber': null,
          'vehicleId': null,
          'sessionId': null,
          'countsTowardCapacity': false,
          'incidentRef': null,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }

      transaction.update(observedSlotRef, {
        'status': 'mismatch',
        'plate': session['plate'],
        'passNumber': session['passNumber'],
        'vehicleId': vehicleId,
        'sessionId': vehicleId,
        'countsTowardCapacity': countsTowardCapacity,
        'incidentRef': incidentRef,
        'updatedAt': FieldValue.serverTimestamp(),
      });

      transaction.update(sessionRef, {
        'currentAreaId': observedAreaId,
        'currentSlotId': observedSlotId,
        'lastIncidentRef': incidentRef,
      });

      transaction.set(violationRef, {
        'vehicleId': vehicleId,
        'plate': session['plate'],
        'passNumber': session['passNumber'],
        'passType': session['passType'],
        'assignedAreaId': session['assignedAreaId'],
        'assignedSlot': session['assignedSlot'],
        'observedAreaId': observedAreaId,
        'observedSlotId': observedSlotId,
        'countsTowardCapacity': countsTowardCapacity,
        'violationType': violationType,
        'guardUid': guardUid,
        'guardName': guardName,
        'guardUnit': guardUnit,
        'offenseNumber': offenseNumber,
        'photoCount': photoCount,
        'checkId': checkId,
        'notes': notes,
        'status': 'pending',
        'reportedAt': FieldValue.serverTimestamp(),
      });
    });
  }
}
