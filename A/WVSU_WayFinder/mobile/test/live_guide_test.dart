import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:wvsu_wayfinder/core/config.dart';
import 'package:wvsu_wayfinder/core/mode.dart';
import 'package:wvsu_wayfinder/data/guide_client.dart';
import 'package:wvsu_wayfinder/wf/app.dart';
import 'package:wvsu_wayfinder/wf/core.dart';
import 'package:wvsu_wayfinder/wf/live/ask_sheet.dart';

const _config = AppConfig(supabaseUrl: 'https://wayfinder.example.test', supabasePublishableKey: 'public-test-key');
const _room = Citation('place', 'room-quezon-hall-f1-qh1', 'QH 1', location: 'Quezon Hall', floor: 1);

void main() {
  late WFData data;
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async { data = await WFData.load(); });

  test('the Live transport calls the Edge Function using the public key and validates the response', () async {
    final client = GuideClient(_config, requireEvidence: true, client: MockClient((req) async {
      expect(req.url.toString(), 'https://wayfinder.example.test/functions/v1/ai-guide');
      expect(req.headers['apikey'], 'public-test-key');
      expect(req.headers.containsKey('authorization'), isFalse);
      expect(jsonDecode(req.body), {'q': 'Diin ang QH 1?', 'lang': 'hil'});
      return http.Response(jsonEncode({
        'answer': 'Andana: 1', 'lang': 'hil', 'grounded': true, 'evidenceVersion': 1,
        'citations': [{'type': _room.type, 'id': _room.id, 'label': _room.label, 'location': _room.location, 'floor': _room.floor}],
        'context': {'intent': 'location', 'choices': false, 'refs': [{'type': _room.type, 'id': _room.id}]},
      }), 200);
    }));
    final result = await client.ask('Diin ang QH 1?', Lang.hil);
    expect(result.answer, 'Andana: 1');
    expect(result.grounded, isTrue);
    expect(result.citations.single.location, 'Quezon Hall');
    expect(result.citations.single.floor, 1);
    expect(result.context?['lang'], 'hil');
    expect(guideDestination(result.citations.single, data), '/map/place/quezon-hall?room=room-quezon-hall-f1-qh1');
  });

  test('the Live transport rejects old responses and honors Retry-After', () async {
    final bad = GuideClient(_config, requireEvidence: true, client: MockClient((_) async =>
      http.Response('{"answer":"Old text","grounded":false,"citations":[]}', 200)));
    await expectLater(bad.ask('Where is the Registrar?', Lang.en), throwsA(
      isA<GuideUnavailable>().having((error) => error.reason, 'reason', 'bad-response')));
    final busy = GuideClient(_config, requireEvidence: true, client: MockClient((_) async =>
      http.Response('{}', 429, headers: {'retry-after': '15'})));
    await expectLater(busy.ask('Where is the Registrar?', Lang.en), throwsA(
      isA<GuideUnavailable>().having((error) => error.retryAfter, 'retryAfter', 15)));
  });

  test('automatic language returns a localized quota fallback and preserves Retry-After', () async {
    final client = GuideClient(_config, requireEvidence: true, client: MockClient((req) async {
      expect(jsonDecode(req.body), {'q': 'Diin ang QH 1?'});
      return http.Response(jsonEncode({
        'answer': 'Ara ang QH 1 sa andana nga 1.',
        'lang': 'hil', 'grounded': true, 'evidenceVersion': 1,
        'answerMode': 'records', 'fallbackReason': 'rate_limited',
        'citations': [{'type': _room.type, 'id': _room.id, 'label': _room.label}],
      }), 200, headers: {'retry-after': '15'});
    }));
    final result = await client.ask('Diin ang QH 1?', Lang.auto);
    expect(result.language, Lang.hil);
    expect(result.answerMode, 'records');
    expect(result.fallbackReason, 'rate_limited');
    expect(result.retryAfter, 15);
    expect(result.citations.single.id, _room.id);
  });

  testWidgets('the Live client accepts a response after 20 seconds and times out at 45', (tester) async {
    final response = Completer<http.Response>();
    final slow = GuideClient(_config, requireEvidence: true, client: MockClient((_) => response.future));
    final answer = slow.ask('Where is the Registrar?', Lang.en);
    final completed = expectLater(answer, completion(isA<GuideAnswer>().having(
      (value) => value.grounded, 'grounded', true,
    )));
    await tester.pump(const Duration(seconds: 44));
    response.complete(http.Response(
      '{"answer":"Floor: 1","lang":"en","evidenceVersion":1,"grounded":true,'
      '"citations":[{"type":"place","id":"registrar","label":"Registrar"}]}',
      200,
    ));
    await tester.pump();
    await completed;

    final stalled = GuideClient(_config, requireEvidence: true, client: MockClient((_) => Completer<http.Response>().future));
    final timeout = expectLater(stalled.ask('Where is the Registrar?', Lang.en), throwsA(
      isA<GuideUnavailable>().having((error) => error.reason, 'reason', 'timeout'),
    ));
    await tester.pump(const Duration(seconds: 45));
    await timeout;
  });

  testWidgets('the Live sheet shows an error, retries, and opens a verified room citation', (tester) async {
    final request = Completer<GuideAnswer>();
    int calls = 0;
    String? destination;
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: LiveAskSheet(
      data: data,
      askGuide: (q, lang, {context}) async {
        expect(q, 'Where is QH 1?');
        expect(lang, Lang.auto);
        if (++calls == 1) return request.future;
        return const GuideAnswer('Floor: 1', [_room], true,
          answerMode: 'records', fallbackReason: 'provider_timeout');
      },
      openPage: (page) => destination = page,
    ))));
    await tester.tap(find.text('Where is QH 1?'));
    await tester.pump();
    expect(find.text('Checking verified campus records…'), findsOneWidget);
    request.completeError(GuideUnavailable('timeout'));
    await tester.pumpAndSettle();
    expect(find.text('The AI Guide took too long to respond.'), findsOneWidget);
    expect(find.textContaining('CIT 213'), findsNothing);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Floor: 1'), findsOneWidget);
    expect(find.text('AI unavailable · Verified records only'), findsOneWidget);
    expect(find.text('Retry AI answer'), findsOneWidget);
    expect(find.text('Quezon Hall · Floor 1'), findsOneWidget);
    await tester.tap(find.text('QH 1'));
    expect(destination, '/map/place/quezon-hall?room=room-quezon-hall-f1-qh1');
    expect(calls, 2);
  });

  testWidgets('Demo opens the original scripted sheet and has no Edge service', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final state = WFState(data, mode: AppMode.demo);
    expect(state.services.askGuide, isNull);
    await tester.pumpWidget(WFApp(state: state, initial: '/directory?q=missing-office'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ask WayFinder').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Where is my Wednesday CIT 213 class?'));
    await tester.pumpAndSettle();
    expect(find.text('I can answer that once your timetable is saved.'), findsOneWidget);
  });

  testWidgets('Live conversation carries context, retries without duplication and resets', (tester) async {
    const previous = {'intent': 'location', 'choices': false, 'refs': [{'type': 'place', 'id': 'room-quezon-hall-f1-qh1'}]};
    final contexts = <Map<String, dynamic>?>[];
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: LiveAskSheet(
      data: data, openPage: (_) {},
      askGuide: (q, lang, {context}) async {
        contexts.add(context);
        if (contexts.length == 2) throw GuideUnavailable('timeout');
        return GuideAnswer(q == 'What floor?' ? 'Floor answer' : 'Room answer', [_room], true, context: previous);
      },
    ))));
    await tester.tap(find.text('Where is QH 1?'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'What floor?');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
    await tester.ensureVisible(find.text('Retry'));
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Floor answer'), findsOneWidget);
    expect(find.text('Room answer'), findsOneWidget);
    expect(find.text('What floor?'), findsOneWidget);
    expect(contexts, [null, previous, previous]);
    await tester.tap(find.byTooltip('New conversation'));
    await tester.pumpAndSettle();
    expect(find.text('Room answer'), findsNothing);
    await tester.tap(find.text('Where is QH 1?'));
    await tester.pumpAndSettle();
    expect(contexts.last, isNull);
  });

  testWidgets('keeps the composer above the keyboard while long history scrolls on a small screen', (tester) async {
    final longAnswer = List.filled(22, 'This is a long answer from verified campus records.').join('\n\n');
    await tester.binding.setSurfaceSize(const Size(320, 620));
    tester.view.viewInsets = FakeViewPadding(bottom: 240 * tester.view.devicePixelRatio);
    addTearDown(() {
      tester.view.resetViewInsets();
      tester.binding.setSurfaceSize(null);
    });
    await tester.pumpWidget(MaterialApp(home: Scaffold(resizeToAvoidBottomInset: false, body: Align(
      alignment: Alignment.bottomCenter, child: LiveAskSheet(
        data: data, openPage: (_) {},
        askGuide: (q, lang, {context}) async => GuideAnswer(longAnswer, const [], false),
      ),
    ))));
    final field = find.byType(TextField);
    await tester.enterText(field, 'Where is QH 1?');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();
    expect(find.text('Insufficient evidence'), findsOneWidget);
    final composerBottom = tester.getBottomLeft(field).dy;
    expect(composerBottom, lessThanOrEqualTo(620 - 240));
    await tester.drag(find.byKey(const ValueKey('live-chat-history')), const Offset(0, 150));
    await tester.pumpAndSettle();
    expect(tester.getBottomLeft(field).dy, composerBottom);
    expect(tester.takeException(), isNull);
  });
}
