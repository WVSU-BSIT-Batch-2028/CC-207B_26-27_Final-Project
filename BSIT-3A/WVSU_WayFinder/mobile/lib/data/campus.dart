import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;

import '../core/config.dart';
import 'places_repository.dart' show PlacesException;

/// Where an entrance's position came from (entrances.position_source, proposed migration 0008).
/// `survey`: measured on site (the default, so rows from before the column keep their meaning).
/// `mapEstimate`: an approved doorway estimate read off the map, shown as "Approximate entrance" and
/// never routed to, even with a walkway node. A null nodeId alone does not mean "estimate": a surveyed
/// door can also be waiting for its walkway connection.
enum EntrancePositionSource {
  survey,
  mapEstimate;

  /// The stored spelling ('survey' / 'map_estimate'); anything else, or nothing, reads as survey.
  static EntrancePositionSource parse(Object? v) => v == 'map_estimate' ? mapEstimate : survey;
}

class Entrance {
  const Entrance(this.id, this.buildingId, this.name, this.lng, this.lat, this.nodeId, {this.positionSource = EntrancePositionSource.survey});
  final String id, buildingId, name;
  final double lng, lat;
  final String? nodeId;
  final EntrancePositionSource positionSource;

  bool get isMapEstimate => positionSource == EntrancePositionSource.mapEstimate;
}

class WalkNode {
  const WalkNode(this.id, this.lng, this.lat, {this.landmark});
  final String? landmark;
  final String id;
  final double lng, lat;
}

class WalkEdge {
  const WalkEdge(this.id, this.from, this.to, [this.lengthM, this.access, this.wayName, this.accessNote]);
  final String? access, wayName, accessNote;
  final String id, from, to;
  final double? lengthM;
}

class FloorPlan {
  const FloorPlan(this.id, this.buildingId, this.floor, this.label, this.imageUrl, {this.width, this.height});
  final String id, buildingId;
  final int? floor;
  final String? label;
  final String imageUrl;

  /// Image size in pixels, when recorded with the room positions.
  final int? width, height;
}

/// Where a room or office sits on one specific blueprint. Every number is a fraction (0-1) of that
/// image's width (x) or height (y), so the highlight stays on the room at any zoom or screen size.
class RoomSpot {
  const RoomSpot({required this.id, required this.floorPlanId, required this.placeId, required this.label, required this.shape,
      required this.x, required this.y, this.w, this.h, this.points = const []});
  final String id, floorPlanId, placeId;

  /// Label as printed on the blueprint.
  final String label;

  /// 'rect' | 'polygon' | 'marker'
  final String shape;
  final double x, y;
  final double? w, h;
  final List<(double, double)> points;

  factory RoomSpot.fromJson(Map<String, dynamic> j, {bool snake = false}) {
    double d(dynamic v) => (v as num).toDouble();
    double? o(dynamic v) => (v as num?)?.toDouble();
    return RoomSpot(
      id: j['id'] as String,
      floorPlanId: j[snake ? 'floor_plan_id' : 'floorPlanId'] as String,
      placeId: j[snake ? 'place_id' : 'placeId'] as String,
      label: j['label'] as String,
      shape: j['shape'] as String,
      x: d(j['x']),
      y: d(j['y']),
      w: o(j['w']),
      h: o(j['h']),
      points: [for (final p in (j['points'] as List? ?? const [])) (d((p as List)[0]), d(p[1]))],
    );
  }
}

class CampusPaths {
  const CampusPaths(this.entrances, this.nodes, this.edges, this.floorPlans, [this.roomSpots = const []]);
  final List<Entrance> entrances;
  final List<WalkNode> nodes;
  final List<WalkEdge> edges;
  final List<FloorPlan> floorPlans;
  final List<RoomSpot> roomSpots;

