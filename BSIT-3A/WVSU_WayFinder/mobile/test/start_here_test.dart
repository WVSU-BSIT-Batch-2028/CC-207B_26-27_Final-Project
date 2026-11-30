// "Start here" on a tapped campus building, and choosing a start before any destination.
// LOCAL rehearsal records (fixtures/local-quezon-hall.json + the Wellness Park outline) behind a fake
// Supabase REST client; GPS is faked. Buildings are tapped through the map's own tap handler
// (MapOptions.onTap with the building's coordinate), the same path a finger tap takes.
// The surveyed gate → Quezon Hall route comes from arrival_and_survey_test.dart's surveyed(): SYNTHETIC.
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:wvsu_wayfinder/data/location_service.dart';

import 'arrival_and_survey_test.dart' show qh1, startLine, surveyed, withPark;
import 'helpers.dart';
import 'quezon_hall_trip_test.dart' show expectQh1Selected, pumpLocal;

const unsurveyed = 'No verified entrance is recorded for Quezon Hall yet, so walking directions are unavailable.';
Finder get card => find.byKey(const Key('building-card'));
String location(WidgetTester t) => GoRouter.of(t.element(find.byType(FlutterMap))).state.uri.toString();

/// Middle of a drawn outline (the fixture's plus Wellness Park).
LatLng centroid(String name) {
  final ring = withPark().firstWhere((b) => b.name == name).polygons.first;
  return LatLng(ring.map((p) => p.latitude).reduce((a, b) => a + b) / ring.length, ring.map((p) => p.longitude).reduce((a, b) => a + b) / ring.length);
}

Future<void> tapBuilding(WidgetTester t, String name) async {
  t.widget<FlutterMap>(find.byType(FlutterMap)).options.onTap!(const TapPosition(Offset(-1000, -1000), Offset(-1000, -1000)), centroid(name));
  await t.pumpAndSettle();
  expect(find.descendant(of: card, matching: find.text(name)), findsOneWidget);
}

Future<void> startHere(WidgetTester t, String name) async {
  await tapBuilding(t, name);
  final btn = find.byKey(const Key('start-here'));
  await t.ensureVisible(btn);
  await t.pumpAndSettle();
  await t.tap(btn);
  await t.pumpAndSettle();
  expect(card, findsNothing, reason: 'the card closes once the start is set');
}

