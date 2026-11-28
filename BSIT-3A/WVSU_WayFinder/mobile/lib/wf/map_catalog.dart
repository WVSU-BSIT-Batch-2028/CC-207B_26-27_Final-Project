import 'dart:ui';

import '../data/campus.dart';

String normalizePlace(String value) => value.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '');
String floorLabel(int? floor) => floor == null || floor == 0 ? 'Floor not recorded' : 'Floor $floor';
String roomTitle(Map room) => (room['room_code'] == null ? room['name'] : room['label']) as String;

Map? resolveRoom(Map? place, String? key) {
  if (place == null || key == null) return null;
  final rooms = place['rooms'] as Map?;
  return (rooms?[key] ?? rooms?[(place['roomAliases'] as Map?)?[normalizePlace(key)]]) as Map?;
}

bool matchesPlace(Map room, Map building, String query) {
  final q = normalizePlace(query);
  return q.isEmpty || [room['room_code'], room['label'], room['name'], ...(room['aka'] as List? ?? []), building['name'], ...(building['aka'] as List? ?? [])]
      .whereType<String>().any((name) => normalizePlace(name).contains(q));
}

class MapCatalog {
  MapCatalog(this.data);
  final Map data;

  Offset point(double lng, double lat) {
    final p = data['projection'] as List;
    return projectCampusPoint(p, lng, lat);
  }

  CampusPaths get paths {
    final p = data['paths'] as Map?;
    double d(dynamic x) => (x as num).toDouble();
    return CampusPaths(
      [for (final e in p?['entrances'] as List? ?? []) Entrance(e['id'], e['buildingId'], e['name'], d(e['lng']), d(e['lat']), e['nodeId'])],
      [for (final n in p?['nodes'] as List? ?? []) WalkNode(n['id'], d(n['lng']), d(n['lat']))],
      [for (final e in p?['edges'] as List? ?? []) WalkEdge(e['id'], e['from'], e['to'], (e['lengthM'] as num?)?.toDouble())],
      [],
    );
  }

  String? buildingFor(String code) {
    final normalized = normalizePlace(code).toUpperCase();
    final rooms = (data['rooms'] as List?) ?? [];
    final prefixes = (data['prefixes'] as List?) ?? [];
    final id = rooms.where((r) => r['room_code'] == normalized).firstOrNull?['building_id']
        ?? prefixes.where((p) => p['prefix'] == RegExp(r'^[A-Z]+').stringMatch(normalized)).firstOrNull?['building_id'];
    return ((data['buildings'] as List?) ?? []).where((b) => b['id'] == id).firstOrNull?['app'] as String?;
  }

  void merge(Map<String, dynamic> places, Map prototypeFloors) {
    for (final b in data['buildings'] as List) {
      final pl = places.putIfAbsent(b['app'] as String, () => <String, dynamic>{'kind': 'Building', 'entrance': 'none'}) as Map;
      final old = (prototypeFloors[b['app']]?['rooms'] as Map?) ?? {};
      pl['dbId'] = b['id'];
      pl['name'] ??= b['name'];
      pl['shortName'] = b['short_name'];
      pl['about'] ??= b['description'];
      pl['aka'] = {...(pl['aka'] as List? ?? []), b['name'], b['short_name'], ...(b['aka'] as List? ?? [])}.whereType<String>().toList();
      final plans = <String, dynamic>{for (final p in (data['plans'] as List).where((p) => p['building_id'] == b['id'])) '${p['floor'] ?? 0}': p};
      final rooms = <String, dynamic>{};
      final aliases = <String, Set<String>>{};
      for (final room in (data['rooms'] as List).where((r) => r['building_id'] == b['id'])) {
        final id = room['id'] as String, floor = room['floor'] as int? ?? 0;
        final spot = (data['spots'] as List).where((s) => s['place_id'] == id && s['floor_plan_id'] == plans['$floor']?['id']).firstOrNull;
        final rect = spot?['shape'] == 'rect' ? [spot['x'], spot['y'], spot['w'], spot['h']] : null;
        rooms[id] = {...room as Map, 'label': room['room_label'] ?? room['name'], 'rect': rect, 'confirmed': rect != null, 'planFloor': floor};
        final names = [room['name'], room['room_label']].whereType<String>().map(normalizePlace).toSet();
        final oldKeys = old.entries.where((e) => e.value['floor'] == room['floor'] &&
            [e.value['label'], e.value['name']].whereType<String>().map(normalizePlace).any(names.contains)).map((e) => e.key);
        for (final value in [room['name'], room['room_label'], room['room_code'], ...(room['aka'] as List? ?? []), ...oldKeys].whereType<String>()) {
          aliases.putIfAbsent(normalizePlace(value), () => {}).add(id);
        }
      }
      pl['rooms'] = rooms;
      pl['roomAliases'] = {for (final e in aliases.entries) if (e.value.length == 1) e.key: e.value.single};
      pl['plans'] = plans;
      pl['floors'] = ({...plans.keys.map(int.parse), ...rooms.values.map((r) => r['planFloor'] as int)}.toList()..sort());
    }
  }
}

// The fitted outline projection is for rendering. The route planner uses geographic points.
Offset projectCampusPoint(List p, double lng, double lat) {
  final [a, b, c] = (p[0] as List).cast<double>();
  final [d, e, f] = (p[1] as List).cast<double>();
  final det = a * e - b * d;
  return Offset(((lng - c) * e - (lat - f) * b) / det, ((lat - f) * a - (lng - c) * d) / det);
}
