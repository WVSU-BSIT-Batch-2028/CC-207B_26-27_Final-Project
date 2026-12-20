import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

enum TravelMode { drive, walk }

class RouteNavigator extends ChangeNotifier {
  RouteNavigator._();
  static final RouteNavigator instance = RouteNavigator._();

  static const _distance = Distance();

  LatLng? target;
  String? targetName;
  TravelMode mode = TravelMode.drive;

  List<LatLng> points = const [];
  double? meters;
  double? seconds;
  bool loading = false;

  bool estimated = false;

  LatLng? _from;
  int _token = 0;

  bool get active => target != null;
  bool get waitingForLocation => active && _from == null;

  Future<void> start({
    required LatLng to,
    required String name,
    LatLng? from,
  }) async {
    _token++;
    target = to;
    targetName = name;
    points = const [];
    meters = null;
    seconds = null;
    estimated = false;
    loading = false;
    _from = null;
    notifyListeners();
    if (from != null) await updateFrom(from);
  }

  Future<void> setMode(TravelMode m) async {
    if (m == mode) return;
    mode = m;
    notifyListeners();
    if (_from != null) await _fetch();
  }

  void clear() {
    _token++;
    target = null;
    targetName = null;
    points = const [];
    meters = null;
    seconds = null;
    loading = false;
    estimated = false;
    _from = null;
    notifyListeners();
  }

  Future<void> updateFrom(LatLng here) async {
    if (!active) return;
    final last = _from;
    if (last != null && _distance.as(LengthUnit.Meter, last, here) < 150)
      return;
    _from = here;
    await _fetch();
  }

  Future<void> _fetch() async {
    final from = _from;
    final to = target;
    if (from == null || to == null) return;

    final token = ++_token;
    loading = true;
    notifyListeners();

    List<LatLng> pts;
    double m;
    double s;
    bool est = false;

    try {
      final base = mode == TravelMode.walk
          ? 'https://routing.openstreetmap.de/routed-foot'
          : 'https://routing.openstreetmap.de/routed-car';
      final url = Uri.parse(
        '$base/route/v1/driving/'
        '${from.longitude},${from.latitude};${to.longitude},${to.latitude}'
        '?overview=full&geometries=geojson',
      );
      final res = await http.get(url).timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}');
      final json = jsonDecode(res.body) as Map<String, dynamic>;
      final routes = json['routes'] as List?;
      if (routes == null || routes.isEmpty) throw Exception('No route found');
      final r = routes.first as Map<String, dynamic>;
      pts = ((r['geometry'] as Map)['coordinates'] as List)
          .map(
            (c) => LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()),
          )
          .toList();
      m = (r['distance'] as num).toDouble();
      s = (r['duration'] as num).toDouble();
    } catch (_) {
      final straight = _distance.as(LengthUnit.Meter, from, to);
      pts = [from, to];
      m = straight;
      s = straight / (mode == TravelMode.walk ? 1.4 : 8.3);
      est = true;
    }

    if (token != _token) return;
    points = pts;
    meters = m;
    seconds = s;
    estimated = est;
    loading = false;
    notifyListeners();
  }
}