void main() {
  group('Start here on a tapped campus building (QH 1 destination kept)', () {
    testWidgets('Main Gate, no survey: map-only start; route honestly unavailable; QH 1 stays', (t) async {
      await pumpLocal(t, qh1, shapes: withPark());
      expectQh1Selected(t);
      await startHere(t, 'Entrance (Main Gate)');
      expect(location(t), '$qh1&from=map%3A41');
      expect(startLine(t), 'Entrance (Main Gate) (map only)');
      expect(find.text(unsurveyed), findsOneWidget);
      expectQh1Selected(t);
    });

    testWidgets('Main Gate, synthetic survey: resolves to the landmark; route to the connected entrance', (t) async {
      await pumpLocal(t, qh1, data: surveyed(), shapes: withPark());
      await startHere(t, 'Entrance (Main Gate)');
      expect(location(t), '$qh1&from=landmark-entrance-main-gate');
      expect(startLine(t), 'Entrance (Main Gate)');
      expect(find.textContaining(' min'), findsWidgets);
      expect(find.text('Enter at: Quezon Hall main entrance'), findsOneWidget);
      expect(find.byType(PolylineLayer), findsOneWidget);
      expectQh1Selected(t);
    });

    testWidgets('changing the start twice by map tap (Hometel → Wellness Park), then by picker (Main Gate)', (t) async {
      await pumpLocal(t, qh1, shapes: withPark());
      await startHere(t, 'Hometel');
      expect(location(t), '$qh1&from=bldg-hometel');
      expect(startLine(t), 'Hometel');
      expectQh1Selected(t);

      await startHere(t, 'Wellness Park');
      expect(location(t), '$qh1&from=map%3A8');
      expect(startLine(t), 'Wellness Park (map only)');
      expectQh1Selected(t);

      await tapText(t, 'Choose starting point');
      await t.enterText(find.byKey(const Key('start-filter')), 'gate');
      await t.pumpAndSettle();
      await tapText(t, 'Entrance (Main Gate)', last: true);
      expect(location(t), '$qh1&from=map%3A41');
      expect(startLine(t), 'Entrance (Main Gate) (map only)');
      expectQh1Selected(t);
    });

    testWidgets('closing the card, and dismissing the picker, leave start and QH 1 as they were', (t) async {
      await pumpLocal(t, '$qh1&from=bldg-hometel', shapes: withPark());
      await tapBuilding(t, 'Wellness Park');
      await t.tap(find.descendant(of: card, matching: find.byTooltip('Close')));
      await t.pumpAndSettle();
      expect(card, findsNothing);
      await tapText(t, 'Choose starting point');
      await t.tap(find.byKey(const Key('start-picker-close')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('start-filter')), findsNothing);
      // The phone's Back button closes the picker too, without leaving the map or changing the start.
      await tapText(t, 'Choose starting point');
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.byKey(const Key('start-filter')), findsNothing);
      expect(find.byKey(const Key('route-card')), findsOneWidget); // still on the map screen
      expect(location(t), '$qh1&from=bldg-hometel');
      expect(startLine(t), 'Hometel');
      expectQh1Selected(t);
    });

    testWidgets('Start here on the destination building itself skips the walk', (t) async {
      await pumpLocal(t, qh1, shapes: withPark());
      await startHere(t, 'Quezon Hall');
      expect(location(t), '$qh1&from=bldg-quezon-hall');
      expect(find.text('You’re already in this building. Go straight to the floor plan.'), findsOneWidget);
      expectQh1Selected(t);
    });

    testWidgets('a room-code search keeps its code when the start changes', (t) async {
      await pumpLocal(t, '/map?to=map%3A41&code=QH99', shapes: withPark());
      await startHere(t, 'Hometel');
      expect(location(t), '/map?to=map%3A41&from=bldg-hometel&code=QH99');
    });
  });

  group('choosing a start before any destination (no GPS)', () {
    Finder inMyLoc(Finder f) => find.descendant(of: find.byKey(const Key('my-location-card')), matching: f);

    testWidgets('picker offered before GPS; the start carries into Directions from a tapped building', (t) async {
      await pumpLocal(t, '/map', shapes: withPark());
      expect(inMyLoc(find.text('Choose starting point')), findsOneWidget);
      await tapText(t, 'Choose starting point');
      await t.enterText(find.byKey(const Key('start-filter')), 'hometel');
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(ListTile, 'Hometel').first);
      await t.pumpAndSettle();
      expect(location(t), '/map?from=bldg-hometel');
      expect(inMyLoc(find.text('Starting from Hometel')), findsOneWidget);

      await tapBuilding(t, 'Quezon Hall');
      await tapText(t, 'Directions');
      expect(location(t), '/map?to=bldg-quezon-hall&from=bldg-hometel');
      expect(startLine(t), 'Hometel');
    });

    testWidgets('Start here with no destination: map-only start labelled', (t) async {
      await pumpLocal(t, '/map', shapes: withPark());
      await startHere(t, 'Wellness Park');
      expect(location(t), '/map?from=map%3A8');
      expect(inMyLoc(find.text('Starting from Wellness Park (map only)')), findsOneWidget);
    });

    testWidgets('after GPS is denied the picker is still there and works', (t) async {
      await pumpLocal(t, '/map', shapes: withPark(), location: FakeLocation(const LocationOutcome.failed(LocationFailure.denied)));
      await tapText(t, 'Use my location');
      expect(inMyLoc(find.textContaining('You can choose a starting point instead.')), findsOneWidget);
      await tapText(t, 'Choose starting point');
      await t.enterText(find.byKey(const Key('start-filter')), 'gate');
      await t.pumpAndSettle();
      await tapText(t, 'Entrance (Main Gate)', last: true);
      expect(location(t), '/map?from=map%3A41');
      expect(inMyLoc(find.text('Starting from Entrance (Main Gate) (map only)')), findsOneWidget);
      expect(find.textContaining('You can choose a starting point instead.'), findsNothing);
    });
  });
}
