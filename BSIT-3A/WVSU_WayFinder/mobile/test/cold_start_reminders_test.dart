import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wvsu_wayfinder/core/mode.dart';
import 'package:wvsu_wayfinder/data/class_notifications.dart';
import 'package:wvsu_wayfinder/data/schedule.dart';
import 'package:wvsu_wayfinder/wf/core.dart';
import 'package:wvsu_wayfinder/wf/live/student_timetable.dart';

class _Backend implements ClassNotificationBackend {
  @override
  bool get supported => true;
  final requests = <int, String?>{};
  final cancelled = <int>[];
  @override
  Future<void> initialize() async {}
  @override
  Future<bool> isEnabled() async => true;
  @override
  Future<bool> requestPermission() async => true;
  @override
  Future<bool> exactAlarmsAllowed({bool request = false}) async => true;
  @override
  Future<Map<int, String?>> pending() async => Map.of(requests);
  @override
  Future<void> cancel(int id) async {
    cancelled.add(id);
    requests.remove(id);
  }

  @override
  Future<void> schedule(ClassReminder reminder, {required bool exact}) async {
    requests[reminder.id] = reminder.payload;
  }
}

/// An account whose timetable load can be held open, failed, or completed.
class _Account extends Fake implements StudentTimetable {
  _Account(this.owner);
  String? owner;
  List<ClassSession>? rows;
  Completer<List<ClassSession>>? pendingLoad;
  @override
  String? get userId => owner;
  @override
  String? get email => owner == null ? null : '$owner@example.test';
  @override
  Map<String, dynamic> get profileDetails => const {'given_name': 'Ana', 'family_name': 'Cruz'};
  @override
  Stream<String?> get accountChanges => const Stream.empty();
  @override
  Future<List<ClassSession>> load(String owner) {
    final rows = this.rows;
    if (rows != null) return Future.value(rows);
    return (pendingLoad = Completer<List<ClassSession>>()).future;
  }
}

ClassSession _session(String id) => ClassSession(
  id: id,
  subject: 'Math 1',
  weekday: 1,
  start: '13:30',
  end: '15:00',
  roomCodeRaw: 'CB 203',
  professor: 'Prof. Santos',
  remindMinutes: 15,
);

Future<void> _settle() => Future<void>.delayed(const Duration(milliseconds: 20));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('cold start before the timetable loads keeps previously scheduled reminders', () async {
    SharedPreferences.setMockInitialValues({'wf-reminders-v1-first': true});
    final prefs = await SharedPreferences.getInstance();
    final data = await WFData.load();
    final backend = _Backend()..requests[101] = 'wayfinder:class:math';
    final account = _Account('first'); // load() never completes: offline or slow start.
    final state = WFState(
      data,
      mode: AppMode.live,
      prefs: prefs,
      timetable: account,
      notifications: ClassNotifications(backend: backend),
    );
    state.startScheduleSync();
    await _settle();
    expect(backend.cancelled, isEmpty);
    expect(backend.requests, containsPair(101, 'wayfinder:class:math'));
  });

  test('a loaded timetable schedules reminders, and switching accounts cancels them', () async {
    SharedPreferences.setMockInitialValues({'wf-reminders-v1-first': true});
    final prefs = await SharedPreferences.getInstance();
    final data = await WFData.load();
    final backend = _Backend();
    final account = _Account('first')..rows = [_session('math')];
    final state = WFState(
      data,
      mode: AppMode.live,
      prefs: prefs,
      timetable: account,
      notifications: ClassNotifications(backend: backend),
    );
    state.startScheduleSync();
    await _settle();
    expect(backend.requests.values, contains('wayfinder:class:math'));

    account.owner = 'second';
    account.rows = null;
    state.syncAccountProfile();
    await _settle();
    expect(backend.requests, isEmpty);
  });
}
