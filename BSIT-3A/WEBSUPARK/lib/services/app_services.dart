
import 'package:websupark/config/firebase_config.dart';
import 'package:websupark/repositories/auth_repository.dart';
import 'package:websupark/repositories/firebase_auth_repository.dart';
import 'package:websupark/repositories/firestore_parking_repository.dart';
import 'package:websupark/repositories/guard_incident_repository.dart';
import 'package:websupark/repositories/firestore_vehicle_check_repository.dart';
import 'package:websupark/repositories/firestore_vehicle_repository.dart';
import 'package:websupark/repositories/firestore_renewal_repository.dart';
import 'package:websupark/repositories/in_memory_auth_repository.dart';
import 'package:websupark/repositories/in_memory_vehicle_repository.dart';
import 'package:websupark/repositories/vehicle_check_repository.dart';
import 'package:websupark/repositories/vehicle_repository.dart';
import 'package:websupark/repositories/renewal_repository.dart';

class AppServices {
  AppServices._();

  static VehicleRepository vehicles = FirebaseConfig.isConfigured
      ? FirestoreVehicleRepository()
      : InMemoryVehicleRepository();

  static VehicleCheckRepository vehicleChecks =
      FirestoreVehicleCheckRepository();

  static AuthRepository auth = FirebaseConfig.isConfigured
      ? FirebaseAuthRepository()
      : InMemoryAuthRepository(
          vehicles: vehicles,
          latency: const Duration(milliseconds: 400),
        );

  static RenewalRepository renewals = FirestoreRenewalRepository();

  static final parking = FirestoreParkingRepository();

  static final incidents = GuardIncidentRepository();
}
