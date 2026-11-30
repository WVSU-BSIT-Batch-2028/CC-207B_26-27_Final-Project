import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:wvsu_wayfinder/core/config.dart';
import 'package:wvsu_wayfinder/core/mode.dart';
import 'package:wvsu_wayfinder/data/campus.dart' as campus;
import 'package:wvsu_wayfinder/data/guide_client.dart';
import 'package:wvsu_wayfinder/wf/app.dart';
import 'package:wvsu_wayfinder/wf/core.dart';
import 'package:wvsu_wayfinder/wf/live/ask_sheet.dart';
import 'package:wvsu_wayfinder/wf/services.dart';

const _config = AppConfig(supabaseUrl: 'https://wayfinder.example.test', supabasePublishableKey: 'public-test-key');
const _room = Citation('place', 'room-quezon-hall-f1-qh1', 'QH 1', location: 'Quezon Hall', floor: 1);
const _navigation = {
  'version': 1, 'destination': {'kind': 'place', 'id': 'room-quezon-hall-f1-qh1'},
  'destinationLabel': 'QH 1', 'buildingId': 'bldg-quezon-hall', 'buildingLabel': 'Quezon Hall',
  'indoorKind': 'room', 'roomCode': 'QH1', 'floor': 1,
  'origin': {'kind': 'map', 'id': 'main-gate'}, 'originLabel': 'Main Gate',
  'actions': ['details', 'directions', 'current_location', 'floor_plan', 'change_start'],
};

