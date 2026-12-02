import 'package:flutter_test/flutter_test.dart';
import 'package:wvsu_wayfinder/data/campus.dart';
import 'package:wvsu_wayfinder/wf/core.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('known directions follow authored vertices and stay in route preview', () async {
    final data = await WFData.load();
    final forward = data.routeFor('cict-building', 'quezon-hall')!;
    final reverse = data.routeFor('quezon-hall', 'cict-building')!;
    expect(reverse['pts'], (forward['pts'] as List).reversed.toList());
    final pixels = (forward['pts'] as List).take(4).map((p) => [(p[0] * 4.12 - 32).round(), (p[1] * 4.12 - 418).round()]);
    expect(pixels, [[651, 843], [632, 832], [671, 782], [637, 754]]);
    final branch = data.routeFor('quezon-hall', 'cod')!;
    expect(branch['verified'], isFalse);
    expect(data.routeFor('coe', 'nab')!['pts'], hasLength(1));
    final places = data.previewAccess.keys.whereType<String>().where((id) => id != 'main-gate' && data.previewAccess[id]['nodeId'] != null);
    expect(places, hasLength(41));
    for (final from in places) {
      for (final to in places) {
        if (from != to) expect(data.routeFor(from, to)?['verified'], isFalse, reason: '$from → $to');
      }
    }
    for (final place in data.places.entries) {
      final route = data.routeFor('outline-entrancemaingate', place.key);
      expect(route != null, place.key != 'outline-entrancemaingate' && data.previewAccess[place.key]?['nodeId'] != null, reason: place.key);
      final id = place.value['dbId'] as String? ?? place.key;
      expect(routeBetween(data.catalog.paths, fromBuildingId: 'landmark-entrance-main-gate', toBuildingId: id), isNull);
    }
  });

  test('synthetic crossing honors direction, blocked links and visible landmarks', () {
    const paths = CampusPaths([], [
      WalkNode('a', 122.5610, 10.7130),
      WalkNode('b', 122.5610, 10.7131, landmark: 'test sign'),
      WalkNode('c', 122.5611, 10.7131),
    ], [
      WalkEdge('a-b', 'a', 'b', 10),
      WalkEdge('b-c', 'b', 'c', 10, 'forward', 'Test crossing', 'Yield to vehicles'),
      WalkEdge('c-a', 'c', 'a', 1, 'blocked'),
    ], []);
    final route = shortestPath(paths, 'a', 'c')!;
    expect(route.edges.map((edge) => edge.id), ['a-b', 'b-c']);
    expect(walkingInstructions(route), ['Turn right at test sign onto Test crossing', 'Yield to vehicles']);
    expect(shortestPath(paths, 'c', 'a'), isNull);
  });

  test('missing evidence reports coverage gaps even when an unrelated edge is restricted', () {
    const paths = CampusPaths([
      Entrance('cict', 'bldg-cict', 'CICT door', 122.561, 10.713, 'a'),
      Entrance('qh', 'bldg-qh', 'Quezon door', 122.562, 10.713, 'b'),
    ], [
      WalkNode('a', 122.561, 10.713),
      WalkNode('b', 122.562, 10.713),
      WalkNode('c', 122.563, 10.713),
      WalkNode('d', 122.564, 10.713),
    ], [
      WalkEdge('a-b', 'a', 'b', 70, 'both'),
      WalkEdge('c-d', 'c', 'd', 20, 'blocked'),
    ], []);
    // Unsurveyed destination: estimate fallback must be allowed.
    expect(
      missingRouteEvidence(paths, fromBuildingId: 'bldg-cict', toBuildingId: 'bldg-gym'),
      MissingRouteEvidence.missingCoverage,
    );
    // Both covered, only link is a one-way edge against the walk direction.
    const oneWay = CampusPaths([
      Entrance('cict', 'bldg-cict', 'CICT door', 122.561, 10.713, 'a'),
      Entrance('qh', 'bldg-qh', 'Quezon door', 122.562, 10.713, 'b'),
    ], [
      WalkNode('a', 122.561, 10.713),
      WalkNode('b', 122.562, 10.713),
    ], [
      WalkEdge('a-b', 'a', 'b', 70, 'forward'),
    ], []);
    expect(
      missingRouteEvidence(oneWay, fromBuildingId: 'bldg-qh', toBuildingId: 'bldg-cict'),
      MissingRouteEvidence.restrictions,
    );
    // Both covered, no link at all, with an unrelated restricted edge present.
    const disconnected = CampusPaths([
      Entrance('cict', 'bldg-cict', 'CICT door', 122.561, 10.713, 'a'),
      Entrance('qh', 'bldg-qh', 'Quezon door', 122.562, 10.713, 'b'),
    ], [
      WalkNode('a', 122.561, 10.713),
      WalkNode('b', 122.562, 10.713),
      WalkNode('c', 122.563, 10.713),
      WalkNode('d', 122.564, 10.713),
    ], [
      WalkEdge('c-d', 'c', 'd', 20, 'blocked'),
    ], []);
    expect(
      missingRouteEvidence(disconnected, fromBuildingId: 'bldg-cict', toBuildingId: 'bldg-qh'),
      MissingRouteEvidence.disconnected,
    );
  });
}
