import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wvsu_wayfinder/core/mode.dart';
import 'package:wvsu_wayfinder/data/guide_client.dart';
import 'package:wvsu_wayfinder/data/schedule.dart';
import 'package:wvsu_wayfinder/wf/core.dart';
import 'package:wvsu_wayfinder/wf/live/ask_sheet.dart';
import 'package:wvsu_wayfinder/wf/live/personal_schedule.dart';

import 'account_profile_test.dart' show Account;

const _networks = ClassSession(
  id: 'networks',
  subject: 'CIT 213 Private Networks',
  weekday: 1,
  start: '08:00',
  end: '09:00',
  roomCodeRaw: 'ICT 301',
  professor: 'Prof. Reyes',
);
const _design = ClassSession(
  id: 'design',
  subject: 'CIT 225 Design',
  weekday: 1,
  start: '08:15',
  end: '09:30',
  roomCodeRaw: '',
);
const _later = ClassSession(
  id: 'later',
  subject: 'CIT 225 Design',
  weekday: 1,
  start: '10:00',
  end: '11:00',
  roomCodeRaw: 'QH 1',
);
const _updated = ClassSession(
  id: 'networks',
  subject: 'CIT 213 Private Networks',
  weekday: 1,
  start: '08:00',
  end: '09:00',
  roomCodeRaw: 'Unknown 99',
);

class _Timetable extends Account {
  final changes = StreamController<String?>.broadcast();
  final reads = <Completer<List<ClassSession>>>[];

  @override
  Stream<String?> get accountChanges => changes.stream;

  @override
  Future<List<ClassSession>> load(String owner) {
    final read = Completer<List<ClassSession>>();
    reads.add(read);
    return read.future;
  }

