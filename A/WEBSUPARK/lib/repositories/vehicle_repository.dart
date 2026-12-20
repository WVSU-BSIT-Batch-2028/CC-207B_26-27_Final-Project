import 'package:websupark/models/vehicle_record.dart';

/// The one place screens ask for vehicle data.
/// Screens depend on this class only, so the in-memory version can later
/// be swapped for a Firestore version without changing any screen.
abstract class VehicleRepository {
  /// Finds the vehicle, owner and pass for a pass number such as 'S921'.
  /// Returns null when no vehicle has that pass number.
  Future<VehicleRecord?> findByPassNumber(String passNumber);

  /// Finds the signed-in driver's vehicle, owner and pass.
  /// Returns null when the driver has no complete registered record.
  Future<VehicleRecord?> findByDriverId(String driverId);

  /// Updates the mobile number belonging to a driver.
  Future<void> updateDriverMobileNumber({
    required String driverId,
    required String mobileNumber,
  });

  /// Updates the color of a vehicle.
  Future<void> updateVehicleColor({
    required String vehicleId,
    required String color,
  });
}