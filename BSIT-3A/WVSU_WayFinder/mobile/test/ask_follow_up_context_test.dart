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

class _Timetable extends Account {
  final changes = StreamController<String?>.broadcast();

  @override
  Stream<String?> get accountChanges => changes.stream;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late WFData data;
  setUpAll(() async {
    data = await WFData.load();
  });

  test('an answer without a single meeting leaves no follow-up context', () {
    expect(personalContextAfter(const PersonalAnswer('Sign in.')), isNull);
    expect(
      personalContextAfter(const PersonalAnswer('Two classes.', meetingId: 'm1')),
      (meetingId: 'm1'),
    );
    expect(personalIntent('Where is that?'), isNull);
    expect(personalIntent('from Main Gate'), isNull);
  });

  testWidgets('a follow-up after a guest answer goes to the AI Guide', (tester) async {
    final account = _Timetable()..owner = null;
    final state = WFState(data, mode: AppMode.live, timetable: account);
    addTearDown(state.dispose);
    addTearDown(account.changes.close);
    state.startScheduleSync();
    final conversation = LiveGuideConversation(timetable: state);
    final questions = <String>[];
    final guideRead = Completer<GuideAnswer>();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LiveAskSheet(
            data: data,
            conversation: conversation,
            openPage: (_) {},
            useLocation: (_) {},
            askGuide: (question, language, {context}) {
              questions.add(question);
              return guideRead.future;
            },
          ),
        ),
      ),
    );

    Future<void> ask(String question) async {
      await tester.enterText(find.byType(TextField), question);
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pump();
      await tester.pump();
    }

    await ask('What is my next class?');
    expect(find.textContaining('Sign in with a student account'), findsOneWidget);
    await ask('Where is that?');
    expect(questions, ['Where is that?']);
    expect(find.textContaining('couldn’t identify that meeting'), findsNothing);
  });
}
