import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:websupark/models/pass_type.dart';
import 'package:websupark/repositories/firestore_parking_repository.dart';
import 'package:websupark/screens/guard/models/violation_type.dart';
import 'package:websupark/screens/head_security/head_sample_data.dart';
import 'package:websupark/utils/validators.dart';

// ---------- Small date helpers ----------

DateTime? timestampToDate(Object? value) =>
    value is Timestamp ? value.toDate().toLocal() : null;

DateTime startOfDay(DateTime d) => DateTime(d.year, d.month, d.day);

bool isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// Start of the day 13 days ago = a window of 14 days including today.
DateTime historyStart([DateTime? now]) =>
    startOfDay(now ?? DateTime.now()).subtract(const Duration(days: 13));

/// "wrongSpace" or "unauthorizedParking" -> readable label.
String violationTypeLabel(String raw) =>
    ViolationType.values.asNameMap()[raw]?.label ?? raw;

// ---------- Violation ----------

class HeadViolation {
  const HeadViolation({
    required this.id,
    required this.plate,
    required this.type,
    required this.assignedAreaId,
    required this.detectedAreaId,
    required this.reportedBy,
    required this.reportedAt,
    required this.status,
    required this.notes,
  });

  final String id; // incident number
  final String plate;
  final String type; // readable label
  final String assignedAreaId;
  final String detectedAreaId;
  final String reportedBy;
  final DateTime? reportedAt; // null for a few ms while the server stamps it
  final ViolationStatus status;
  final String notes;

  /// Never null: a brand-new report counts as "now".
  DateTime get time => reportedAt ?? DateTime.now();

  factory HeadViolation.fromRecord(ParkingViolationRecord r) => HeadViolation(
    id: r.id,
    plate: r.plate,
    type: violationTypeLabel(r.type),
    assignedAreaId: r.assignedAreaId ?? '-',
    detectedAreaId: r.observedAreaId,
    reportedBy: r.guardName ?? 'Guard',
    reportedAt: r.reportedAt?.toLocal(),
    status: ViolationStatus.values.asNameMap()[r.status] ??
        ViolationStatus.pending,
    notes: r.notes ?? '',
  );
}

// ---------- Registered vehicle (driver + vehicle + pass + session) ----------

enum EntryState { authorized, mismatch, outside, expired }

class HeadVehicle {
  const HeadVehicle({
    required this.vehicleId,
    required this.driverId,
    required this.driverName,
    required this.mobile,
    required this.plate,
    required this.makeModel,
    required this.color,
    required this.passNumber,
    required this.passType,
    required this.assignedAreaId,
    required this.assignedSlot,
    required this.validUntil,
    required this.passStatus,
    required this.purpose,
    required this.inside,
    required this.sessionActive,
    required this.enteredAt,
    required this.exitedAt,
    required this.currentAreaId,
    required this.currentSlotId,
  });

  final String vehicleId;
  final String driverId;
  final String driverName;
  final String mobile;
  final String plate;
  final String makeModel;
  final String color;
  final String passNumber; // '-' when the vehicle has no pass document
  final PassType? passType;
  final String? assignedAreaId;
  final String? assignedSlot;
  final DateTime? validUntil;
  final String passStatus;
  final String? purpose; // Yellow pass only
  final bool inside; // vehicles.gateStatus == 'inside'
  final bool sessionActive; // parking_sessions.status == 'active'
  final DateTime? enteredAt;
  final DateTime? exitedAt;
  final String? currentAreaId;
  final String? currentSlotId;

  bool get isYellow => passType == PassType.withoutParking;

  bool get expired =>
      passStatus == 'expired' ||
      (validUntil != null && DateTime.now().isAfter(validUntil!));

  /// Whole days from today until the pass expires (0 = expires today,
  /// negative = already past). null when the pass has no expiry date.
  int? get daysLeft {
    final until = validUntil;
    if (until == null) return null;
    return startOfDay(until).difference(startOfDay(DateTime.now())).inDays;
  }

