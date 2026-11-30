import 'package:websupark/data/sample_parking_areas.dart';
import 'package:websupark/models/driver.dart';
import 'package:websupark/models/parking_area.dart';
import 'package:websupark/models/pass_type.dart';
import 'package:websupark/models/vehicle.dart';
import 'package:websupark/models/vehicle_pass.dart';
import 'package:websupark/models/vehicle_record.dart';
import 'package:websupark/screens/guard/guard_vehicle.dart';
import 'package:websupark/screens/guard/models/parking_check.dart';
import 'package:websupark/screens/guard/models/past_violation.dart';
import 'package:websupark/screens/guard/models/vehicle_check.dart';
import 'package:websupark/screens/guard/models/violation_type.dart';
import 'package:websupark/screens/guard/utils/pass_number_validator.dart';
import 'package:websupark/screens/guard/utils/time_format.dart';

ParkingArea _area(String id) =>
    sampleParkingAreas.firstWhere((a) => a.id == id);

/// One test vehicle for a physical vehicle pass. The pass colors:
///   Navy Blue  = Student                 S + 3 digits
///   White      = Parent / Guardian       S + 3 digits
///   Blue       = Faculty / Staff         E + 3 digits
///   Yellow     = No parking privilege    3 digits
/// Names, plates and cars are made-up placeholders: replace them with the
/// real owner details. Only the pass numbers and pass types are real.
GuardVehicle _passVehicle({
  required String passNumber,
  required PassType passType,
  required String fullName,
  required String mobile,
  required String plate,
  required String makeModel,
  required String carColor,
  String? areaId,
}) {
  final driver = Driver(
    id: 'drv-$passNumber',
    fullName: fullName,
    mobileNumber: mobile,
  );
  final vehicle = Vehicle(
    id: 'veh-$passNumber',
    plateNumber: plate,
    makeModel: makeModel,
    color: carColor,
    driverId: 'drv-$passNumber',
  );
  final pass = areaId == null
      ? VehiclePass(
          passNumber: passNumber,
          vehicleId: 'veh-$passNumber',
          passType: passType,
          validUntil: DateTime(2027, 10, 31),
        )
      : VehiclePass(
          passNumber: passNumber,
          vehicleId: 'veh-$passNumber',
          passType: passType,
          validUntil: DateTime(2027, 10, 31),
          assignedAreaId: areaId,
        );

  return GuardVehicle(
    base: VehicleRecord(driver: driver, vehicle: vehicle, pass: pass),
  );
}

/// Starting content of "Recent checks" (fictional). New checks are added on top.
const sampleRecentChecks = [
  VehicleCheck(
    id: 'seed-1',
    plate: 'RFD-310',
    time: '09:41',
    location: 'P-4 · COM Gym',
    status: CheckStatus.cleared,
  ),
  VehicleCheck(
    id: 'seed-2',
    plate: 'NBX-775',
    time: '09:22',
    location: 'P-11 · Roxas Hall',
    status: CheckStatus.reported,
    incidentRef: 'INC-2026-1119-182',
  ),
  VehicleCheck(
    id: 'seed-3',
    plate: 'GHT-204',
    time: '09:05',
    location: 'P-17 · CBM-CTE',
    status: CheckStatus.cleared,
  ),
  VehicleCheck(
    id: 'seed-4',
    plate: 'PLM-658',
    time: '08:47',
    location: 'P-18 · Baseball / Softball Diamond',
    status: CheckStatus.cleared,
  ),
  VehicleCheck(
    id: 'seed-5',
    plate: 'WQA-912',
    time: '08:30',
    location: 'P-15 · HOMETEL',
    status: CheckStatus.cleared,
  ),
  VehicleCheck(
    id: 'seed-6',
    plate: 'TYC-046',
    time: '08:12',
    location: 'P-9 · Road to GSO',
    status: CheckStatus.reported,
    incidentRef: 'INC-2026-1119-181',
  ),
  VehicleCheck(
    id: 'seed-7',
    plate: 'DLS-381',
    time: '07:55',
    location: 'P-2 · COC along AV Hall',
    status: CheckStatus.cleared,
  ),
];

/// Pass numbers: a letter + 3 digits for passes with parking, 3 digits for
/// the Yellow pass. Try them in the scan screen:
///  S921  student pass, assigned P-6, found in P-14   -> mismatch (2nd offense)
///  E456  faculty pass, assigned P-14, found in P-14  -> cleared
///  789   yellow pass (no privilege), 3 past parking violations -> mismatch
///  S333  parent pass, vehicle has no open entry      -> no open entry

