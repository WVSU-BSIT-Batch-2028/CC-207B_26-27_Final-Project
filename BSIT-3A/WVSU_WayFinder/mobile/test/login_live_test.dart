import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:wvsu_wayfinder/core/mode.dart';
import 'package:wvsu_wayfinder/data/schedule.dart';
import 'package:wvsu_wayfinder/wf/app.dart';
import 'package:wvsu_wayfinder/wf/core.dart';
import 'package:wvsu_wayfinder/wf/live/student_auth.dart';
import 'package:wvsu_wayfinder/wf/schedule.dart';
import 'package:wvsu_wayfinder/wf/ui.dart' show TabsBar;
import 'account_profile_test.dart' show Account;
import 'wf_smoke_test.dart' show loadFonts;

class LoginAccount extends Account {
  LoginAccount() { owner = null; }
  bool googleOpened = false;
  final changes = StreamController<String?>.broadcast();
  @override
  Stream<String?> get accountChanges => changes.stream;
  @override
  Future<List<ClassSession>> load(String owner) async => [];
  void signInWithGoogle() { googleOpened = true; owner = 'first'; changes.add(owner); }
}

class LoginAuth extends Fake implements StudentAuth {
  LoginAuth(this.account);
  final LoginAccount account;
  @override bool get pending => false;
  @override String? get error => null;
  @override void addListener(VoidCallback listener) {}
  @override void removeListener(VoidCallback listener) {}
  @override Future<void> signIn() async => account.signInWithGoogle();
}

class RefreshAccount extends LoginAccount {
  RefreshAccount() { owner = 'first'; }
  String subject = 'BIO 210 Original class';
  int loads = 0;
  @override
  Future<List<ClassSession>> load(String owner) async {
    loads++;
    return [ClassSession(id: 'class-1', subject: subject, weekday: 1,
      start: '09:00', end: '10:00', roomCodeRaw: 'QH 1')];
  }
}