  /// The fixture/demo JSON shape (camelCase), shared with the web app.
  factory CampusPaths.fromFixture(Map<String, dynamic> j) {
    double d(dynamic x) => (x as num).toDouble();
    List<Map<String, dynamic>> l(String k) => (j[k] as List? ?? const []).cast<Map<String, dynamic>>();
    return CampusPaths(
      [
        for (final e in l('entrances'))
          Entrance(e['id'], e['buildingId'], e['name'], d(e['lng']), d(e['lat']), e['nodeId'], positionSource: EntrancePositionSource.parse(e['positionSource']))
      ],
      [for (final n in l('nodes')) WalkNode(n['id'], d(n['lng']), d(n['lat']), landmark: n['landmark'] as String?)],
      [for (final e in l('edges')) WalkEdge(e['id'], e['from'], e['to'], (e['lengthM'] as num?)?.toDouble(), e['access'], e['wayName'], e['accessNote'])],
      [
        for (final f in l('floorPlans'))
          FloorPlan(f['id'], f['buildingId'], f['floor'] as int?, f['label'], f['imageUrl'], width: (f['width'] as num?)?.toInt(), height: (f['height'] as num?)?.toInt())
      ],
      [for (final s in l('roomSpots')) RoomSpot.fromJson(s)],
    );
  }
}

// ---- routing (same rules as the web app) --------------------------------------------------
const walkSpeedMps = 1.2;
const snapRadiusM = 40.0;

double distanceM(double lng1, double lat1, double lng2, double lat2) {
  const r = 6371000.0;
  final dLat = (lat2 - lat1) * pi / 180, dLng = (lng2 - lng1) * pi / 180;
  final s = pow(sin(dLat / 2), 2) + cos(lat1 * pi / 180) * cos(lat2 * pi / 180) * pow(sin(dLng / 2), 2);
  return 2 * r * asin(sqrt(s));
}

int etaMinutes(double m) => max(1, (m / walkSpeedMps / 60).ceil());

class WalkRoute {
  const WalkRoute(this.nodeIds, this.points, this.meters, this.nodes, this.edges);
  final List<WalkNode> nodes;
  final List<WalkEdge> edges;
  final List<String> nodeIds;
  final List<(double lng, double lat)> points;
  final double meters;
  int get minutes => etaMinutes(meters);
}

WalkRoute? shortestPath(CampusPaths p, String from, String to) {
  final nodes = {for (final n in p.nodes) n.id: n};
  if (!nodes.containsKey(from) || !nodes.containsKey(to)) return null;
  final adj = <String, List<(String, double, WalkEdge)>>{};
  for (final e in p.edges) {
    final a = nodes[e.from], b = nodes[e.to];
    if (a == null || b == null) continue;
    final w = e.lengthM ?? distanceM(a.lng, a.lat, b.lng, b.lat);
    if (!w.isFinite || w <= 0) continue;
    if (e.access == null || e.access == 'both' || e.access == 'forward') {
      adj.putIfAbsent(e.from, () => []).add((e.to, w, e));
    }
    if (e.access == null || e.access == 'both' || e.access == 'reverse') {
      adj.putIfAbsent(e.to, () => []).add((e.from, w, e));
    }
  }
  final dist = <String, double>{from: 0};
  final prev = <String, (String, WalkEdge)>{};
  final todo = nodes.keys.toSet();
  while (todo.isNotEmpty) {
    String? u;
    for (final n in todo) {
      if (dist.containsKey(n) && (u == null || dist[n]! < dist[u]!)) u = n;
    }
    if (u == null) break;
    todo.remove(u);
    if (u == to) break;
    for (final (v, w, edge) in adj[u] ?? const <(String, double, WalkEdge)>[]) {
      final alt = dist[u]! + w;
      if (alt < (dist[v] ?? double.infinity)) {
        dist[v] = alt;
        prev[v] = (u, edge);
      }
    }
  }
  if (!dist.containsKey(to)) return null;
  final ids = [to];
  final edges = <WalkEdge>[];
  while (ids.first != from) {
    final (previous, edge) = prev[ids.first]!;
    ids.insert(0, previous);
    edges.insert(0, edge);
  }
  final routeNodes = [for (final id in ids) nodes[id]!];
  return WalkRoute(ids, [for (final n in routeNodes) (n.lng, n.lat)], dist[to]!, routeNodes, edges);
}

/// Entrances of a building that sit on the verified graph. Map estimates never count, even with a node.
List<Entrance> entrancesOf(CampusPaths p, String buildingId) =>
    p.entrances.where((e) => e.buildingId == buildingId && e.nodeId != null && !e.isMapEstimate).toList();

