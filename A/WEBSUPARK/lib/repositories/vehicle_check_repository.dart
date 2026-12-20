import 'package:websupark/screens/guard/models/vehicle_check.dart';

abstract class VehicleCheckRepository {
  /// Saves a check and returns the id of the new document.
  Future<String> save(
    VehicleCheck check, {
    required String guardUid,
    required String guardName,
  });

  /// Changes a saved check, e.g. to REPORTED once a violation is submitted.
  Future<void> update(String id, {CheckStatus? status, String? incidentRef});

  Future<List<VehicleCheck>> getAll();

  Stream<List<VehicleCheck>> watchRecent({int limit = 20});

  /// Checks saved since [since] (e.g. the start of today), newest first.
  Stream<List<VehicleCheck>> watchSince(DateTime since);

  /// Every check made by one guard (live), newest first.
  Stream<List<VehicleCheck>> watchForGuard(String guardUid);

  /// The most recent check of a plate by any guard, or null.
  Future<VehicleCheck?> lastForPlate(String plate);
}
