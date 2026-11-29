/// Result shown in the "Recent checks" list.
enum CheckStatus { cleared, mismatch, reported, noEntry }

class VehicleCheck {
  final String id;
  final String plate;
  final String time; // "10:36"
  final String location; // "P-6 · CICT"
  final CheckStatus status;
  final String? incidentRef; // set once a violation was reported
  final String? driverName;
  final String? passTypeLabel;

  /// When the guard saved the check (server time).
  final DateTime? createdAt;

  // Extra details shown on the Check Details page.
  final String? passNumber;
  final String? assignedAreaLabel; // "P-6 · CICT · Slot P-6-01"
  final String? guardName;

  const VehicleCheck({
    required this.id,
    required this.plate,
    required this.time,
    required this.location,
    required this.status,
    this.incidentRef,
    this.driverName,
    this.passTypeLabel,
    this.createdAt,
    this.passNumber,
    this.assignedAreaLabel,
    this.guardName,
  });

  VehicleCheck copyWith({CheckStatus? status, String? incidentRef}) =>
      VehicleCheck(
        id: id,
        plate: plate,
        time: time,
        location: location,
        status: status ?? this.status,
        incidentRef: incidentRef ?? this.incidentRef,
        driverName: driverName,
        passTypeLabel: passTypeLabel,
        createdAt: createdAt,
        passNumber: passNumber,
        assignedAreaLabel: assignedAreaLabel,
        guardName: guardName,
      );
}
