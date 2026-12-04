import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wvsu_wayfinder/core/config.dart';
import 'package:wvsu_wayfinder/core/mode.dart';
import 'package:wvsu_wayfinder/data/faculty_repository.dart';
import 'package:wvsu_wayfinder/data/processes_repository.dart';
import 'package:wvsu_wayfinder/data/schedule.dart' show ClassSession;
import 'package:wvsu_wayfinder/data/schedule_import.dart';
import 'package:wvsu_wayfinder/screens/import_schedule_screen.dart';
import 'package:wvsu_wayfinder/wf/app.dart';
import 'package:wvsu_wayfinder/wf/core.dart';
import 'package:wvsu_wayfinder/wf/faculty.dart';
import 'package:wvsu_wayfinder/wf/live/student_timetable.dart';
import 'package:wvsu_wayfinder/wf/map_catalog.dart';
import 'package:wvsu_wayfinder/wf/processes.dart';
import 'package:wvsu_wayfinder/wf/ui.dart';

Future<WFData> open(WidgetTester t, String route, {Map? paths, FacultyRepository? faculty, AppMode mode = AppMode.demo}) async {
  final data = await t.runAsync(() => WFData.load());
  if (paths != null) data!.catalog.data['paths'] = paths;
  await t.binding.setSurfaceSize(const Size(390, 844));
  await t.pumpWidget(WFApp(state: WFState(data!, facultyRepository: faculty, mode: mode), initial: route));
  await t.pump(const Duration(milliseconds: 600));
  return data;
}

class _StalledTimetable implements StudentTimetable {
  final firstRead = Completer<List<ClassSession>>();
  int reads = 0;

