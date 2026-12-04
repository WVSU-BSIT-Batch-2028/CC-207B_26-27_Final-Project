import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wvsu_wayfinder/core/mode.dart';
import 'package:wvsu_wayfinder/core/time.dart';
import 'package:wvsu_wayfinder/data/schedule.dart';
import 'package:wvsu_wayfinder/wf/app.dart';
import 'package:wvsu_wayfinder/wf/core.dart';
import 'package:wvsu_wayfinder/wf/live/student_timetable.dart';
import 'package:wvsu_wayfinder/wf/ui.dart' show Seg;
import 'wf_smoke_test.dart' show loadFonts;

ClassSession meeting(String id, String code, {int day = 1}) => ClassSession(
  id: id, subject: '$code Description', weekday: day, start: '09:00', end: '10:00', roomCodeRaw: 'ICT 306');

class _FakeTimetable extends Fake implements StudentTimetable {
  @override
  String? get userId => 'owner-1';
  @override
  String? get email => 'student@wvsu.edu.ph';
  @override
  Map<String, dynamic> get profileDetails => const {};
  @override
  Stream<String?> get accountChanges => const Stream.empty();

  String subject = 'Capstone Project';
  String room = 'ICT 301';
  String start = '08:00';
  String end = '09:00';
  int weekday = 1;
  String? professor;
  bool deleted = false;
  List<String>? lastDeletedIds;
  String? lastEditedSubject;
  String? lastEditedRoom;
  String? lastEditedStart;
  String? lastEditedEnd;

  @override
  Future<List<ClassSession>> load(String owner) async => deleted
      ? []
      : [
          ClassSession(
            id: 'meeting-1',
            subject: subject,
            weekday: weekday,
            start: start,
            end: end,
            roomCodeRaw: room,
            professor: professor,
          ),
        ];

  @override
  Future<void> editClass(
    String owner,
    List<String> meetingIds,
    String roomMeeting,
    String nextSubject,
    String classroom, {
    int? weekday,
    String? startTime,
    String? endTime,
  }) async {
    lastEditedSubject = nextSubject;
    lastEditedRoom = classroom;
    lastEditedStart = startTime;
    lastEditedEnd = endTime;
    subject = nextSubject;
    room = classroom;
    if (weekday != null) this.weekday = weekday;
    if (startTime != null) start = startTime;
    if (endTime != null) end = endTime;
  }