final List<GuardVehicle> sampleVehicles = [
  GuardVehicle(
    base: VehicleRecord(
      driver: const Driver(
        id: 'drv-1',
        fullName: 'Daniel Carter',
        mobileNumber: '+63 917 555 0121',
      ),
      vehicle: const Vehicle(
        id: 'veh-1',
        plateNumber: 'ABC-123',
        makeModel: 'Toyota Camry',
        color: 'Blue',
        driverId: 'drv-1',
      ),
      pass: VehiclePass(
        passNumber: 'S921',
        vehicleId: 'veh-1',
        passType: PassType.studentWithParking,
        validUntil: DateTime(2027, 10, 31),
        assignedAreaId: 'P-6',
      ),
    ),
    pastViolations: const [
      PastViolation(
        type: ViolationType.unauthorizedParking,
        date: 'Apr 18, 2026',
      ),
    ],
  ),
  GuardVehicle(
    base: VehicleRecord(
      driver: const Driver(
        id: 'drv-2',
        fullName: 'Maria Santos',
        mobileNumber: '+63 918 555 0188',
      ),
      vehicle: const Vehicle(
        id: 'veh-2',
        plateNumber: 'KJH-482',
        makeModel: 'Honda City',
        color: 'White',
        driverId: 'drv-2',
      ),
      pass: VehiclePass(
        passNumber: 'E123',
        vehicleId: 'veh-2',
        passType: PassType.facultyStaffWithParking,
        validUntil: DateTime(2027, 10, 31),
        assignedAreaId: 'P-14',
      ),
    ),
  ),
  GuardVehicle(
    base: VehicleRecord(
      driver: const Driver(
        id: 'drv-3',
        fullName: 'Paolo Reyes',
        mobileNumber: '+63 920 555 0147',
      ),
      vehicle: const Vehicle(
        id: 'veh-3',
        plateNumber: 'NBX-775',
        makeModel: 'Mitsubishi Mirage',
        color: 'Silver',
        driverId: 'drv-3',
      ),
      pass: VehiclePass(
        passNumber: '789',
        vehicleId: 'veh-3',
        passType: PassType.withoutParking,
        validUntil: DateTime(2027, 10, 31),
      ),
    ),
    pastViolations: const [
      PastViolation(type: ViolationType.parkingOvernight, date: 'Mar 2, 2026'),
      PastViolation(
        type: ViolationType.unauthorizedParking,
        date: 'May 20, 2026',
      ),
      PastViolation(
        type: ViolationType.unauthorizedParking,
        date: 'Aug 8, 2026',
      ),
    ],
  ),
  GuardVehicle(
    base: VehicleRecord(
      driver: const Driver(
        id: 'drv-4',
        fullName: 'Liza Gomez',
        mobileNumber: '+63 919 555 0109',
      ),
      vehicle: const Vehicle(
        id: 'veh-4',
        plateNumber: 'TRK-220',
        makeModel: 'Suzuki Ertiga',
        color: 'Red',
        driverId: 'drv-4',
      ),
      pass: VehiclePass(
        passNumber: 'S124',
        vehicleId: 'veh-4',
        passType: PassType.parentGuardianWithParking,
        validUntil: DateTime(2027, 10, 31),
        assignedAreaId: 'P-13',
      ),
    ),
  ),

  // ---- Passes used with the Teachable Machine color model ----------------
  // Navy Blue · Student
  _passVehicle(
    passNumber: 'S105',
    passType: PassType.studentWithParking,
    fullName: 'Angela Ramos',
    mobile: '+63 917 555 0105',
    plate: 'NVY-105',
    makeModel: 'Toyota Vios',
    carColor: 'Silver',
    areaId: 'P-6',
  ),
  _passVehicle(
    passNumber: 'S127',
    passType: PassType.studentWithParking,
    fullName: 'Joshua Villanueva',
    mobile: '+63 917 555 0127',
    plate: 'NVY-127',
    makeModel: 'Honda Jazz',
    carColor: 'Black',
    areaId: 'P-6',
  ),
  _passVehicle(
    passNumber: 'S143',
    passType: PassType.studentWithParking,
    fullName: 'Kristine Flores',
    mobile: '+63 917 555 0143',
    plate: 'NVY-143',
    makeModel: 'Mitsubishi Mirage',
    carColor: 'White',
    areaId: 'P-6',
  ),

  // Blue · Faculty / Staff
  _passVehicle(
    passNumber: 'E490',
    passType: PassType.facultyStaffWithParking,
    fullName: 'Dr. Ramon Cruz',
    mobile: '+63 918 555 0490',
    plate: 'FAC-490',
    makeModel: 'Toyota Fortuner',
    carColor: 'Gray',
    areaId: 'P-14',
  ),
  _passVehicle(
    passNumber: 'E427',
    passType: PassType.facultyStaffWithParking,
    fullName: 'Prof. Elena Garcia',
    mobile: '+63 918 555 0427',
    plate: 'FAC-427',
    makeModel: 'Nissan Almera',
    carColor: 'Blue',
    areaId: 'P-14',
  ),
  _passVehicle(
    passNumber: 'E461',
    passType: PassType.facultyStaffWithParking,
    fullName: 'Mark Tan',
    mobile: '+63 918 555 0461',
    plate: 'FAC-461',
    makeModel: 'Suzuki Swift',
    carColor: 'Red',
    areaId: 'P-14',
  ),

  // Yellow · No parking privilege
  _passVehicle(
    passNumber: '368',
    passType: PassType.withoutParking,
    fullName: 'Carlo Mendoza',
    mobile: '+63 920 555 0368',
    plate: 'YLW-368',
    makeModel: 'Hyundai Accent',
    carColor: 'Silver',
  ),
  _passVehicle(
    passNumber: '107',
    passType: PassType.withoutParking,
    fullName: 'Jenny Lim',
    mobile: '+63 920 555 0107',
    plate: 'YLW-107',
    makeModel: 'Kia Picanto',
    carColor: 'Orange',
  ),
  _passVehicle(
    passNumber: '513',
    passType: PassType.withoutParking,
    fullName: 'Rey Alvarez',
    mobile: '+63 920 555 0513',
    plate: 'YLW-513',
    makeModel: 'Toyota Wigo',
    carColor: 'White',
  ),

  // White · Parent / Guardian
  _passVehicle(
    passNumber: 'S217',
    passType: PassType.parentGuardianWithParking,
    fullName: 'Teresita Aquino',
    mobile: '+63 919 555 0217',
    plate: 'PRT-217',
    makeModel: 'Honda City',
    carColor: 'Gray',
    areaId: 'P-13',
  ),
  _passVehicle(
    passNumber: 'S294',
    passType: PassType.parentGuardianWithParking,
    fullName: 'Roberto Dizon',
    mobile: '+63 919 555 0294',
    plate: 'PRT-294',
    makeModel: 'Toyota Innova',
    carColor: 'Black',
    areaId: 'P-13',
  ),
  _passVehicle(
    passNumber: 'S258',
    passType: PassType.parentGuardianWithParking,
    fullName: 'Cynthia Navarro',
    mobile: '+63 919 555 0258',
    plate: 'PRT-258',
    makeModel: 'Mitsubishi Xpander',
    carColor: 'Blue',
    areaId: 'P-13',
  ),
];