  @override
  String get userId => 'student';
  @override
  Map<String, dynamic> get profileDetails => const {};
  @override
  String? get email => null;
  @override
  Stream<String?> get accountChanges => const Stream.empty();
  @override
  Future<List<ClassSession>> load(String owner) async {
    if (reads++ == 0) return firstRead.future;
    return parseScheduleText(
      'Subject Code | Description | Day | Time | Room\n'
      'BIO 210 | Ecology | Monday | 10:00-12:00 | QH 1',
    ).sessions;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _VerifiedFaculty implements FacultyRepository {
  static const member = Faculty(recordId: 'test-instructor', fullName: 'Test Instructor', positionTitle: 'Instructor',
    officialEmail: 'teacher@example.test', officeHours: 'Monday, 10 AM', officePlaceId: 'room-quezon-hall-f1-qh1',
    officeName: 'QH 1', officeFloor: 1, officeParentId: 'bldg-quezon-hall', officeParentName: 'Quezon Hall');

  @override
  bool get isDemo => false;

  @override
  Future<Faculty?> get(String id) async => member.recordId == id ? member : null;

  @override
  Future<List<Faculty>> search(String query) async => query == 'Instructor' ? [member] : [];
}

Future<void> loadFonts() async {
  final fira = FontLoader('Fira Sans')..addFont(rootBundle.load('assets/wf/fonts/FiraSans-Regular.ttf'))..addFont(rootBundle.load('assets/wf/fonts/FiraSans-SemiBold.ttf'))..addFont(rootBundle.load('assets/wf/fonts/FiraSans-Bold.ttf'));
  final sig = FontLoader('Signika')..addFont(rootBundle.load('assets/wf/fonts/Signika.ttf'));
  await Future.wait([fira.load(), sig.load()]);
}

void main() {
  setUpAll(loadFonts);

  testWidgets('Demo shows its indicator and uses samples without a backend connection', (t) async {
    final config = AppConfig.fromEnvironment(mode: AppMode.demo);
    expect(config.supabaseUrl, isEmpty);
    expect(config.supabasePublishableKey, isEmpty);
    expect(config.mapTilerKey, isEmpty);
    await open(t, '/directory?tab=faculty');
    await t.runAsync(() async {
      final state = t.widget<WFApp>(find.byType(WFApp)).state;
      expect(state.services.walkingGraph, isNull);
      expect(await state.faculty!.search(''), isNotEmpty);
    });
    await t.pumpAndSettle();
    expect(find.text('Demo Mode'), findsOneWidget);
    expect(find.text('Sample faculty records'), findsOneWidget);
  });

  testWidgets('student state and preferences are separate across Demo, Live, and old prototype keys', (t) async {
    final data = (await t.runAsync(WFData.load))!;
    SharedPreferences.setMockInitialValues({'wf-state-v1': '{"signed":true}'});
    final prefs = await SharedPreferences.getInstance();
    final demo = WFState(data, mode: AppMode.demo, prefs: prefs);
    demo.update(() {
      demo.signed = true;
      demo.saved = demo.copySchedule();
      demo.profile = Profile(first: 'Demo Student', last: 'Fixture', campus: 'Main Campus');
      demo.procDone['transcript'] = [1];
    });
    final live = WFState(data, mode: AppMode.live, prefs: prefs);
    expect(live.signed, isFalse);
    expect(live.saved, isNull);
    expect(live.profile, isNull);
    expect(live.procDone, isEmpty);
    live.update(() {
      live.saved = [Subject('BIO 210', 'Ecology', null, [Meeting(3, '7:00 AM', '8:00 AM', 'QH 1')])];
      live.weekDay = 4;
    });
    live.sendReminder(force: true);
    expect(live.notes, isEmpty);
    final restoredDemo = WFState(data, mode: AppMode.demo, prefs: prefs);
    expect(restoredDemo.signed, isTrue);
    expect(restoredDemo.saved, hasLength(7));
    expect(restoredDemo.profile!.first, 'Demo Student');
    expect(restoredDemo.procDone['transcript'], [1]);
    final restoredLive = WFState(data, mode: AppMode.live, prefs: prefs);
    expect(restoredLive.saved!.single.code, 'BIO 210');
    expect(restoredLive.weekDay, 4);
    expect(restoredLive.profile, isNull);
  });

  testWidgets('Live stays empty and ignores the sample Home flags', (t) async {
    await open(t, '/home?returning=1', mode: AppMode.live);
    final state = t.widget<WFApp>(find.byType(WFApp)).state;
    expect(state.signed, isFalse);
    expect(state.saved, isNull);
    expect(find.text('Demo Mode'), findsNothing);
    expect(find.textContaining('Juan'), findsNothing);
    expect(find.text('Add a class by hand'), findsOneWidget);
    await t.tap(find.text('Add a class by hand'));
    await t.pumpAndSettle();
    await t.tap(find.text('Save class'));
    await t.pumpAndSettle();
    expect(find.textContaining('Enter a subject and room'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  for (final (path, message) in [
    ('/signing-in', 'Student sign-in is not available yet.'),
    ('/profile', 'Go to sign-in'),
    ('/lock', 'Class reminders are not available yet.'),
    ('/class/CIT%20213/1', 'This class meeting is not in your saved schedule.'),
    ('/directory/process/unknown-process', 'This process guide is unavailable.'),
  ]) {
    testWidgets('Live shows an unavailable state for $path', (t) async {
      await open(t, path, mode: AppMode.live);
      expect(find.text(message), findsOneWidget);
      expect(find.text('Demo Mode'), findsNothing);
    });
  }

  testWidgets('Live shows the Activity Design process guide and stops map', (t) async {
    await open(t, '/directory/process/activity', mode: AppMode.live);
    expect(find.text('Get an Activity Design approved'), findsOneWidget);
    expect(find.text('Buildings to walk to'), findsOneWidget);
    expect(find.text('Show all stops on map'), findsOneWidget);
    await t.tap(find.text('Show all stops on map'));
    await t.pumpAndSettle();
    expect(find.text('Back to activity design steps'), findsOneWidget);
    expect(find.text('Buildings to walk to'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('Live Home can retry a stalled timetable fetch', (t) async {
    final data = await t.runAsync(WFData.load);
    final account = _StalledTimetable();
    final state = WFState(data!, mode: AppMode.live, timetable: account);
    await t.pumpWidget(WFApp(state: state, initial: '/home'));
    expect(find.text('Loading your saved timetable…'), findsOneWidget);
    await t.pump(WFState.scheduleLoadTimeout);
    expect(find.text('Loading your saved timetable…'), findsNothing);
    expect(find.text('Retry timetable'), findsOneWidget);

    await t.tap(find.text('Retry timetable'));
    await t.pumpAndSettle();
    expect(state.saved?.single.code, 'BIO 210');
    expect(state.scheduleError, isNull);
    account.firstRead.complete([]);
    await t.pump();
    expect(state.saved?.single.code, 'BIO 210');
    await t.pumpWidget(const SizedBox());
    state.dispose();
  });

  testWidgets('Live Home summarizes tomorrow and keeps timetable tools below the schedule', (t) async {
    await open(t, '/home', mode: AppMode.live);
    final app = t.widget<WFApp>(find.byType(WFApp));
    final state = app.state;
    final tomorrow = state.todayDay % 7 + 1;
    state.update(() {
      state.saved = [
        Subject('BIO 210', 'Ecology', null, [
          Meeting(tomorrow, '7:00 AM', '8:00 AM', 'QH 1'),
        ]),
      ];
    });
    await t.pumpAndSettle();
    expect(find.text('Ecology'), findsWidgets);
    expect(find.text('1'), findsWidgets);
    expect(find.text('day to start'), findsOneWidget);
    expect(find.text('Find classroom'), findsOneWidget);
    expect(find.textContaining('7:00', skipOffstage: true), findsWidgets);
    expect(find.text('Add a class by hand'), findsNothing);

    final openDay = find.text('View day in My Schedule');
    await t.scrollUntilVisible(openDay, 180, scrollable: find.byType(Scrollable).first);
    expect(find.text('Class tomorrow'), findsOneWidget);
    await t.tap(openDay);
    await t.pumpAndSettle();
    expect(state.weekDay, tomorrow);
    expect(find.text('Upload additional classes'), findsNothing);
    final manage = find.text('Manage timetable');
    final verticalScroll = find
        .byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        )
        .last;
    await t.scrollUntilVisible(manage, 240, scrollable: verticalScroll);
    await t.ensureVisible(manage);
    await t.tap(manage);
    await t.pumpAndSettle();
    await t.scrollUntilVisible(
      find.text('Replace timetable'),
      120,
      scrollable: verticalScroll,
    );
    expect(find.text('Upload additional classes'), findsOneWidget);
    expect(find.text('Replace timetable'), findsOneWidget);
    expect(find.text('Sign out'), findsNothing);
  });

  testWidgets('Live imports and confirms a timetable in its own schedule', (t) async {
    ImportScheduleScreen.debugImport = () async => parseScheduleText(
      'Subject Code | Description | Day | Time | Room | Faculty\n'
      'CHEM 272 | Biochemistry II | Sunday | 10:00-12:00 | RH 203 | Dr Example',
    );
    addTearDown(() => ImportScheduleScreen.debugImport = null);
    await open(t, '/schedule', mode: AppMode.live);
    final state = t.widget<WFApp>(find.byType(WFApp)).state;
    await t.ensureVisible(find.text('Upload timetable'));
    await t.tap(find.text('Upload timetable'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('choose-schedule')));
    await t.pumpAndSettle();
    expect(state.saved, isNull);
    expect(find.text('Confirm 1 class'), findsOneWidget);
    await t.tap(find.byKey(const Key('save-import')));
    await t.pumpAndSettle();
    expect(find.text('Your schedule is saved'), findsOneWidget);
    final course = state.saved!.single;
    expect(course.code, 'CHEM 272');
    expect(course.title, 'Biochemistry II');
    expect(course.m.single.day, 7);
    expect(course.m.single.professor, 'Dr Example');
    final roundTrip = Subject.from(course.toJson()).m.single;
    expect(roundTrip.professor, 'Dr Example');
    expect(roundTrip.room, 'RH 203');
    expect(await state.importScheduleClasses(
      parseScheduleText('Subject Code | Day | Time | Room\nCHEM 272 | Sunday | 10:00-12:00 | RH203').sessions,
    ), 0);
    await t.ensureVisible(find.text('View my week'));
    await t.tap(find.text('View my week'));
    await t.pumpAndSettle();
    expect(find.text('My schedule'), findsOneWidget);
    GoRouter.of(t.element(find.text('My schedule'))).go('/class/CHEM%20272/0');
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Dr Example'));
    await t.tap(find.text('Dr Example'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'Professor name'), 'Prof Updated');
    await t.tap(find.text('Save professor'));
    await t.pumpAndSettle();
    expect(state.saved!.single.m.single.professor, 'Prof Updated');
    expect(find.text('Prof Updated'), findsOneWidget);
    final router = GoRouter.of(t.element(find.text('Prof Updated')));
    final edit = find.text('Edit class details');
    await t.ensureVisible(edit);
    await t.tap(edit);
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextFormField, 'Class description'), 'Applied Biochemistry');
    await t.enterText(find.widgetWithText(TextFormField, 'Classroom code'), 'QH 1');
    await t.tap(find.text('Save changes'));
    await t.pumpAndSettle();
    expect(state.saved!.single.title, 'Applied Biochemistry');
    expect(state.saved!.single.m.single.room, 'QH 1');

    ImportScheduleScreen.debugImport = () async => parseScheduleText(
      'Subject Code | Description | Day | Time | Room\n'
      'BIO 210 | Ecology | Monday | 10:00-12:00 | QH 2',
    );
    router.go('/scan?replace=1');
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('choose-schedule')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('save-import')));
    await t.pumpAndSettle();
    expect(find.text('Replace your timetable?'), findsOneWidget);
    expect(state.saved!.single.code, 'CHEM 272');
    await t.tap(find.widgetWithText(FilledButton, 'Replace timetable'));
    await t.pumpAndSettle();
    expect(state.saved!.single.code, 'BIO 210');

  });

  testWidgets('redesigned faculty search opens a verified profile and links to its room', (t) async {
    await open(t, '/directory?tab=faculty&q=Instructor', faculty: _VerifiedFaculty(), mode: AppMode.live);
    await t.pumpAndSettle();
    await t.tap(find.text('Test Instructor'));
    await t.pumpAndSettle();
    expect(find.text('teacher@example.test'), findsOneWidget);
    expect(find.text('Monday, 10 AM'), findsOneWidget);
    await t.tap(find.text('Show office on map'));
    await t.pumpAndSettle();
    expect(t.widget<FloorPlan>(find.byType(FloorPlan)).hlLabel, 'QH 1');
  });
  for (final r in ['/home?returning=1', '/scan/review', '/schedule?view=week&day=3', '/map/place/quezon-hall?floor=1&room=QH%201&settled=1', '/map/route?from=cict-building&to=quezon-hall&walk=done&preview=1', '/directory/process/transcript', '/directory', '/notifications', '/map']) {
    testWidgets('renders $r', (t) async { await open(t, r); expect(t.takeException(), isNull);
      // Screens must fill the phone (regression: a collapsed Stack left every screen blank).
      expect(t.getSize(find.byType(Scaffold).last).height, greaterThan(400)); await t.pumpWidget(const SizedBox()); await t.pump(const Duration(seconds: 13)); });
  }
  testWidgets('all SQL room records are map destinations on the corresponding plan', (t) async {
    final data = await open(t, '/map');
    final rows = data.catalog.data['rooms'] as List;
    final buildings = data.catalog.data['buildings'] as List;
    expect(rows.length, 424);
    expect(buildings.length, 21);
    expect((data.catalog.data['plans'] as List).length, 49);
    expect((data.catalog.data['spots'] as List).length, 415);
    for (final building in buildings) {
      final place = data.places[building['app']] as Map;
      final expected = rows.where((r) => r['building_id'] == building['id']).toList();
      expect((place['rooms'] as Map).keys, expected.map((r) => r['id']));
      for (final room in expected) {
        final view = resolveRoom(place, room['id'] as String)!;
        expect(view['floor'], room['floor']);
        expect((place['plans'] as Map)['${view['planFloor']}'], isNotNull);
      }
    }
    await t.pumpWidget(const SizedBox());
  });
  for (final (query, title, building, floor) in [
    ('QH-1', 'QH 1', 'bldg-quezon-hall', 1), ('ICT-106', 'ICT 106', 'bldg-cict-building', 1), ('ICT306', 'ICT 306', 'bldg-cict-building', 3),
  ]) {
    testWidgets('Map search opens the matching SQL code and highlight on its floor', (t) async {
      await open(t, '/map?q=$query');
      await t.tap(find.text(title).first);
      await t.pumpAndSettle();
      final plan = t.widget<FloorPlan>(find.byType(FloorPlan));
      expect(plan.plan['building_id'], building);
      expect(plan.plan['floor'], floor);
      expect(plan.hlLabel, title);
      expect(plan.hl?['rect'], isNotNull);
      await t.pumpWidget(const SizedBox());
    });
  }
  testWidgets('a room with no floor number or highlight still opens its plan', (t) async {
    await open(t, '/map?q=MC%20LOBBY');
    await t.tap(find.widgetWithText(Row2, 'MC LOBBY'));
    await t.pumpAndSettle();
    final plan = t.widget<FloorPlan>(find.byType(FloorPlan));
    expect(plan.plan['floor'], isNull);
    expect(plan.hl, isNull);
    expect(find.text('Room position not recorded on the floor plan.'), findsOneWidget);
  });
  testWidgets('a named start with no documented path keeps the room details available', (t) async {
    await open(t, '/map/route?from=unlinked-start&to=quezon-hall&room=QH%201');
    await t.pumpAndSettle();
    expect(find.textContaining('Walking route unavailable'), findsOneWidget);
    expect(find.text('Preview walk'), findsNothing);
    await t.tap(find.text('View destination details'));
    await t.pumpAndSettle();
    expect(t.widget<FloorPlan>(find.byType(FloorPlan)).hlLabel, 'QH 1');
  });
  testWidgets('Live opens the mapped Main Gate walk through Directions', (t) async {
    await open(t, '/map/start?for=quezon-hall&places=1', mode: AppMode.live);
    await t.ensureVisible(find.text('Main Gate'));
    await t.tap(find.text('Main Gate'));
    await t.pumpAndSettle();
    expect(find.textContaining('Follows the red-line map'), findsOneWidget);
    await t.tap(find.text('Walking steps'));
    await t.pumpAndSettle();
    expect(find.text('Arrive at Quezon Hall'), findsOneWidget);
  });
  testWidgets('filters campus starts and keeps the selected classroom', (t) async {
    await open(t, '/map/start?for=quezon-hall&room=QH%201&places=1', mode: AppMode.live);
    await t.enterText(find.byType(TextField), 'dentistry');
    await t.pumpAndSettle();
    expect(find.text('Library'), findsNothing);
    await t.tap(find.text('College of Dentistry'));
    await t.pumpAndSettle();
    expect(find.text('QH 1'), findsOneWidget);
    expect(find.textContaining('Follows the red-line map'), findsOneWidget);
  });
  testWidgets('snaps a dropped pin to a red walkway and preserves the destination room', (t) async {
    final data = await open(t, '/map/pin?for=quezon-hall&room=QH%201', mode: AppMode.live);
    final mapFinder = find.byType(CampusMap);
    final map = t.widget<CampusMap>(mapFinder);
    final rect = t.getRect(mapFinder), view = map.vb!;
    final scale = (rect.width / view.width).clamp(0.0, rect.height / view.height);
    Offset screenPoint(Offset point) => rect.center + (point - view.center) * scale;
    await t.tapAt(screenPoint(const Offset(14, 170)));
    await t.pump();
    expect(find.textContaining('too far from a mapped walkway'), findsOneWidget);
    final segment = data.mappedWalkways.segments.first;
    final pin = (segment.a + segment.b) / 2 + const Offset(0, 1);
    final snap = data.mappedWalkways.snap(pin)!;
    expect(snap.point, isNot(pin));
    expect(data.mappedWalkways.routeFromPin(pin, 'quezon-hall')!['pts'].first, [snap.point.dx, snap.point.dy]);
    await t.tapAt(screenPoint(pin));
    await t.pumpAndSettle();
    expect(find.textContaining('highlighted point on the walkway'), findsOneWidget);
    await t.tap(find.text('Use this point'));
    await t.pumpAndSettle();
    expect(find.text('QH 1'), findsOneWidget);
    await t.tap(find.text('Walking steps'));
    await t.pumpAndSettle();
    expect(find.text('Start at Walkway near your pin'), findsOneWidget);
  });
  testWidgets('Swap keeps walking directions open and building cards ask for a fresh start', (t) async {
    await open(t, '/map/start?for=quezon-hall&places=1', mode: AppMode.live);
    await t.ensureVisible(find.text('Main Gate'));
    await t.tap(find.text('Main Gate'));
    await t.pumpAndSettle();
    await t.tap(find.text('Swap'));
    await t.pumpAndSettle();
    await t.tap(find.text('Walking steps'));
    await t.pumpAndSettle();
    final arrival = find.text('Arrive at Main Gate');
    await t.dragUntilVisible(arrival, find.byType(ListView).last, const Offset(0, -180));
    expect(arrival, findsOneWidget);
    Navigator.of(t.element(arrival)).pop();
    await t.pumpAndSettle();
    await t.tap(find.text('Swap'));
    await t.pumpAndSettle();
    await t.tap(find.text('Destination'));
    await t.pumpAndSettle();
    expect(find.textContaining('Check walking directions from'), findsNothing);
    final choose = find.text('Choose a starting point');
    await t.ensureVisible(choose);
    await t.tap(choose);
    await t.pumpAndSettle();
    expect(find.text('Choose a campus place'), findsOneWidget);
    expect(find.text('Current'), findsNothing);
  });
  testWidgets('Live can browse campus and route to a building outside the map shortcuts', (t) async {
    await open(t, '/map?routeFrom=main-gate', mode: AppMode.live);
    final map = t.widget<CampusMap>(find.byType(CampusMap));
    expect(map.cover, isFalse);
    expect(map.vb!.width, 390);
    final recenter = find.byWidgetPredicate((widget) => widget is IconButton && widget.tooltip == 'Show the whole campus');
    expect(t.widget<IconButton>(recenter).onPressed, isNull);
    await t.tap(find.byTooltip('Zoom in'));
    await t.pumpAndSettle();
    expect(t.widget<IconButton>(recenter).onPressed, isNotNull);
    await t.tap(find.byTooltip('Show the whole campus'));
    await t.pumpAndSettle();
    expect(t.widget<IconButton>(recenter).onPressed, isNull);
    await t.tap(find.text('Colleges & classrooms'));
    await t.pumpAndSettle();
    expect(t.widget<CampusMap>(find.byType(CampusMap)).category, 'academic');
    await t.tap(find.text('Browse all'));
    await t.pumpAndSettle();
    final dentistry = find.widgetWithText(Row2, 'College of Dentistry');
    await t.ensureVisible(dentistry);
    await t.tap(dentistry);
    await t.pumpAndSettle();
    expect(find.textContaining('Follows the red-line map'), findsOneWidget);
    await t.tap(find.text('Walking steps'));
    await t.pumpAndSettle();
    final arrival = find.text('Arrive at College of Dentistry');
    await t.dragUntilVisible(arrival, find.byType(ListView).last, const Offset(0, -180));
    expect(arrival, findsOneWidget);
  });
  testWidgets('synthetic route ends at the documented entrance and returns from QH 1', (t) async {
    final paths = jsonDecode(File('test/fixtures/wf_cict_route.json').readAsStringSync()) as Map;
    await open(t, '/map/start?for=quezon-hall&room=QH%201&places=1', paths: paths);
    await t.tap(find.text('CICT Building'));
    await t.pumpAndSettle();
    expect(find.text('Test Quezon Hall door'), findsOneWidget);
    await t.tap(find.text('Preview walk'));
    await t.pump(const Duration(milliseconds: 100));
    await t.tap(find.text('Skip to entrance'));
    await t.pumpAndSettle();
    await t.tap(find.text('Open Floor 1'));
    await t.pumpAndSettle();
    expect(t.widget<FloorPlan>(find.byType(FloorPlan)).hlLabel, 'QH 1');
    await t.tap(find.text('Route'));
    await t.pumpAndSettle();
    expect(find.text('Replay'), findsOneWidget);
    expect(find.text('Test Quezon Hall door'), findsOneWidget);
  });
  testWidgets('changing destination keeps the start and red-line preview', (t) async {
    await open(t, '/map/route?from=cict-building&to=quezon-hall&preview=1');
    await t.tap(find.text('Change destination'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'College of Dentistry');
    await t.testTextInput.receiveAction(TextInputAction.search);
    await t.pumpAndSettle();
    final result = find.widgetWithText(Row2, 'College of Dentistry').first;
    expect(t.widget<Row2>(result).to, '/map/route?from=cict-building&to=cod&preview=1');
    await t.tap(result);
    await t.pumpAndSettle();
    expect(find.text('Route preview'), findsOneWidget);
    expect(find.text('CICT Building'), findsOneWidget);
    expect(find.text('Preview walk'), findsOneWidget);
  });

  testWidgets('class reminder banner shows over Home', (t) async {
    await open(t, '/home?returning=1');
    await t.pump(const Duration(seconds: 4));
    await t.pump(const Duration(milliseconds: 700));
    expect(t.takeException(), isNull);
    expect(find.text('CIT 251 in 15 min'), findsOneWidget);
    await t.pumpWidget(const SizedBox()); await t.pump(const Duration(seconds: 13));
  });

  testWidgets('animated splash, intro slides (including timetable scanner), and login render cleanly', (t) async {
    await open(t, '/welcome', mode: AppMode.live);
    await t.binding.setSurfaceSize(const Size(500, 900));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pump();
    expect(t.getSize(find.byType(Scaffold)), const Size(500, 900));
    expect(
      t.getSize(find.byWidgetPredicate(
        (w) => w is Container && w.decoration is BoxDecoration && (w.decoration as BoxDecoration).gradient != null,
      ).first),
      const Size(500, 900),
    );
    expect(find.text('WEST VISAYAS STATE UNIVERSITY'), findsOneWidget);
    await t.pump(const Duration(seconds: 3));
    await t.pumpAndSettle();
    expect(find.text('Your next class, at a glance.'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Next'));
    await t.pumpAndSettle();
    expect(find.text('Walk there, turn by turn.'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Next'));
    await t.pumpAndSettle();
    expect(find.text('Scan your timetable once.'), findsOneWidget);
    expect(find.text('7 of 7 subjects read'), findsOneWidget);
    await t.tap(find.text('Get started'));
    await t.pumpAndSettle();
    expect(find.text('Find your next class.'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('Live opens Main Gate place details without crashing when plans is null', (t) async {
    await open(t, '/map?q=Main%20Gate', mode: AppMode.live);
    await t.tap(find.widgetWithText(Row2, 'Entrance (Main Gate)').first);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.text('Entrance (Main Gate)'), findsOneWidget);
    expect(find.text('Choose a starting point'), findsOneWidget);
    expect(find.text('View outline'), findsOneWidget);
  });

  testWidgets('unknown office, blueprint, and unmapped stop IDs fail safely without TypeError', (t) async {
    await open(t, '/directory/office/unknown-office', mode: AppMode.live);
    expect(t.takeException(), isNull);
    expect(find.text('This office record is unavailable.'), findsOneWidget);

    final router = GoRouter.of(t.element(find.text('This office record is unavailable.')));
    router.go('/map/blueprint/unknown-building');
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.text('Explore campus'), findsOneWidget);

    final data = t.widget<WFApp>(find.byType(WFApp)).state.data;
    data.wf['processes']['missing-shape'] = {
      'title': 'Missing Shape Test',
      'short': 'Test',
      'office': 'registrar',
      'steps': [
        {'place': 'research-and-development-center', 'title': 'Visit', 'body': 'Check desk.'},
      ],
    };
    router.go('/map/stops?pid=missing-shape');
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.text('This process guide is unavailable.'), findsOneWidget);
  });

  testWidgets('TabsBar clears bottom inset at 1.5x font scale; RouteScreen and StopsScreen handle short screens and long pill names', (t) async {
    final fitted = fitPoints([const Offset(10, 20), const Offset(200, 300)], const Size(300, 40), const EdgeInsets.all(60));
    expect(fitted.k, greaterThan(0));
    expect(fitted.k.isFinite, isTrue);
    expect(fitted.o.isFinite, isTrue);

    final data = await t.runAsync(WFData.load);
    final state = WFState(data!, mode: AppMode.live);
    await t.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => t.binding.setSurfaceSize(null));

    await t.pumpWidget(MediaQuery(
      data: const MediaQueryData(
        size: Size(390, 844),
        padding: EdgeInsets.only(bottom: 34),
        textScaler: TextScaler.linear(1.5),
      ),
      child: WFApp(state: state, initial: '/home'),
    ));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(t.getSize(find.byType(TabsBar)).height, greaterThan(78));

    // Short/landscape RouteScreen (<= 325px height) with a long destination room label.
    await t.binding.setSurfaceSize(const Size(560, 300));
    await t.pumpWidget(WFApp(
      key: UniqueKey(),
      state: state,
      initial: '/map/route?from=cict-building&to=quezon-hall&room=${Uri.encodeComponent('Very Long University Student Affairs and Cultural Conference Room')}',
    ));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);

    // Short/landscape StopsScreen (<= 520px height).
    await t.binding.setSurfaceSize(const Size(560, 480));
    GoRouter.of(t.element(find.text('Route preview'))).go('/map/stops?pid=activity');
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.text('Buildings to walk to'), findsOneWidget);
  });

  testWidgets('BlueprintScreen keeps office param across sheets; LiveProcess and FacultyList reload on prop changes', (t) async {
    final data = (await t.runAsync(WFData.load))!;
    // Find a valid blueprint image path in the bundle and configure a 2-sheet building with an office.
    final sampleBp = data.places.values
        .map((p) => (p['blueprints'] as List? ?? const []))
        .firstWhere((bps) => bps.isNotEmpty)
        .first as Map;
    final multiPlaceId = 'library';
    final origBps = data.places[multiPlaceId]['blueprints'];
    data.places[multiPlaceId]['blueprints'] = [
      {'label': 'Sheet 1', 'src': sampleBp['src']},
      {'label': 'Sheet 2', 'src': sampleBp['src']},
    ];
    addTearDown(() => data.places[multiPlaceId]['blueprints'] = origBps);
    final officeEntry = data.offices.entries.firstWhere((e) => e.value['place'] == multiPlaceId, orElse: () => data.offices.entries.first);
    final state = WFState(data, mode: AppMode.live);
    await t.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => t.binding.setSurfaceSize(null));

    await t.pumpWidget(WFApp(state: state, initial: '/map/blueprint/$multiPlaceId?office=${officeEntry.key}'));
    await t.pumpAndSettle();
    await t.tap(find.text('Sheet 2'));
    await t.pumpAndSettle();
    expect(find.textContaining(officeEntry.value['name'] as String), findsWidgets);

    // _FacultyRequestState reloads when FacultyList.query changes on the same widget instance.
    final facRepo = _QueryFacultyRepo();
    final procRepo = _SwitchProcessRepo();
    final svcState = WFState(data, mode: AppMode.live, facultyRepository: facRepo, processesRepository: procRepo);
    await t.pumpWidget(WF(state: svcState, child: const MaterialApp(home: Scaffold(body: FacultyList(query: 'alpha')))));
    await t.pumpAndSettle();
    expect(find.text('Dr Alpha'), findsOneWidget);
    await t.pumpWidget(WF(state: svcState, child: const MaterialApp(home: Scaffold(body: FacultyList(query: 'beta')))));
    await t.pumpAndSettle();
    expect(find.text('Dr Beta'), findsOneWidget);

    // _LiveProcessScreenState reloads when widget.id changes.
    await t.pumpWidget(WF(state: svcState, child: const MaterialApp(home: LiveProcessScreen(id: 'proc-a'))));
    await t.pumpAndSettle();
    expect(find.text('Guide Alpha'), findsOneWidget);
    await t.pumpWidget(WF(state: svcState, child: const MaterialApp(home: LiveProcessScreen(id: 'proc-b'))));
    await t.pumpAndSettle();
    expect(find.text('Guide Beta'), findsOneWidget);
  });
}

class _QueryFacultyRepo implements FacultyRepository {
  @override
  bool get isDemo => false;
  @override
  Future<Faculty?> get(String id) async => null;
  @override
  Future<List<Faculty>> search(String query) async => [
    Faculty(recordId: query, fullName: query == 'beta' ? 'Dr Beta' : 'Dr Alpha'),
  ];
}

class _SwitchProcessRepo implements ProcessesRepository {
  @override
  bool get isDemo => false;
  @override
  Future<ProcessGuide?> get(String id) async => ProcessGuide(
    id: id,
    name: id == 'proc-b' ? 'Guide Beta' : 'Guide Alpha',
    steps: const [],
    documents: const [],
    notes: const [],
    isDemo: false,
  );
  @override
  Future<List<ProcessGuide>> list(String query) async => const [];
}

