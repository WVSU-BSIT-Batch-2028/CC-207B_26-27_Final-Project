import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:websupark/models/pass_type.dart';

/// Everything the Parking Monitoring page shows about one parked vehicle.
class ParkedVehicleInfo {
  const ParkedVehicleInfo({
    required this.plate,
    required this.passNumber,
    this.passTypeLabel,
    this.makeModel,
    this.color,
    this.driverName,
    this.driverMobile,
    this.enteredAt,
  });

  final String plate;
  final String passNumber;
  final String? passTypeLabel;
  final String? makeModel;
  final String? color;
  final String? driverName;
  final String? driverMobile;
  final DateTime? enteredAt;
}

/// Reads the extra details of a parked vehicle from Firestore.
///
/// A parking slot only stores the plate, pass number and vehicle ID.
/// The rest lives in other collections:
///   parking_sessions/{vehicleId}  -> pass type, entry time
///   vehicles/{vehicleId}          -> make/model, color, driverId
///   drivers/{driverId}            -> full name, mobile number
/// Head security and guards can already read all three collections.
class ParkedVehicleLookup {
  ParkedVehicleLookup._();

  static Future<ParkedVehicleInfo> fetch({
    required String vehicleId,
    required String plate,
    required String passNumber,
  }) async {
    final db = FirebaseFirestore.instance;

    // Start both reads first so they run at the same time.
    final sessionRequest = db
        .collection('parking_sessions')
        .doc(vehicleId)
        .get();
    final vehicleRequest = db.collection('vehicles').doc(vehicleId).get();

    final session = (await sessionRequest).data();
    final vehicle = (await vehicleRequest).data();

    // The driver can only be looked up once we know the driverId.
    Map<String, dynamic>? driver;
    final driverId = vehicle?['driverId'] as String?;
    if (driverId != null) {
      driver = (await db.collection('drivers').doc(driverId).get()).data();
    }

    final passTypeName = session?['passType'] as String?;
    final enteredAt = session?['enteredAt'];

    return ParkedVehicleInfo(
      plate: plate,
      passNumber: passNumber,
      passTypeLabel: passTypeName == null
          ? null
          : (PassType.values.asNameMap()[passTypeName]?.label ?? passTypeName),
      makeModel: vehicle?['makeModel'] as String?,
      color: vehicle?['color'] as String?,
      driverName: driver?['fullName'] as String?,
      driverMobile: driver?['mobileNumber'] as String?,
      enteredAt: enteredAt is Timestamp ? enteredAt.toDate() : null,
    );
  }
}
