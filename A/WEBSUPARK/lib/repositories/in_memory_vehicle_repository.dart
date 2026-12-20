import 'package:websupark/data/sample_vehicles.dart';
import 'package:websupark/models/driver.dart';
import 'package:websupark/models/vehicle.dart';
import 'package:websupark/models/vehicle_pass.dart';
import 'package:websupark/models/vehicle_record.dart';
import 'package:websupark/repositories/vehicle_repository.dart';
import 'package:websupark/utils/pass_number.dart';

/// Keeps the sample data in memory. Used until the Firestore version exists.
class InMemoryVehicleRepository implements VehicleRepository {
  InMemoryVehicleRepository({
    List<Driver>? drivers,
    List<Vehicle>? vehicles,
    List<VehiclePass>? passes,
    this.latency = Duration.zero,
  })  : _drivers = {for (final d in drivers ?? sampleDrivers) d.id: d},
        _vehicles = {for (final v in vehicles ?? sampleVehicles) v.id: v},
        _passesByNumber = {
          for (final p in passes ?? sampleVehiclePasses) p.passNumber: p,
        };

  final Duration latency;

  final Map<String, Driver> _drivers;
  final Map<String, Vehicle> _vehicles;
  final Map<String, VehiclePass> _passesByNumber;

  @override
  Future<VehicleRecord?> findByPassNumber(String passNumber) async {
    if (latency > Duration.zero) await Future<void>.delayed(latency);

    final pass = _passesByNumber[normalizePassNumber(passNumber)];
    if (pass == null) return null;

    final vehicle = _vehicles[pass.vehicleId];
    if (vehicle == null) return null;

    final driver = _drivers[vehicle.driverId];
    if (driver == null) return null;

    return VehicleRecord(driver: driver, vehicle: vehicle, pass: pass);
  }

  @override
  Future<VehicleRecord?> findByDriverId(String driverId) async {
    if (latency > Duration.zero) await Future<void>.delayed(latency);

    final driver = _drivers[driverId];
    if (driver == null) return null;

    final vehicle = _vehicles.values
        .where((vehicle) => vehicle.driverId == driverId)
        .firstOrNull;

    if (vehicle == null) return null;

    final pass = _passesByNumber.values
        .where((pass) => pass.vehicleId == vehicle.id)
        .firstOrNull;

    if (pass == null) return null;

    return VehicleRecord(driver: driver, vehicle: vehicle, pass: pass);
  }

    @override
  Future<void> updateDriverMobileNumber({
    required String driverId,
    required String mobileNumber,
  }) async {
    if (latency > Duration.zero) {
      await Future<void>.delayed(latency);
    }

    final driver = _drivers[driverId];

    if (driver == null) {
      throw Exception('Driver record not found.');
    }

    _drivers[driverId] = Driver(
      id: driver.id,
      fullName: driver.fullName,
      mobileNumber: mobileNumber,
      isSample: driver.isSample,
    );
  }

  @override
  Future<void> updateVehicleColor({
    required String vehicleId,
    required String color,
  }) async {
    if (latency > Duration.zero) {
      await Future<void>.delayed(latency);
    }

    final vehicle = _vehicles[vehicleId];

    if (vehicle == null) {
      throw Exception('Vehicle record not found.');
    }

    _vehicles[vehicleId] = Vehicle(
      id: vehicle.id,
      plateNumber: vehicle.plateNumber,
      makeModel: vehicle.makeModel,
      color: color,
      driverId: vehicle.driverId,
    );
  }

}