void main() {
  late WFData data;
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async { data = await WFData.load(); });

  test('decodes navigation actions and rejects arbitrary URLs and map IDs', () {
    expect(GuideNavigation.read(_navigation)?.actions, contains(NavigationAction.directions));
    expect(GuideNavigation.read({..._navigation, 'url': 'https://example.test/'}), isNull);
    expect(GuideNavigation.read({..._navigation, 'origin': {'kind': 'map', 'id': 'invented'}}), isNull);
    expect(GuideNavigation.read({..._navigation, 'origin': {'kind': 'current', 'lat': 10.713}}), isNull);
  });

  testWidgets('tapping a Hometel choice sends scoped context and opens compact room directions', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 740));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const ref = {'kind': 'place', 'id': 'bldg-hometel'};
    const office = {'kind': 'place', 'id': 'hometel-office'};
    const context = {'intent': 'location', 'choices': false, 'refs': [{'type': 'place', 'id': 'room-quezon-hall-f1-qh1'}]};
    const citation = {'type': 'place', 'id': 'room-quezon-hall-f1-qh1', 'label': 'QH 1'};
    const headers = {'content-type': 'application/json; charset=utf-8'};
    var calls = 0;
    String? destination;
    final client = GuideClient(_config, requireEvidence: true, client: MockClient((request) async {
      final body = jsonDecode(request.body) as Map;
      final base = {'evidenceVersion': 1, 'lang': 'en', 'grounded': true, 'context': context, 'citations': [citation]};
      if (++calls == 1) return http.Response(jsonEncode({
        ...base, 'answer': 'Which starting location did you mean?\nHometel (Student Center) · Hometel Office',
        'clarification': {'version': 1, 'target': 'origin', 'destination': _navigation['destination'], 'options': [
          {'ref': ref, 'label': 'Hometel (Student Center)'}, {'ref': office, 'label': 'Hometel Office'},
        ]},
      }), 200, headers: headers);
      expect(body['q'], '1');
      expect(body['context']['clarification'], {'target': 'origin', 'destination': _navigation['destination'], 'candidates': [ref, office]});
      return http.Response(jsonEncode({
        ...base, 'answer': 'You can check the walk on the map.',
        'navigation': {..._navigation, 'origin': ref, 'originLabel': 'Hometel (Student Center)'},
      }), 200, headers: headers);
    }));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: LiveAskSheet(
      data: data, askGuide: client.ask, openPage: (page) => destination = page,
    ))));
    await tester.tap(find.text('Where is QH 1?'));
    await tester.pumpAndSettle();
    final choice = find.text('Hometel (Student Center)');
    await tester.ensureVisible(choice);
    await tester.tap(choice);
    await tester.pumpAndSettle();
    expect(find.text('Verified campus record'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'View Floor Plan'), findsOneWidget);
    expect(find.byType(TextField).hitTestable(), findsOneWidget);
    final open = find.text('Open Navigation');
    await tester.ensureVisible(open);
    await tester.tap(open);
    expect(destination, '/map/route?from=hometel&to=quezon-hall&room=room-quezon-hall-f1-qh1');
  });

  for (final (action, result) in [
    ('Open Navigation', 'Follows the red-line map'),
    ('Change Starting Location', 'Choose a starting point'),
    ('View Floor Plan', 'is outlined in gold'),
    ('Use My Location', 'permission'),
  ]) {
    testWidgets('the Live Guide opens $action in the existing map flow and retains chat history', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      const geo = MethodChannel('flutter.baseflow.com/geolocator');
      final locationCalls = <String>[];
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(geo, (call) async {
        locationCalls.add(call.method);
        return call.method == 'isLocationServiceEnabled' ? true : 0;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(geo, null));
      final state = WFState(data, mode: AppMode.live, liveServices: WayFinderServices(
        walkingGraph: () async => const campus.CampusPaths([], [], [], []),
        askGuide: (q, lang, {context}) async => GuideAnswer(
          'Check the route on the map.', [_room], true, navigation: GuideNavigation.read(_navigation)),
      ));
      await tester.pumpWidget(WFApp(state: state, initial: '/directory?q=missing-office'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ask WayFinder').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Where is QH 1?'));
      await tester.pumpAndSettle();
      expect(find.text('From Main Gate'), findsOneWidget);
      expect(locationCalls, isEmpty);
      await tester.ensureVisible(find.text(action));
      await tester.tap(find.text(action));
      await tester.pumpAndSettle();
      expect(find.textContaining(result, findRichText: true), findsWidgets);
      expect(find.textContaining('QH 1', findRichText: true), findsWidgets);
      if (action == 'Use My Location') expect(locationCalls, contains('requestPermission'));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ask WayFinder').first);
      await tester.pumpAndSettle();
      expect(find.text('Check the route on the map.'), findsOneWidget);
    });
  }

  for (final (access, expected) in [
    ('blocked', 'known walkway restrictions'),
    ('reverse', 'known walkway restrictions'),
    ('disconnected', 'verified walkways are disconnected'),
    ('forward', 'Walking route along verified walkways'),
    ('empty', 'Follows the red-line map'),
  ]) {
    testWidgets('Live route honors $access evidence at an explicit preview URL', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final paths = access == 'empty' ? const campus.CampusPaths([], [], [], []) : campus.CampusPaths(
        const [
          campus.Entrance('cict', 'bldg-cict-building', 'Surveyed CICT door', 122.561, 10.713, 'a'),
          campus.Entrance('qh', 'bldg-quezon-hall', 'Surveyed Quezon Hall door', 122.562, 10.713, 'b'),
        ],
        const [campus.WalkNode('a', 122.561, 10.713), campus.WalkNode('b', 122.562, 10.713), campus.WalkNode('other', 122.562, 10.714)],
        [campus.WalkEdge('edge', 'a', access == 'disconnected' ? 'other' : 'b', 70, access == 'disconnected' ? 'both' : access)],
        const [],
      );
      final state = WFState(data, mode: AppMode.live, liveServices: WayFinderServices(walkingGraph: () async => paths));
      await tester.pumpWidget(WFApp(state: state, initial: '/map/route?from=cict-building&to=quezon-hall&preview=1'));
      await tester.pumpAndSettle();
      expect(find.textContaining(expected), findsOneWidget);
      if (access == 'forward') expect(find.textContaining('Walkway distance · 70 m'), findsOneWidget);
      if (access == 'blocked' || access == 'reverse' || access == 'disconnected') {
        expect(find.text('Preview walk'), findsNothing);
        expect(find.text('Open route preview'), findsNothing);
      }
    });
  }

  test('the Live transport calls the Edge Function using the public key and validates the response', () async {
    final client = GuideClient(_config, requireEvidence: true, client: MockClient((req) async {
      expect(req.url.toString(), 'https://wayfinder.example.test/functions/v1/ai-guide');
      expect(req.headers['apikey'], 'public-test-key');
      expect(req.headers.containsKey('authorization'), isFalse);
      expect(jsonDecode(req.body), {'q': 'Diin ang QH 1?', 'lang': 'hil'});
      return http.Response(jsonEncode({
        'answer': 'Andana: 1', 'lang': 'hil', 'grounded': true, 'evidenceVersion': 1,
        'citations': [{'type': _room.type, 'id': _room.id, 'label': _room.label, 'location': _room.location, 'floor': _room.floor}],
        'navigation': _navigation,
        'context': {'intent': 'location', 'choices': false, 'refs': [{'type': _room.type, 'id': _room.id}]},
      }), 200);
    }));
    final result = await client.ask('Diin ang QH 1?', Lang.hil);
    expect(result.answer, 'Andana: 1');
    expect(result.grounded, isTrue);
    expect(result.citations.single.location, 'Quezon Hall');
    expect(result.citations.single.floor, 1);
    expect(result.context?['lang'], 'hil');
    expect(result.navigation?.origin?.id, 'main-gate');
    expect(result.context?['navigation']['destination']['id'], _room.id);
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
