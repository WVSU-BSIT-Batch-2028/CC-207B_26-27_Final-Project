import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wvsu_wayfinder/core/mode.dart';
import 'package:wvsu_wayfinder/core/time.dart';
import 'package:wvsu_wayfinder/data/class_notifications.dart';
import 'package:wvsu_wayfinder/data/schedule.dart';
import 'package:wvsu_wayfinder/wf/app.dart';
import 'package:wvsu_wayfinder/wf/core.dart';
import 'package:wvsu_wayfinder/wf/live/student_timetable.dart';
import 'package:wvsu_wayfinder/wf/ui.dart' show EmblemCrest;

import 'class_notifications_test.dart' show FakeBackend;
import 'wf_smoke_test.dart' show loadFonts;

class _LiveTimetableFake extends Fake implements StudentTimetable {
  String? _owner = 'user-42';
  Map<String, dynamic> details = const {};
  final loadGate = Completer<List<ClassSession>>();

  @override
  String? get userId => _owner;
  @override
  String? get email => _owner == null ? null : 'student@wvsu.edu.ph';
  @override
  Map<String, dynamic> get profileDetails => details;
  @override
  Stream<String?> get accountChanges => const Stream.empty();
  @override
  Future<void> signOut() async {
    _owner = null;
  }
  @override
  Future<List<ClassSession>> load(String owner) => loadGate.future;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadFonts);

  testWidgets('settings enables reminders, persists preference, and signs out', (t) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final data = await t.runAsync(WFData.load);
    final backend = FakeBackend()..permission = false;
    final notifications = ClassNotifications(backend: backend);
    final state = WFState(data!, mode: AppMode.live, prefs: prefs, notifications: notifications);
    state.update(() {
      state.signed = true;
      state.profile = Profile(first: 'Test', last: 'Student', id: '2023M0482', campus: 'La Paz (main campus)', college: data.wf['colleges'][0]['id'] as String, program: data.wf['colleges'][0]['programs'][0] as String, year: '3rd', section: 'B');
      state.saved = [Subject('CIT 213', 'Programming', null, [Meeting(1, '13:30', '15:00', 'ICT 306')])];
    });
    await t.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(WFApp(state: state, initial: '/settings'));
    await t.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);
    expect(find.textContaining('juan.delacruz'), findsNothing);
    expect(find.text('Test Student'), findsOneWidget);
    await t.tap(find.text('Edit').first);
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).at(0), 'Updated');
    await t.ensureVisible(find.text('Continue'));
    await t.pumpAndSettle();
    await t.tap(find.text('Continue'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Continue'));
    await t.pumpAndSettle();
    await t.tap(find.text('Continue'));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.text('Save changes'), 150);
    await t.pumpAndSettle();
    await t.tap(find.text('Save changes'));
    await t.pumpAndSettle();
    expect(state.profile!.first, 'Updated');
    expect(find.text('Updated Student'), findsOneWidget);
    await t.scrollUntilVisible(find.text('Enable notifications'), 200);
    await t.pumpAndSettle();
    backend.permission = true;
    await t.ensureVisible(find.text('Enable notifications'));
    await t.pumpAndSettle();
    await t.tap(find.text('Enable notifications'));
    await t.pumpAndSettle();
    expect(backend.permissionRequests, 1);
    expect(state.notificationsWanted, isTrue);
    expect(backend.requests, hasLength(1));
    expect(backend.scheduled.last.session.roomCodeRaw, 'ICT 306');
    expect(WFState(data, mode: AppMode.live, prefs: prefs).notificationsWanted, isTrue);
    await t.tap(find.text('Turn off notifications'));
    await t.pumpAndSettle();
    expect(state.notificationsWanted, isFalse);
    expect(backend.requests, isEmpty);
    await t.ensureVisible(find.text('Enable notifications'));
    await t.pumpAndSettle();
    await t.tap(find.text('Enable notifications'));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.text('Sign out'), 150);
    await t.ensureVisible(find.text('Sign out'));
    await t.pumpAndSettle();
    await t.tap(find.text('Sign out'));
    await t.pumpAndSettle();
    expect(find.text('Sign out of WayFinder?'), findsOneWidget);
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    expect(state.signed, isTrue);
    await t.ensureVisible(find.text('Sign out'));
    await t.pumpAndSettle();
    await t.tap(find.text('Sign out'));
    await t.pumpAndSettle();
    await t.tap(find.text('Sign out').last);
    await t.pumpAndSettle();
    expect(state.signed, isFalse);
    expect(state.profile, isNull);
    expect(state.saved, isNull);
    expect(backend.requests, isEmpty);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('settings fits a narrow phone and explains denied permission', (t) async {
    final data = await t.runAsync(WFData.load);
    final backend = FakeBackend()..permission = false;
    final state = WFState(data!, mode: AppMode.live, notifications: ClassNotifications(backend: backend));
    await t.binding.setSurfaceSize(const Size(320, 700));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(WFApp(state: state, initial: '/settings'));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.text('Enable notifications'), 150);
    await t.ensureVisible(find.text('Enable notifications'));
    await t.pumpAndSettle();
    await t.tap(find.text('Enable notifications'));
    await t.pumpAndSettle();
    expect(state.notificationsWanted, isFalse);
    expect(find.textContaining('If permission was denied'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('Live notification bell updates in real time and opens LiveNotificationsScreen', (t) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final data = await t.runAsync(WFData.load);
    final backend = FakeBackend()..permission = true;
    final state = WFState(
      data!,
      mode: AppMode.live,
      prefs: prefs,
      notifications: ClassNotifications(backend: backend),
    );
    // Monday 06:40 Asia/Manila == Sunday 22:40 UTC.
    var now = DateTime.utc(2026, 3, 1, 22, 40);
    appClock = () => now;
    addTearDown(() => appClock = DateTime.now);
    state.update(() {
      state.signed = true;
      state.saved = [
        Subject('CIT 213', 'Human Computer Interaction', null, [
          Meeting(1, '7:00 AM', '8:00 AM', 'ICT 306'),
        ]),
      ];
    });

    await t.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(WFApp(state: state, initial: '/home'));
    await t.pumpAndSettle();

    // At 6:40 AM (20 min before 7:00 AM), the 15-minute badge is not active yet.
    expect(state.unread, 0);
    expect(find.byTooltip('Notifications'), findsOneWidget);

    // Advance clock to 6:46 AM (14 min before 7:00 AM) and let the 15s header timer tick.
    now = DateTime.utc(2026, 3, 1, 22, 46);
    await t.pump(const Duration(seconds: 15));
    expect(state.unread, 1);
    expect(find.byTooltip('Notifications, 1 new'), findsOneWidget);

    // Tap the bell to open LiveNotificationsScreen instead of UnavailableScreen.
    await t.tap(find.byTooltip('Notifications, 1 new'));
    await t.pumpAndSettle();
    expect(find.text('Class reminders are not available yet.'), findsNothing);
    expect(find.text('CLASS IN 14 MIN'), findsOneWidget);
    expect(find.text('CIT 213'), findsOneWidget);
    expect(state.unread, 0);

    // Advance into the class and let the screen tick in real time.
    now = DateTime.utc(2026, 3, 1, 23, 10);
    await t.pump(const Duration(seconds: 15));
    expect(find.text('IN CLASS NOW · 50 MIN LEFT'), findsOneWidget);

    // Toggle real device reminders directly from the notifications page.
    await t.ensureVisible(find.text('Enable notifications'));
    await t.pumpAndSettle();
    await t.tap(find.text('Enable notifications'));
    await t.pumpAndSettle();
    expect(state.notificationsWanted, isTrue);
    expect(backend.requests, hasLength(1));

    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('midnight formats as 12 AM, Live sign-out clears reminder pref, emblem clears profileDraft, and disposed state guards async notifies', (t) async {
    expect(fmtMin(1440), '12 AM');
    expect(formatClock('24:00'), '12:00 AM');

    SharedPreferences.setMockInitialValues({'wf-reminders-v1-user-42': true});
    final prefs = await SharedPreferences.getInstance();
    final data = await t.runAsync(WFData.load);
    final account = _LiveTimetableFake();
    final notifications = ClassNotifications(backend: FakeBackend());
    final state = WFState(data!, mode: AppMode.live, prefs: prefs, timetable: account, notifications: notifications);
    expect(state.notificationsWanted, isTrue);

    await state.signOut();
    expect(state.notificationsWanted, isFalse);
    expect(prefs.getBool('wf-reminders-v1-user-42'), isFalse);

    // Abandoning Settings step 1 edit via header EmblemCrest clears profileDraft.
    final savedProfile = Profile(
      first: 'Ana', last: 'Reyes', id: '2023M0482', campus: 'La Paz (main campus)',
      college: data.wf['colleges'][0]['id'] as String,
      program: data.wf['colleges'][0]['programs'][0] as String,
      year: '3rd', section: 'B', consent: true,
    );
    final account2 = _LiveTimetableFake()
      ..details = {'wayfinder_profile': Map<String, dynamic>.from(savedProfile.toJson())};
    final notifications2 = ClassNotifications(backend: FakeBackend());
    final state2 = WFState(data, mode: AppMode.live, prefs: prefs, timetable: account2, notifications: notifications2);
    await t.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(WFApp(state: state2, initial: '/profile?step=1&edit=1'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, 'Abandoned');
    state2.profileDraft!.first = 'Abandoned';
    await t.tap(find.byType(EmblemCrest));
    await t.pumpAndSettle();
    expect(state2.profileDraft, isNull);
    await t.pumpWidget(const SizedBox());

    // Disposing WFState mid-flight does not throw on completion.
    final pendingRefresh = state2.refreshSchedule();
    state2.dispose();
    account2.loadGate.complete(const []);
    await pendingRefresh;
  });
}