/// The building's approximate entrance, shown only while it has no connected, surveyed entrance:
/// once one exists the estimate is hidden and routing uses the surveyed door.
Entrance? approxEntranceOf(CampusPaths p, String buildingId) =>
    entrancesOf(p, buildingId).isNotEmpty ? null : p.entrances.where((e) => e.buildingId == buildingId && e.isMapEstimate).firstOrNull;

WalkNode? snapToNode(CampusPaths p, double lng, double lat) {
  WalkNode? best;
  var bestM = double.infinity;
  for (final n in p.nodes) {
    final m = distanceM(lng, lat, n.lng, n.lat);
    if (m < bestM) {
      bestM = m;
      best = n;
    }
  }
  return bestM <= snapRadiusM ? best : null;
}

({WalkRoute route, Entrance entrance})? routeBetween(CampusPaths p, {String? fromBuildingId, String? fromNodeId, required String toBuildingId}) {
  final starts = fromNodeId != null ? [fromNodeId] : entrancesOf(p, fromBuildingId ?? '').map((e) => e.nodeId!).toList();
  ({WalkRoute route, Entrance entrance})? best;
  for (final s in starts) {
    for (final ent in entrancesOf(p, toBuildingId)) {
      final r = shortestPath(p, s, ent.nodeId!);
      if (r != null && (best == null || r.meters < best.route.meters)) best = (route: r, entrance: ent);
    }
  }
  return best;
}

enum MissingRouteEvidence { missingCoverage, restrictions, disconnected }

MissingRouteEvidence missingRouteEvidence(CampusPaths paths, {String? fromBuildingId, String? fromNodeId, String? toBuildingId}) {
  final nodes = paths.nodes.map((node) => node.id).toSet();
  bool covered(String? id) => entrancesOf(paths, id ?? '').any((entry) => nodes.contains(entry.nodeId));
  final bothCovered = paths.edges.isNotEmpty &&
      (nodes.contains(fromNodeId) || covered(fromBuildingId)) && covered(toBuildingId);
  // Without a surveyed entrance at both ends, the gap is coverage, whatever edges exist elsewhere.
  if (!bothCovered) return MissingRouteEvidence.missingCoverage;
  if (paths.edges.any((edge) => edge.access != null && edge.access != 'both')) {
    final undirected = CampusPaths(paths.entrances, paths.nodes, [
      for (final edge in paths.edges) WalkEdge(edge.id, edge.from, edge.to, edge.lengthM),
    ], paths.floorPlans);
    if (routeBetween(undirected, fromBuildingId: fromBuildingId, fromNodeId: fromNodeId, toBuildingId: toBuildingId!) != null) {
      return MissingRouteEvidence.restrictions;
    }
  }
  return MissingRouteEvidence.disconnected;
}

// ---- repositories ----------------------------------------------------------------------------
abstract class CampusRepository {
  bool get isDemo;
  Future<CampusPaths> load();
}

class LiveCampusRepository implements CampusRepository {
  LiveCampusRepository(this.config, {http.Client? client}) : _client = client ?? http.Client();
  final AppConfig config;
  final http.Client _client;
  @override
  bool get isDemo => false;

  Future<List<Map<String, dynamic>>> _get(String path) async {
    final http.Response res;
    try {
      res = await _client.get(Uri.parse('${config.restBase}/$path&status=eq.verified'),
          headers: {'apikey': config.supabasePublishableKey, 'Accept': 'application/json'});
    } catch (_) {
      throw PlacesException('network error');
    }
    if (res.statusCode != 200) throw PlacesException('HTTP ${res.statusCode}');
    return (jsonDecode(res.body) as List).cast<Map<String, dynamic>>();
  }

  /// Room positions on blueprints (migration 0007). Before it is applied the table 404s: no spots yet.
  Future<List<Map<String, dynamic>>> _spots() async {
    try {
      return await _get('floor_plan_rooms?select=id,floor_plan_id,place_id,label,shape,x,y,w,h,points');
    } on PlacesException catch (e) {
      if (e.message == 'HTTP 404') return const [];
      rethrow;
    }
  }

