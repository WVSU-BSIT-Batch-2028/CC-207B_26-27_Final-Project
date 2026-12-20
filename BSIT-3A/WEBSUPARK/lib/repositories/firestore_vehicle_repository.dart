
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:websupark/models/driver.dart';
import 'package:websupark/models/pass_type.dart';
import 'package:websupark/models/vehicle.dart';
import 'package:websupark/models/vehicle_pass.dart';
import 'package:websupark/models/vehicle_record.dart';
import 'package:websupark/repositories/vehicle_repository.dart';
import 'package:websupark/utils/pass_number.dart';

class FirestoreVehicleRepository implements VehicleRepository {
  FirestoreVehicleRepository({
    FirebaseFirestore? firestore,
  }) : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  @override
  Future<VehicleRecord?> findByPassNumber(String passNumber) async {
    try {
      debugPrint('========== FIND VEHICLE BY PASS ==========');
      debugPrint('Pass number: $passNumber');

      final normalizedPassNumber = normalizePassNumber(passNumber);
      debugPrint('Normalized pass number: $normalizedPassNumber');

      final passSnapshot = await _firestore
          .collection('vehicle_passes')
          .doc(normalizedPassNumber)
          .get();

      debugPrint('Pass document exists: ${passSnapshot.exists}');

      if (!passSnapshot.exists) return null;

      final passData = passSnapshot.data()!;
      final vehicleId = passData['vehicleId'] as String;

      debugPrint('Linked vehicle ID: $vehicleId');

      final vehicleSnapshot = await _firestore
          .collection('vehicles')
          .doc(vehicleId)
          .get();

      debugPrint('Vehicle document exists: ${vehicleSnapshot.exists}');

      if (!vehicleSnapshot.exists) return null;

      final vehicleData = vehicleSnapshot.data()!;
      final driverId = vehicleData['driverId'] as String;

      debugPrint('Linked driver ID: $driverId');

      return await _buildVehicleRecord(
        passSnapshot: passSnapshot,
        vehicleSnapshot: vehicleSnapshot,
        driverId: driverId,
      );

    } catch (e, stackTrace) {
      debugPrint('ERROR finding vehicle by pass: $e');
      debugPrintStack(stackTrace: stackTrace);
      rethrow;
    }
  }

  @override
  Future<VehicleRecord?> findByDriverId(String driverId) async {
    try {
      debugPrint('========== FIND VEHICLE BY DRIVER ==========');
      debugPrint('Searching vehicle for driverId: $driverId');

      final vehicleQuery = await _firestore
          .collection('vehicles')
          .where('driverId', isEqualTo: driverId)
          .limit(1)
          .get();

      debugPrint('Vehicles found: ${vehicleQuery.docs.length}');

      if (vehicleQuery.docs.isEmpty) {
        debugPrint('No vehicle found for driverId: $driverId');
        return null;
      }

      final vehicleSnapshot = vehicleQuery.docs.first;
      final vehicleId = vehicleSnapshot.id;

      debugPrint('Vehicle document ID: $vehicleId');

      final passQuery = await _firestore
          .collection('vehicle_passes')
          .where('vehicleId', isEqualTo: vehicleId)
          .limit(1)
          .get();

      debugPrint('Passes found: ${passQuery.docs.length}');

      if (passQuery.docs.isEmpty) {
        debugPrint('No pass found for vehicleId: $vehicleId');
        return null;
      }

      final passSnapshot = passQuery.docs.first;

      debugPrint('Pass document ID: ${passSnapshot.id}');

      final record = await _buildVehicleRecord(
        passSnapshot: passSnapshot,
        vehicleSnapshot: vehicleSnapshot,
        driverId: driverId,
      );

      debugPrint(
        'Vehicle record successfully built: ${record != null}',
      );

      return record;
    } catch (e, stackTrace) {
      debugPrint('ERROR finding vehicle by driver: $e');
      debugPrintStack(stackTrace: stackTrace);
      rethrow;
    }
  }

  Future<VehicleRecord?> _buildVehicleRecord({
    required DocumentSnapshot<Map<String, dynamic>> passSnapshot,
    required DocumentSnapshot<Map<String, dynamic>> vehicleSnapshot,
    required String driverId,
  }) async {
    try {
      debugPrint('========== BUILD VEHICLE RECORD ==========');

      final passData = passSnapshot.data();
      final vehicleData = vehicleSnapshot.data();

      if (passData == null || vehicleData == null) {
        debugPrint('Pass or vehicle data is null.');
        return null;
      }

      debugPrint('Loading driver document: $driverId');

      final driverSnapshot =
          await _firestore.collection('drivers').doc(driverId).get();

      debugPrint('Driver document exists: ${driverSnapshot.exists}');

      if (!driverSnapshot.exists) {
        debugPrint('Driver document not found: $driverId');
        return null;
      }

      final driverData = driverSnapshot.data();

      if (driverData == null) {
        debugPrint('Driver data is null.');
        return null;
      }

      debugPrint('Driver data: $driverData');
      debugPrint('Vehicle data: $vehicleData');
      debugPrint('Pass data: $passData');

      final driver = Driver(
        id: driverSnapshot.id,
        fullName: driverData['fullName'] as String,
        mobileNumber: driverData['mobileNumber'] as String,
        isSample: driverData['isSample'] as bool? ?? false,
      );

      final vehicle = Vehicle(
        id: vehicleSnapshot.id,
        plateNumber: vehicleData['plateNumber'] as String,
        makeModel: vehicleData['makeModel'] as String,
        color: vehicleData['color'] as String,
        driverId: driverId,
      );

      final pass = VehiclePass(
        passNumber: passSnapshot.id,
        vehicleId: vehicleSnapshot.id,
        passType: PassType.values.byName(
          passData['passType'] as String,
        ),
        assignedAreaId: passData['assignedAreaId'] as String?,
        assignedSlot: passData['assignedSlot'] as String?,
        validUntil: (passData['validUntil'] as Timestamp).toDate(),
        status: PassStatus.values.byName(
          passData['status'] as String,
        ),
      );

      debugPrint('Vehicle record built successfully.');

      return VehicleRecord(
        driver: driver,
        vehicle: vehicle,
        pass: pass,
      );
    } catch (e, stackTrace) {
      debugPrint('ERROR building vehicle record: $e');
      debugPrintStack(stackTrace: stackTrace);
      rethrow;
    }
  }

    @override
  Future<void> updateDriverMobileNumber({
    required String driverId,
    required String mobileNumber,
  }) async {
    try {
      await _firestore.collection('drivers').doc(driverId).update({
        'mobileNumber': mobileNumber,
      });

      debugPrint('Driver mobile number updated: $driverId');
    } catch (e, stackTrace) {
      debugPrint('ERROR updating driver mobile number: $e');
      debugPrintStack(stackTrace: stackTrace);
      rethrow;
    }
  }

  @override
  Future<void> updateVehicleColor({
    required String vehicleId,
    required String color,
  }) async {
    try {
      await _firestore.collection('vehicles').doc(vehicleId).update({
        'color': color,
      });

      debugPrint('Vehicle color updated: $vehicleId');
    } catch (e, stackTrace) {
      debugPrint('ERROR updating vehicle color: $e');
      debugPrintStack(stackTrace: stackTrace);
      rethrow;
    }
  }


}
