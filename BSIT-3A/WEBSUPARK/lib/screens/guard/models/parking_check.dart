import 'package:websupark/models/parking_area.dart';
import 'package:websupark/screens/guard/utils/time_format.dart';

/// Where the guard found the vehicle (simulated beacon / GPS reading).
class ParkingCheck {
  final ParkingArea detectedArea;
  final String beacon;
  final double accuracyMeters;
  final String checkedAt; // "10:42:16"
  final String observedAt; // "Sep 30 · 10:42"

  /// false = the vehicle has no open EntryExitRecord ("no open entry").
  final bool hasOpenEntry;

  const ParkingCheck({
    required this.detectedArea,
    required this.beacon,
    required this.accuracyMeters,
    required this.checkedAt,
    required this.observedAt,
    this.hasOpenEntry = true,
  });

  /// The officer chose [area] as the place where the vehicle was found.
  factory ParkingCheck.selected({
    required ParkingArea area,
    required bool hasOpenEntry,
  }) {
    final now = DateTime.now();
    return ParkingCheck(
      detectedArea: area,
      beacon: 'Selected by officer',
      accuracyMeters: 0,
      checkedAt: formatHms(now),
      observedAt: '${formatMonthDay(now)} · ${formatHm(now)}',
      hasOpenEntry: hasOpenEntry,
    );
  }
}