  @override
  Future<void> deleteMeetings(String owner, List<String> meetingIds) async {
    lastDeletedIds = meetingIds;
    deleted = true;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadFonts);
  test('uploaded class edits persist with the room changed only for the selected meeting', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final data = await WFData.load();
    final state = WFState(data, mode: AppMode.live, prefs: prefs);
    await state.importScheduleClasses([meeting('one', 'CIT 213'), meeting('two', 'CIT 213', day: 3)]);
    await state.editClassDetails(state.saved!.single, 1, 'New description', 'QH 1', newCode: 'CIT 214');
    final restored = WFState(data, mode: AppMode.live, prefs: prefs);
    final course = restored.saved!.single;
    expect(course.code, 'CIT 214');
    expect(course.title, 'New description');
    expect(course.m.map((m) => m.room), ['ICT 306', 'QH 1']);
  });

  test('subjects without a numeric course code allow editing description and room locally', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final data = await WFData.load();
    final state = WFState(data, mode: AppMode.live, prefs: prefs);
    await state.importScheduleClasses([
      const ClassSession(
        id: 'thesis-1',
        subject: 'Capstone Project',
        weekday: 2,
        start: '10:00',
        end: '12:00',
        roomCodeRaw: 'ICT 301',
        roomPlaceId: 'room-cict-ict301',
      ),
    ]);
    await state.editClassDetails(
      state.saved!.single,
      0,
      'Applied Capstone',
      'QH 1',
      newCode: 'Capstone Project',
    );
    expect(state.saved!.single.code, 'Capstone Project');
    expect(state.saved!.single.title, 'Applied Capstone');
    expect(state.saved!.single.m.single.room, 'QH 1');
    expect(state.saved!.single.m.single.roomPlaceId, isNull);

    await state.importScheduleClasses([
      const ClassSession(
        id: 'code-only-1',
        subject: 'CIT 213',
        weekday: 4,
        start: '13:00',
        end: '14:00',
        roomCodeRaw: 'ICT 302',
        roomPlaceId: 'room-cict-ict302',
      ),
    ]);
    final second = state.saved![1];
    await state.editClassDetails(second, 0, 'CIT 213', 'ICT 302', newCode: 'CIT 213');
    expect(state.saved![1].m.single.roomPlaceId, 'room-cict-ict302');
  });

  testWidgets('Live dialog edits room and description on a subject without a numeric course code', (t) async {
    SharedPreferences.setMockInitialValues({});
    final data = await t.runAsync(WFData.load);
    final account = _FakeTimetable();
    final state = WFState(data!, mode: AppMode.live, timetable: account);
    await t.pumpWidget(WFApp(state: state, initial: '/schedule?view=week&day=1'));
    await t.pumpAndSettle();

    await t.tap(find.text('Capstone Project').first);
    await t.pumpAndSettle();
    await t.tap(find.text('Edit class details'));
    await t.pumpAndSettle();

    await t.enterText(find.widgetWithText(TextFormField, 'Class description'), 'Thesis Seminar');
    await t.enterText(find.widgetWithText(TextFormField, 'Classroom code'), 'QH 1');
    await t.tap(find.text('Save changes'));
    await t.pumpAndSettle();

    expect(account.lastEditedSubject, 'Thesis Seminar');
    expect(account.lastEditedRoom, 'QH 1');
    expect(state.saved!.single.title, 'Thesis Seminar');
    expect(state.saved!.single.m.single.room, 'QH 1');
    await t.pumpWidget(const SizedBox());
  });

  test('additional uploads append; replacement replaces; invalid replacement preserves the timetable', () async {
    final data = await WFData.load();
    final state = WFState(data, mode: AppMode.live);
    await state.importScheduleClasses([meeting('one', 'CIT 213')]);
    await state.importScheduleClasses([meeting('two', 'CIT 214')]);
    expect(state.saved, hasLength(2));
    await expectLater(state.importScheduleClasses([], replace: true), throwsStateError);
    expect(state.saved, hasLength(2));
    await state.importScheduleClasses([meeting('three', 'CIT 215')], replace: true);
    expect(state.saved!.single.code, 'CIT 215');
  });

  testWidgets('ManualScreen saves optional professor and orders TTh/MW meetings Monday-before-Wednesday and Tuesday-before-Thursday', (t) async {
    SharedPreferences.setMockInitialValues({});
    final data = await t.runAsync(WFData.load);
    final state = WFState(data!, mode: AppMode.live);
    // Seed Thursday (4) before Tuesday (2) and Wednesday (3) before Monday (1).
    await state.importScheduleClasses([
      const ClassSession(id: 'thu', subject: 'CIT 213 HCI', weekday: 4, start: '09:00', end: '10:30', roomCodeRaw: 'ICT 301'),
      const ClassSession(id: 'tue', subject: 'CIT 213 HCI', weekday: 2, start: '09:00', end: '10:30', roomCodeRaw: 'ICT 301'),
      const ClassSession(id: 'wed', subject: 'CIT 214 Net', weekday: 3, start: '13:00', end: '14:30', roomCodeRaw: 'ICT 302'),
      const ClassSession(id: 'mon', subject: 'CIT 214 Net', weekday: 1, start: '13:00', end: '14:30', roomCodeRaw: 'ICT 302'),
    ]);

    expect(state.saved![0].m.map((m) => m.day), [2, 4]);
    expect(state.saved![1].m.map((m) => m.day), [1, 3]);

    await t.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(WFApp(state: state, initial: '/class/CIT%20213/0'));
    await t.pumpAndSettle();
    expect(t.widget<Seg>(find.byType(Seg)).options, ['Tuesday', 'Thursday']);

    await t.pumpWidget(WFApp(key: UniqueKey(), state: state, initial: '/class/CIT%20214/0'));
    await t.pumpAndSettle();
    expect(t.widget<Seg>(find.byType(Seg)).options, ['Monday', 'Wednesday']);

    await t.pumpWidget(WFApp(key: UniqueKey(), state: state, initial: '/manual'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).at(0), 'CIT 215 Security');
    await t.enterText(find.byType(TextField).at(1), '7:00 AM');
    await t.enterText(find.byType(TextField).at(2), '8:30 AM');
    await t.enterText(find.byType(TextField).at(3), 'ICT 306');
    await t.enterText(find.byType(TextField).at(4), 'Prof. Ana Reyes');
    await t.ensureVisible(find.text('Save class'));
    await t.pumpAndSettle();
    await t.tap(find.text('Save class'));
    await t.pumpAndSettle();

    final savedCourse = state.saved!.where((c) => c.code == 'CIT 215').single;
    expect(savedCourse.m.single.professor, 'Prof. Ana Reyes');
    await t.pump(const Duration(seconds: 3));
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('Schedule and Notifications show professor; every class time can be edited and deleted', (t) async {
    SharedPreferences.setMockInitialValues({});
    final prevClock = appClock;
    addTearDown(() => appClock = prevClock);
    // Monday 2026-11-23 07:50 Manila (10 min before 08:00 class)
    appClock = () => DateTime.utc(2026, 11, 22, 23, 50);

    final data = await t.runAsync(WFData.load);
    final account = _FakeTimetable()..professor = 'Prof. Ana Reyes';
    final state = WFState(data!, mode: AppMode.live, timetable: account);
    await t.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => t.binding.setSurfaceSize(null));

    // 1. My Schedule timeline shows professor on the class card.
    await t.pumpWidget(WFApp(state: state, initial: '/schedule?view=week&day=1'));
    await t.pumpAndSettle();
    expect(find.textContaining('Your professor: Prof. Ana Reyes'), findsOneWidget);

    // 2. Open ClassScreen by tapping the class card and edit start/end time.
    await t.tap(find.text('Capstone Project').first);
    await t.pumpAndSettle();
    expect(find.text('Prof. Ana Reyes'), findsOneWidget);
    expect(find.text('Your professor for this class'), findsOneWidget);

    await t.tap(find.text('Edit class details'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextFormField, 'Start time'), '9:30 AM');
    await t.enterText(find.widgetWithText(TextFormField, 'End time'), '11:00 AM');
    await t.tap(find.text('Save changes'));
    await t.pumpAndSettle();

    expect(account.lastEditedStart, '09:30');
    expect(account.lastEditedEnd, '11:00');
    expect(state.saved!.single.m.single.start, '9:30 AM');
    expect(state.saved!.single.m.single.end, '11 AM');

    // 3. Notifications screen shows "Your professor: Prof. Ana Reyes" in Live alerts.
    appClock = () => DateTime.utc(2026, 11, 23, 1, 20); // 09:20 Manila (10 min before 09:30 AM)
    GoRouter.of(t.element(find.text('My schedule'))).go('/notifications');
    await t.pumpAndSettle();
    expect(find.text('Your professor: Prof. Ana Reyes'), findsOneWidget);

    // 4. Navigate back to ClassScreen and delete the class.
    await t.tap(find.text('View class'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Delete class'));
    await t.tap(find.text('Delete class'));
    await t.pumpAndSettle();
    await t.tap(find.text('Confirm delete'));
    await t.pumpAndSettle();

    expect(account.lastDeletedIds, ['meeting-1']);
    expect(state.saved, isEmpty);
    await t.pump(const Duration(seconds: 3));
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('Demo mode supports editing class time and deleting one meeting vs all meetings', (t) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final data = await t.runAsync(WFData.load);
    final state = WFState(data!, mode: AppMode.demo, prefs: prefs);
    state.saved = [
      Subject('CIT 213', 'Algorithms', null, [
        Meeting(1, '7:00 AM', '8:00 AM', 'ICT 306', professor: 'Prof. Santos'),
        Meeting(3, '7:00 AM', '8:00 AM', 'ICT 306', professor: 'Prof. Santos'),
      ]),
    ];
    await t.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => t.binding.setSurfaceSize(null));

    await t.pumpWidget(WFApp(state: state, initial: '/class/CIT%20213/0'));
    await t.pumpAndSettle();
    await t.tap(find.text('Edit class details'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextFormField, 'Start time'), '8:30 AM');
    await t.enterText(find.widgetWithText(TextFormField, 'End time'), '10:00 AM');
    await t.tap(find.text('Save changes'));
    await t.pumpAndSettle();

    expect(state.saved!.single.m[0].start, '8:30 AM');
    expect(state.saved!.single.m[0].end, '10 AM');
    expect(state.saved!.single.m[1].start, '7:00 AM');

    await t.pumpWidget(WFApp(key: UniqueKey(), state: state, initial: '/class/CIT%20213/0'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Delete class'));
    await t.tap(find.text('Delete class'));
    await t.pumpAndSettle();
    await t.tap(find.text('Delete this meeting'));
    await t.pumpAndSettle();

    expect(state.saved!.single.m, hasLength(1));
    expect(state.saved!.single.m.single.day, 3);
    await t.pump(const Duration(seconds: 3));
    await t.pumpWidget(const SizedBox());
  });
}
