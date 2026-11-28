import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wvsu_wayfinder/wf/app.dart';
import 'package:wvsu_wayfinder/wf/core.dart';
import 'package:wvsu_wayfinder/wf/map_catalog.dart';
import 'package:wvsu_wayfinder/wf/ui.dart';

Future<WFData> open(WidgetTester t, String route, {Map? paths}) async {
  final data = await t.runAsync(() => WFData.load());
  if (paths != null) data!.catalog.data['paths'] = paths;
  await t.binding.setSurfaceSize(const Size(390, 844));
  await t.pumpWidget(WFApp(state: WFState(data!), initial: route));
  await t.pump(const Duration(milliseconds: 600));
  return data;
}

Future<void> loadFonts() async {
  final fira = FontLoader('Fira Sans')..addFont(rootBundle.load('assets/wf/fonts/FiraSans-Regular.ttf'))..addFont(rootBundle.load('assets/wf/fonts/FiraSans-SemiBold.ttf'))..addFont(rootBundle.load('assets/wf/fonts/FiraSans-Bold.ttf'));
  final sig = FontLoader('Signika')..addFont(rootBundle.load('assets/wf/fonts/Signika.ttf'));
  await Future.wait([fira.load(), sig.load()]);
}

void main() {
  setUpAll(loadFonts);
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
    expect(buildings.length, 20);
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
    await open(t, '/map/start?for=quezon-hall&room=QH%201&places=1');
    await t.tap(find.text('CICT Building'));
    await t.pumpAndSettle();
    expect(find.textContaining('Walking route unavailable'), findsOneWidget);
    expect(find.text('Preview walk'), findsNothing);
    await t.tap(find.text('View destination details'));
    await t.pumpAndSettle();
    expect(t.widget<FloorPlan>(find.byType(FloorPlan)).hlLabel, 'QH 1');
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
}