void main() {
  setUpAll(loadFonts);
  for (final returning in [false, true]) {
    testWidgets('single Google button routes ${returning ? 'returning' : 'new'} users correctly', (t) async {
      final data = await t.runAsync(WFData.load);
      final account = LoginAccount();
      addTearDown(account.changes.close);
      if (returning) account.metadata = {'wayfinder_profile': {'first': 'Ana', 'last': 'Cruz', 'id': '2024M0012', 'college': 'cict', 'program': 'BS Information Technology', 'year': '3rd', 'section': 'B', 'campus': 'La Paz (main campus)', 'consent': true}};
      final state = WFState(data!, mode: AppMode.live, timetable: account, studentAuth: LoginAuth(account));
      await t.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(WFApp(state: state, initial: '/login'));
      await t.pumpAndSettle();
      expect(find.text('Continue with Google'), findsOneWidget);
      expect(find.text('Continue as guest'), findsOneWidget);
      expect(find.text('Sign in with email'), findsNothing);
      expect(find.text('Create account'), findsNothing);
      final entry = find.text('Continue with Google');
      await t.ensureVisible(entry);
      await t.pumpAndSettle();
      await t.tap(entry);
      await t.pumpAndSettle();
      expect(account.googleOpened, isTrue);
      expect(find.text('About you'), returning ? findsNothing : findsOneWidget);
      expect(state.signed, isTrue);
      if (returning) {
        GoRouter.of(t.element(find.byType(HomeScreen))).go('/profile?step=2');
        await t.pumpAndSettle();
        expect(find.byType(HomeScreen), findsOneWidget);
      } else {
        expect(find.text('Ana'), findsOneWidget);
      }
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    });
  }

  testWidgets('schedule refreshes on entry, manual action and foreground', (t) async {
    final data = await t.runAsync(WFData.load);
    final account = RefreshAccount();
    addTearDown(account.changes.close);
    final state = WFState(data!, mode: AppMode.live, timetable: account);
    await t.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(WFApp(state: state, initial: '/home'));
    await t.pumpAndSettle();
    expect(account.loads, 1);
    account.subject = 'BIO 210 Updated on entry';
    GoRouter.of(t.element(find.byType(HomeScreen))).go('/schedule?view=week&day=1');
    await t.pumpAndSettle();
    expect(find.text('Updated on entry'), findsOneWidget);
    account.subject = 'BIO 210 Updated manually';
    await t.tap(find.text('Refresh timetable'));
    await t.pumpAndSettle();
    expect(find.text('Updated manually'), findsOneWidget);
    account.subject = 'BIO 210 Updated on resume';
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    expect(find.text('Updated on resume'), findsOneWidget);
    expect(account.loads, 4);
    await t.pumpWidget(const SizedBox());
  });

  test('same-account requests share a read and a late old-account response is discarded', () async {
    final data = await WFData.load();
    final account = _PendingTimetable();
    final state = WFState(data, mode: AppMode.live, timetable: account);
    addTearDown(state.dispose);
    final first = state.refreshSchedule();
    expect(state.refreshSchedule(), same(first));
    final firstRead = account.reads.single;
    account.owner = 'second';
    final second = state.refreshSchedule();
    account.reads.last.complete([_meeting('BIO 210 Second class')]);
    await second;
    firstRead.complete([_meeting('CHEM 210 First class')]);
    await first;
    expect(account.reads, hasLength(2));
    expect(state.saved?.single.title, 'Second class');
  });

  test('a post-write refresh waits for a new snapshot and keeps the import draft', () async {
    final data = await WFData.load();
    final account = _PendingTimetable();
    final state = WFState(data, mode: AppMode.live, timetable: account);
    addTearDown(state.dispose);
    final first = state.refreshSchedule();
    final draft = <Subject>[];
    state.draft = draft;
    final postWrite = state.refreshSchedule(afterWrite: true);
    expect(account.reads, hasLength(1));
    account.reads.first.complete([_meeting('BIO 210 Before write')]);
    await first;
    await Future<void>.delayed(Duration.zero);
    expect(account.reads, hasLength(2));
    account.reads.last.complete([_meeting('BIO 210 After write')]);
    await postWrite;
    expect(state.saved?.single.title, 'After write');
    expect(state.draft, same(draft));
  });

  testWidgets('guest timetable sign-in prompt uses WVSU Google instead of email/password', (t) async {
    final data = await t.runAsync(WFData.load);
    final account = LoginAccount();
    addTearDown(account.changes.close);
    final auth = LoginAuth(account);
    final state = WFState(data!, mode: AppMode.live, timetable: account, studentAuth: auth);
    await t.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(WFApp(state: state, initial: '/manual'));
    await t.pumpAndSettle();

    await t.enterText(find.byType(TextField).at(0), 'CIT 213');
    await t.enterText(find.byType(TextField).at(1), '7:00 AM');
    await t.enterText(find.byType(TextField).at(2), '8:00 AM');
    await t.enterText(find.byType(TextField).at(3), 'ICT 306');
    await t.ensureVisible(find.text('Save class'));
    await t.pumpAndSettle();
    await t.tap(find.text('Save class'));
    await t.pumpAndSettle();

    expect(find.text('Sign in to My Schedule'), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);
    expect(find.text('Create an account'), findsNothing);
    expect(find.text('Password'), findsNothing);

    await t.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Cancel')));
    await t.pumpAndSettle();
    expect(account.googleOpened, isFalse);

    await t.tap(find.text('Save class'));
    await t.pumpAndSettle();
    await t.tap(find.text('Continue with Google'));
    await t.pumpAndSettle();
    expect(account.googleOpened, isTrue);
    expect(account.userId, 'first');
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('Live guests keep bottom navigation on Map and Directory, and Directory clear button updates while typing', (t) async {
    final data = await t.runAsync(WFData.load);
    final account = LoginAccount();
    addTearDown(account.changes.close);
    final state = WFState(data!, mode: AppMode.live, timetable: account, studentAuth: LoginAuth(account));
    await t.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => t.binding.setSurfaceSize(null));

    await t.pumpWidget(WFApp(state: state, initial: '/login'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Continue as guest'));
    await t.tap(find.text('Continue as guest'));
    await t.pumpAndSettle();
    expect(state.signed, isFalse);
    expect(find.byType(TabsBar), findsOneWidget);

    await t.tap(find.descendant(of: find.byType(TabsBar), matching: find.text('Map')));
    await t.pumpAndSettle();
    expect(find.byType(TabsBar), findsOneWidget);

    await t.tap(find.descendant(of: find.byType(TabsBar), matching: find.text('Directory')));
    await t.pumpAndSettle();
    expect(find.byType(TabsBar), findsOneWidget);
    expect(find.text('Explore WVSU'), findsNothing);

    // Clear (X) button appears while typing before submitting on non-process tabs too.
    expect(find.byTooltip('Clear search'), findsNothing);
    await t.enterText(find.byType(TextField), 'Registrar');
    await t.pump();
    expect(find.byTooltip('Clear search'), findsOneWidget);
    await t.tap(find.byTooltip('Clear search'));
    await t.pump();
    expect(find.byTooltip('Clear search'), findsNothing);

    await t.tap(find.text('Rooms'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'QH');
    await t.pump();
    expect(find.byTooltip('Clear search'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
}

ClassSession _meeting(String subject) => ClassSession(id: subject, subject: subject, weekday: 1,
  start: '09:00', end: '10:00', roomCodeRaw: 'QH 1');

class _PendingTimetable extends Account {
  final reads = <Completer<List<ClassSession>>>[];
  @override
  Future<List<ClassSession>> load(String owner) {
    final read = Completer<List<ClassSession>>();
    reads.add(read);
    return read.future;
  }
}