  void switchTo(String? account) {
    owner = account;
    changes.add(owner);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late WFData data;
  setUpAll(() async {
    data = await WFData.load();
  });

  test(
    'recognizes English, Filipino and Hiligaynon personal timetable questions',
    () {
      for (final (question, period) in [
        ("What's my schedule today?", PersonalPeriod.today),
        ('May klase ba ako bukas?', PersonalPeriod.tomorrow),
        ('Ano klase ko subong?', PersonalPeriod.current),
        ('Diin ang next class ko?', PersonalPeriod.next),
        ('Who is my next professor?', PersonalPeriod.next),
        ('Take me to my next class', PersonalPeriod.next),
        ('Guide me to my classroom', PersonalPeriod.classroom),
      ]) {
        expect(personalIntent(question)?.period, period);
      }
      for (final question in [
        'Where is ICT301?',
        'Find Professor Reyes',
        'How do I apply for LOA?',
        'Permit B',
        'Do I have to attend class to get a permit?',
      ]) {
        expect(personalIntent(question), isNull);
      }
      expect(
        personalIntent('Who teaches it?', followsPersonal: true)?.detail,
        PersonalDetail.professor,
      );
    },
  );

  test(
    'uses Philippine time, retains overlaps, orders days, and rolls over the week',
    () async {
      final account = _Timetable();
      final state = WFState(data, mode: AppMode.live, timetable: account);
      addTearDown(state.dispose);
      addTearDown(account.changes.close);
      final reading = state.refreshSchedule();
      account.reads.last.complete([_design, _later, _networks]);
      await reading;
      final monday = DateTime.utc(2026, 12, 7, 0, 30);
      final sunday = DateTime.utc(2026, 12, 6, 15, 59);
      PersonalAnswer answer(String question, DateTime time) =>
          scheduleAnswer(personalIntent(question)!, state, instant: time);
      List<String?> ids(PersonalAnswer answer) =>
          answer.meetings.map((item) => item.m.id).toList();

      final current = answer('What class do I have right now?', monday);
      expect(current.message, contains('overlapping'));
      expect(ids(current), ['networks', 'design']);
      expect(
        answer(
          'What class do I have right now?',
          DateTime.utc(2026, 12, 7, 1),
        ).meetingId,
        'design',
      );
      expect(
        answer('How long until my next class?', monday).message,
        contains('1 hr 30 min'),
      );
      expect(ids(answer("What's my schedule today?", monday)), [
        'networks',
        'design',
        'later',
      ]);
      expect(ids(answer('Do I have classes tomorrow?', sunday)), [
        'networks',
        'design',
        'later',
      ]);
      expect(answer('What is my next class?', sunday).meetingId, 'networks');
      expect(
        answer('What is my next class?', DateTime.utc(2026, 12, 7, 15)).message,
        contains('next Monday'),
      );
      expect(classroomDestinations(data, 'CR').length, greaterThan(1));
      expect(classroomDestinations(data, 'ICT 999'), isEmpty);
      expect(
        classroomDestinations(
          data,
          'Unknown room',
          roomPlaceId: 'room-cict-building-f3-ict301',
        ).single.roomCode,
        'ICT301',
      );
      expect(
        classroomDestinations(data, 'ICT 301', roomPlaceId: 'unknown-id'),
        isEmpty,
      );
      expect(recordedValue('TBA'), isNull);
    },
  );

  testWidgets(
    'personal turns stay local through refresh, sign-out and stale responses',
    (tester) async {
      final account = _Timetable()..owner = null;
      final state = WFState(data, mode: AppMode.live, timetable: account);
      addTearDown(state.dispose);
      addTearDown(account.changes.close);
      state.startScheduleSync();
      final conversation = LiveGuideConversation(timetable: state);
      final payloads = <(String, Map<String, dynamic>?)>[];
      final publicRead = Completer<GuideAnswer>();
      final pages = <String>[];
      final locations = <String>[];
      final sheet = MaterialApp(
        home: Scaffold(
          body: LiveAskSheet(
            data: data,
            conversation: conversation,
            openPage: pages.add,
            useLocation: locations.add,
            askGuide: (question, language, {context}) {
              payloads.add((question, context));
              return publicRead.future;
            },
          ),
        ),
      );
      await tester.pumpWidget(sheet);

      Future<void> ask(String question) async {
        await tester.enterText(find.byType(TextField), question);
        await tester.testTextInput.receiveAction(TextInputAction.send);
        await tester.pump();
        await tester.pump();
      }

      Future<void> open(String label) async {
        final button = find.text(label).last;
        await tester.ensureVisible(button);
        await tester.tap(button);
        await tester.pump();
      }

      await ask('What is my next class?');
      expect(
        find.textContaining('Sign in with a student account'),
        findsOneWidget,
      );
      account.switchTo('first');
      await tester.pump();
      await ask('May klase ba ako bukas?');
      expect(find.textContaining('Your timetable is loading'), findsOneWidget);
      account.reads.last.completeError(StateError('offline'));
      await tester.pump();
      await ask('Take me to my next class');
      expect(
        find.textContaining('Your timetable is unavailable'),
        findsOneWidget,
      );
      await open('Refresh timetable');
      account.reads.last.complete([_networks]);
      await tester.pump();
      await ask('Diin ang next class ko?');
      expect(find.text('Professor: Prof. Reyes'), findsOneWidget);
      await open('Choose Starting Location');
      expect(
        pages.last,
        '/map/start?for=cict-building&room=room-cict-building-f3-ict301',
      );
      await open('Use My Location');
      expect(locations.single, pages.last);
      await open('View Floor Plan');
      expect(
        pages.last,
        '/map/floor/cict-building?floor=3&room=room-cict-building-f3-ict301',
      );
      await open('View class details');
      expect(pages.last, '/class/CIT%20213/0');

      await ask('What is my next class?');
      await ask('Take me there.');
      for (final (question, start) in [
        ('From the Main Gate.', 'outline-entrancemaingate'),
        ('How about from Hometel?', 'hometel'),
        ('What about from the Library?', 'library'),
        ('Take me there from Main Gate.', 'outline-entrancemaingate'),
      ]) {
        await ask(question);
        await open('Open Navigation');
        expect(
          pages.last,
          '/map/route?from=$start&to=cict-building&room=room-cict-building-f3-ict301',
        );
      }
      await ask('From my current location.');
      await open('Use My Location');
      expect(
        locations.last,
        '/map/start?for=cict-building&room=room-cict-building-f3-ict301',
      );
      final routeCount = find.text('Open Navigation').evaluate().length;
      await ask('From Gate.');
      expect(
        find.text('Which starting location did you mean?'),
        findsOneWidget,
      );
      final ambiguousCount = find.text('Open Navigation').evaluate().length;
      expect(ambiguousCount, greaterThan(routeCount + 1));
      await ask('From Imaginary Station.');
      expect(
        find.textContaining('couldn’t confirm that starting location'),
        findsOneWidget,
      );
      expect(find.text('Open Navigation'), findsNWidgets(ambiguousCount));

      unawaited(state.refreshSchedule());
      account.reads.last.complete([_updated]);
      await tester.pump();
      await ask('Who teaches it?');
      expect(find.text('Professor not assigned or recorded.'), findsOneWidget);
      expect(
        find.textContaining(
          'could not be resolved to a verified map destination',
        ),
        findsOneWidget,
      );
      await ask('From the Main Gate.');
      expect(find.text('Open Navigation'), findsNothing);
      expect(payloads, isEmpty);

      await ask('From Main Gate, how do I get to Hometel?');
      expect(payloads, [('From Main Gate, how do I get to Hometel?', null)]);
      unawaited(state.refreshSchedule());
      final stale = account.reads.last;
      account.switchTo('second');
      await tester.pump();
      account.reads.last.complete([]);
      stale.complete([_networks]);
      publicRead.complete(
        const GuideAnswer('Stale public answer.', [], false, language: Lang.en),
      );
      await tester.pump();
      expect(find.textContaining('Private Networks'), findsNothing);
      expect(find.text('Stale public answer.'), findsNothing);
      await ask('From the Main Gate.');
      expect(payloads.last, ('From the Main Gate.', null));
      await ask('What is my next class?');
      await open('Open My Schedule');
      expect(pages.last, '/schedule');

      account.switchTo(null);
      account.switchTo('second');
      await tester.pump();
      expect(find.text('Open My Schedule'), findsNothing);
      account.reads.last.complete([]);
      await tester.pump();
      await ask('What is my next class?');
      expect(find.text('Open My Schedule'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      account.switchTo(null);
      await tester.pump();
      await tester.pumpWidget(sheet);
      expect(find.text('Open My Schedule'), findsNothing);
      await ask('What is my next class?');
      expect(
        find.textContaining('Sign in with a student account'),
        findsOneWidget,
      );
      expect(payloads, hasLength(2));
      await tester.pumpWidget(const SizedBox());
    },
  );
}
