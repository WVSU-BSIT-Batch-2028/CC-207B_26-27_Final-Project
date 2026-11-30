import 'dart:ui';

import '../data/campus.dart';

typedef RedSegment = ({WalkEdge edge, Offset a, Offset b});
typedef WalkwaySnap = ({RedSegment segment, Offset point, double t, double gap});

class RedWalkways {
  RedWalkways(this.graph, this.access);
  final CampusPaths graph;
  final Map access;
  static const _snapLimit = 48.0; // Campus outline units.
  static const _pinNode = 'map-pin';

  late final List<RedSegment> segments = _segments();

  List<RedSegment> _segments() {
    final byId = {for (final node in graph.nodes) node.id: Offset(node.lng, node.lat)};
    final result = <RedSegment>[];
    for (final edge in graph.edges) {
      final a = byId[edge.from], b = byId[edge.to];
      if (a != null && b != null && a != b) result.add((edge: edge, a: a, b: b));
    }
    return result;
  }

  WalkwaySnap? snap(Offset pin) {
    WalkwaySnap? best;
    for (final segment in segments) {
      final delta = segment.b - segment.a, offset = pin - segment.a;
      final t = ((offset.dx * delta.dx + offset.dy * delta.dy) / delta.distanceSquared).clamp(0.0, 1.0);
      final point = segment.a + delta * t;
      final gap = (pin - point).distance;
      if (gap <= _snapLimit && (best == null || gap < best.gap)) {
        best = (segment: segment, point: point, t: t, gap: gap);
      }
    }
    return best;
  }

  Map<String, dynamic>? routeFromPin(Offset pin, String to) {
    final snapped = snap(pin), end = access[to] as Map?;
    final target = end?['nodeId'] as String?;
    if (snapped == null || target == null) return null;
    final edge = snapped.segment.edge, t = snapped.t;
    final atEnd = t == 0 || t == 1;
    final paths = atEnd ? graph : CampusPaths(
      graph.entrances,
      [...graph.nodes, WalkNode(_pinNode, snapped.point.dx, snapped.point.dy)],
      [
        ...graph.edges.where((other) => other.id != edge.id),
        WalkEdge('${edge.id}-pin-first', edge.from, _pinNode, edge.lengthM! * t, edge.access),
        WalkEdge('${edge.id}-pin-last', _pinNode, edge.to, edge.lengthM! * (1 - t), edge.access),
      ],
      graph.floorPlans,
      graph.roomSpots,
    );
    final route = shortestPath(paths, t == 0 ? edge.from : t == 1 ? edge.to : _pinNode, target);
    if (route == null) return null;
    return {
      'from': 'pin', 'to': to, 'fromLabel': 'Walkway near your pin',
      'toLabel': end!['name'], 'toShort': end['name'],
      'pts': [for (final (x, y) in route.points) [x, y]], 'verified': false, 'meters': route.meters, 'minutes': route.minutes,
    };
  }
}
