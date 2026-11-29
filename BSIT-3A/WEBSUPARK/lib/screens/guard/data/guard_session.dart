import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:websupark/models/app_user.dart';
import 'package:websupark/repositories/firestore_parking_repository.dart';
import 'package:websupark/screens/guard/models/vehicle_check.dart';
import 'package:websupark/screens/guard/utils/time_format.dart';
import 'package:websupark/services/app_services.dart';

enum PatrolStatus { onPatrol, beforeShift, shiftEnded }

/// The officer's duty window for "today" (works for night shifts too).
class ShiftInfo {
  const ShiftInfo({
    required this.start,
    required this.end,
    required this.configured,
  });

  final DateTime start;
  final DateTime end;

  /// false when the account has no duty schedule saved yet.
  final bool configured;

  PatrolStatus statusAt(DateTime now) {
    if (!configured) return PatrolStatus.onPatrol;
    if (now.isBefore(start)) return PatrolStatus.beforeShift;
    if (!now.isBefore(end)) return PatrolStatus.shiftEnded;
    return PatrolStatus.onPatrol;
  }

  /// "07:00–15:00" or "Not set".
  String get scheduleLabel =>
      configured ? '${formatHm(start)}–${formatHm(end)}' : 'Not set';

  /// "3h 42m left", "Starts in 1h 5m", "Shift ended".
  String progressLabel(DateTime now) {
    String hm(Duration d) {
      final h = d.inHours;
      final m = d.inMinutes % 60;
      return h > 0 ? '${h}h ${m}m' : '${m}m';
    }

    switch (statusAt(now)) {
      case PatrolStatus.onPatrol:
        return configured ? '${hm(end.difference(now))} left' : 'On duty';
      case PatrolStatus.beforeShift:
        return 'Starts in ${hm(start.difference(now))}';
      case PatrolStatus.shiftEnded:
        return 'Shift ended ${formatHm(end)}';
    }
  }

  bool contains(DateTime time) => !time.isBefore(start) && time.isBefore(end);
}

/// Everything the guard app knows about the signed-in officer and their
/// shift, kept live from Firestore: who they are, their duty schedule,
/// the vehicle checks they made and the violations they reported.
class GuardSession extends ChangeNotifier {
  GuardSession._();
  static final GuardSession instance = GuardSession._();

  StreamSubscription<List<VehicleCheck>>? _checksSub;
  StreamSubscription<List<ParkingViolationRecord>>? _violationsSub;
  String? _uid;

  List<VehicleCheck> _checks = const [];
  List<ParkingViolationRecord> _violations = const [];

  // ---------- Officer ----------

  AppUser? get user => AppServices.auth.currentUser;

  String get officerName {
    final name = user?.fullName.trim() ?? '';
    return name.isEmpty ? 'Security Officer' : name;
  }

  String get unitLabel {
    final unit = user?.assignedUnit?.trim() ?? '';
    return unit.isEmpty ? 'Unit not assigned' : unit;
  }

  /// "07:30" -> 450 minutes after midnight, or null if it is not valid.
  int? _minutes(String? text) {
    final m = RegExp(r'^\s*(\d{1,2}):(\d{2})\s*$').firstMatch(text ?? '');
    if (m == null) return null;
    final h = int.parse(m.group(1)!);
    final min = int.parse(m.group(2)!);
    if (h > 23 || min > 59) return null;
    return h * 60 + min;
  }

  ShiftInfo shiftAt(DateTime now) {
    final start = _minutes(user?.dutyStart);
    final end = _minutes(user?.dutyEnd);
    final today = DateTime(now.year, now.month, now.day);

    // No schedule saved: treat the whole day as the shift.
    if (start == null || end == null || start == end) {
      return ShiftInfo(
        start: today,
        end: today.add(const Duration(days: 1)),
        configured: false,
      );
    }

    DateTime at(DateTime day, int minutes) =>
        day.add(Duration(minutes: minutes));

    if (end > start) {
      return ShiftInfo(
        start: at(today, start),
        end: at(today, end),
        configured: true,
      );
    }

    // Night shift (e.g. 22:00 -> 06:00).
    final nowMinutes = now.hour * 60 + now.minute;
    if (nowMinutes < end) {
      final yesterday = today.subtract(const Duration(days: 1));
      return ShiftInfo(
        start: at(yesterday, start),
        end: at(today, end),
        configured: true,
      );
    }
    return ShiftInfo(
      start: at(today, start),
      end: at(today.add(const Duration(days: 1)), end),
      configured: true,
    );
  }

  // ---------- Live data ----------

  /// Starts listening for the signed-in guard. Safe to call many times.
  void start() {
    final u = user;
    if (u == null || u.role != UserRole.guard) return;
    if (_uid == u.id && _checksSub != null) return;

    _cancel();
    _uid = u.id;

    _checksSub = AppServices.vehicleChecks.watchForGuard(u.id).listen((list) {
      _checks = list;
      notifyListeners();
    }, onError: (_) {});

    _violationsSub = AppServices.incidents.watchByGuard(u.id).listen((list) {
      _violations = list;
      notifyListeners();
    }, onError: (_) {});
  }

  /// Stops listening (used when signing out).
  void stop() {
    _cancel();
    _uid = null;
    _checks = const [];
    _violations = const [];
    notifyListeners();
  }

  void _cancel() {
    _checksSub?.cancel();
    _violationsSub?.cancel();
    _checksSub = null;
    _violationsSub = null;
  }

  /// All checks of this guard, newest first.
  List<VehicleCheck> get allChecks => List.unmodifiable(_checks);

  /// Checks made during the current duty window, newest first.
  List<VehicleCheck> checksThisShift([DateTime? now]) {
    final current = now ?? DateTime.now();
    final shift = shiftAt(current);
    return [
      for (final c in _checks)
        if (shift.contains(c.createdAt ?? current)) c,
    ];
  }

  /// Violations this guard reported during the current duty window.
  int reportedThisShift([DateTime? now]) {
    final current = now ?? DateTime.now();
    final shift = shiftAt(current);
    return _violations
        .where((v) => shift.contains(v.reportedAt ?? current))
        .length;
  }

  // ---------- Saving a check ----------

  /// Saves one vehicle check to Firestore and returns its id.
  /// Verifying the same vehicle in the same place with the same result
  /// again within 2 minutes reuses the existing check.
  Future<String> recordCheck({
    required String plate,
    required String location,
    required CheckStatus status,
    String? driverName,
    String? passTypeLabel,
    String? passNumber,
    String? assignedAreaLabel,
  }) async {
    final u = user;
    if (u == null) {
      throw StateError('Sign in before saving a vehicle check.');
    }

    final now = DateTime.now();
    for (final c in _checks) {
      final created = c.createdAt ?? now;
      if (now.difference(created).inMinutes >= 2) break; // newest first
      if (c.plate == plate && c.location == location && c.status == status) {
        return c.id;
      }
    }

    return AppServices.vehicleChecks.save(
      VehicleCheck(
        id: '',
        plate: plate,
        time: formatHm(now),
        location: location,
        status: status,
        driverName: driverName,
        passTypeLabel: passTypeLabel,
        passNumber: passNumber,
        assignedAreaLabel: assignedAreaLabel,
      ),
      guardUid: u.id,
      guardName: u.fullName,
    );
  }

  /// A violation was submitted: the check becomes REPORTED.
  Future<void> markReported(String checkId, String incidentRef) {
    return AppServices.vehicleChecks.update(
      checkId,
      status: CheckStatus.reported,
      incidentRef: incidentRef,
    );
  }
}