  @override
  Future<CampusPaths> load() async {
    final r = await Future.wait([loadGraph(), _get('floor_plans?select=*'), _spots()]);
    final graph = r[0] as CampusPaths;
    final plans = r[1] as List<Map<String, dynamic>>;
    final spots = r[2] as List<Map<String, dynamic>>;
    return CampusPaths(graph.entrances, graph.nodes, graph.edges, [
      for (final f in plans)
        FloorPlan(f['id'], f['building_id'], f['floor'] as int?, f['label'], config.storageUrl(f['image_url'] as String), width: (f['width_px'] as num?)?.toInt(), height: (f['height_px'] as num?)?.toInt())
    ], [for (final s in spots) RoomSpot.fromJson(s, snake: true)]);
  }

  Future<CampusPaths> loadGraph() async {
    final r = await Future.wait([
      // select=* so position_source (proposed 0008) is picked up once it exists; until then every row is a survey.
      _get('entrances?select=*'),
      _get('walk_nodes?select=*'),
      _get('walk_edges?select=*'),
    ]);
    double d(dynamic x) => (x as num).toDouble();
    return CampusPaths(
      [
        for (final e in r[0])
          Entrance(e['id'], e['building_id'], e['name'], d(e['lng']), d(e['lat']), e['node_id'], positionSource: EntrancePositionSource.parse(e['position_source']))
      ],
      [for (final n in r[1]) WalkNode(n['id'], d(n['lng']), d(n['lat']), landmark: n['landmark'] as String?)],
      [for (final e in r[2]) WalkEdge(e['id'], e['from_node'], e['to_node'], (e['length_m'] as num?)?.toDouble(), e['pedestrian_access'], e['way_name'], e['access_note'])],
      const [],
    );
  }
}

/// DEMO walkways (copy of the web fixture). Only when Supabase is not configured.
class DemoCampusRepository implements CampusRepository {
  DemoCampusRepository({Future<String> Function()? loader}) : _loader = loader ?? (() => rootBundle.loadString('assets/demo/campus.json'));
  final Future<String> Function() _loader;
  @override
  bool get isDemo => true;

  @override
  Future<CampusPaths> load() async => CampusPaths.fromFixture(jsonDecode(await _loader()) as Map<String, dynamic>);
}

CampusRepository createCampusRepository(AppConfig c) => c.isLive ? LiveCampusRepository(c) : DemoCampusRepository();


/// Turns derived from surveyed route geometry, omitting minor bearing changes.
Iterable<(int, String)> walkingTurns(List<(double, double)> points) sync* {
  for (var i = 1; i < points.length - 1; i++) {
    final a = points[i - 1], b = points[i], c = points[i + 1];
    if (a == b || b == c) continue;
    final scale = cos(b.$2 * pi / 180);
    final heading = atan2(b.$2 - a.$2, (b.$1 - a.$1) * scale);
    final next = atan2(c.$2 - b.$2, (c.$1 - b.$1) * scale);
    final turn = atan2(sin(next - heading), cos(next - heading));
    if (turn.abs() < pi * 25 / 180) continue;
    yield (i, turn.abs() > pi * 155 / 180 ? 'Turn around' : turn > 0 ? 'Turn left' : 'Turn right');
  }
}

Iterable<String> walkingInstructions(WalkRoute route) sync* {
  final turns = {for (final (index, instruction) in walkingTurns(route.points)) index: instruction};
  for (var i = 0; i < route.edges.length; i++) {
    final edge = route.edges[i], previous = i > 0 ? route.edges[i - 1] : null;
    final turn = turns[i], landmark = route.nodes[i].landmark, name = edge.wayName;
    final newWay = name != null && name != previous?.wayName;
    if (turn != null) {
      yield '$turn${landmark == null ? '' : ' at $landmark'}${newWay ? ' onto $name' : ''}';
    } else if (newWay) {
      yield 'Follow $name${landmark == null ? '' : ' from $landmark'}';
    }
    final note = edge.accessNote;
    if (note != null && note != previous?.accessNote) yield note;
  }
}