/// TODO: replace with repository.findVehicleBy...(). Returns null if unknown.
///
/// Both sides are normalized ("S 123", "s123" and "S123" are the same pass),
/// so a space in the stored data can no longer break the lookup.
GuardVehicle? findVehicleByPassNumber(String passNumber) {
  final wanted = PassNumberValidator.normalize(passNumber);
  if (wanted == null) return null;

  for (final v in sampleVehicles) {
    if (PassNumberValidator.normalize(v.passNumber) == wanted) return v;
  }
  return null;
}

// Simulated location reading (the documentation says detection is simulated).
const _simulatedAreaId = {
  'ABC-123': 'P-14',
  'KJH-482': 'P-14',
  'NBX-775': 'P-13',
  'TRK-220': 'P-13',
};
const _vehiclesWithoutOpenEntry = {'TRK-220'};

/// TODO: replace with the vehicle's open EntryExitRecord from the repository.
bool hasOpenEntry(GuardVehicle vehicle) =>
    !_vehiclesWithoutOpenEntry.contains(vehicle.plate);

ParkingCheck newParkingCheckFor(GuardVehicle vehicle, {bool? entryOpen}) {
  final now = DateTime.now();
  return ParkingCheck(
    detectedArea: _area(_simulatedAreaId[vehicle.plate] ?? 'P-6'),
    beacon: 'Beacon B2-04',
    accuracyMeters: 1.8,
    checkedAt: formatHms(now),
    observedAt: '${formatMonthDay(now)} · ${formatHm(now)}',
    hasOpenEntry: entryOpen ?? hasOpenEntry(vehicle),
  );
}

/// Fallbacks used by the guard routes when a screen is opened directly.
final GuardVehicle sampleVehicleRecord = sampleVehicles.first;
final ParkingCheck sampleParkingCheck = newParkingCheckFor(sampleVehicleRecord);