  /// Not expired yet, but it expires in 30 days or less.
  bool get expiringSoon {
    final days = daysLeft;
    return !expired && days != null && days <= 30;
  }

  /// The vehicle's last entry was recorded today.
  bool get enteredToday =>
      enteredAt != null && isSameDay(enteredAt!, DateTime.now());

  /// The vehicle was scanned in at the gate and has not been scanned out:
  /// the gate status says "inside" OR its parking session is still open.
  /// (Whether it entered today or earlier does not matter.)
  bool get isInside => inside || sessionActive;

  String get plateKey => normalizePlate(plate);

  /// Time the vehicle spent inside (or has spent so far).
  Duration? get stay {
    final start = enteredAt;
    if (start == null) return null;
    final end = sessionActive ? DateTime.now() : (exitedAt ?? DateTime.now());
    return end.difference(start);
  }

  DateTime? get lastActivityAt =>
      sessionActive ? enteredAt : (exitedAt ?? enteredAt);

  String get lastActivityLabel => sessionActive ? 'Entered' : 'Exited';

  String get assignmentLabel {
    if (isYellow) return 'Yellow pass · no parking privilege';
    if (assignedAreaId == null) return 'Not assigned';
    return assignedSlot == null ? assignedAreaId! : '$assignedAreaId · $assignedSlot';
  }
}

// ---------- Outside (temporary) vehicle ----------

class OutsideRecord {
  const OutsideRecord({
    required this.id,
    required this.plate,
    required this.category,
    required this.purpose,
    required this.destination,
    required this.entryAt,
    required this.exitAt,
  });

  final String id;
  final String plate;
  final String category;
  final String purpose;
  final String destination;
  final DateTime? entryAt;
  final DateTime? exitAt;

  bool get onSite => exitAt == null;

  Duration? get duration {
    final start = entryAt;
    if (start == null) return null;
    return (exitAt ?? DateTime.now()).difference(start);
  }

  factory OutsideRecord.fromDocument(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final d = doc.data();
    final status = d['status'] as String?;
    return OutsideRecord(
      id: doc.id,
      plate: (d['plate'] as String?) ?? '-',
      category: (d['category'] as String?) ?? '-',
      purpose: (d['purpose'] as String?) ?? '-',
      destination: (d['destination'] as String?) ?? '-',
      entryAt: timestampToDate(d['entryAt']),
      exitAt: status == 'exited'
          ? (timestampToDate(d['exitAt']) ?? DateTime.now())
          : timestampToDate(d['exitAt']),
    );
  }
}

// ---------- Form input for the CRUD dialog ----------

class VehicleInput {
  const VehicleInput({
    required this.driverName,
    required this.mobile,
    required this.plate,
    required this.makeModel,
    required this.color,
    required this.passNumber,
    required this.passType,
    required this.validUntil,
    this.areaId,
    this.slotId,
    this.purpose,
  });

  final String driverName;
  final String mobile;
  final String plate;
  final String makeModel;
  final String color;
  final String passNumber;
  final PassType passType;
  final DateTime validUntil;
  final String? areaId;
  final String? slotId;
  final String? purpose;
}

/// Ids of the vehicles that currently occupy a parking slot.
Set<String> parkedVehicleIds(List<ParkingSlot> slots) => {
  for (final slot in slots)
    if (slot.countsTowardCapacity &&
        slot.status != 'available' &&
        slot.vehicleId != null)
      slot.vehicleId!,
};

/// THE one definition of a registered vehicle being "inside the campus",
/// used by every head-security page: scanned in at the gate (gate status or
/// open parking session) OR sitting in an occupied parking slot.
bool isVehicleInside(HeadVehicle vehicle, Set<String> parkedIds) =>
    vehicle.isInside || parkedIds.contains(vehicle.vehicleId);