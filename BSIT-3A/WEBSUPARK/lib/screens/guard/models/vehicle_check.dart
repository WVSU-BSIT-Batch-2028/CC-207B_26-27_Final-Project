
/// Result shown in the "Recent checks" list.
enum CheckStatus { cleared, mismatch, reported, noEntry }

class VehicleCheck {
  final String id;
  final String plate;
  final String time;
  final String location;
  final CheckStatus status;
  final String? incidentRef;
  final String? driverName;
  final String? passTypeLabel;

  // Additional fields required by the current Firestore integration.
  final DateTime? createdAt;
  final String? passNumber;
  final String? assignedAreaLabel;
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

  VehicleCheck copyWith({
    CheckStatus? status,
    String? incidentRef,
  }) =>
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
