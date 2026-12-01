import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';

import '../../../app/routes.dart';
import '../../../core/utils/formatters.dart' show formatDistance;
import '../../../data/journey_store.dart';
import '../../../data/offline_map_service.dart';
import '../../../data/iloilo_places.dart' show PlaceCategoryX;
import '../widgets/explore_map_widgets.dart' show mapMagenta, mapLegendText;
import 'places_passed_screen.dart'
    show JourneyHeader, journeyDateLabel, journeyDurationLabel;

/// S17 Route detail: one recorded journey drawn on the (offline) map, with
/// the places you passed listed underneath.
class RouteDetailScreen extends StatefulWidget {
  const RouteDetailScreen({super.key, required this.routeId});

  final String routeId;

  @override
  State<RouteDetailScreen> createState() => _RouteDetailScreenState();
}

class _RouteDetailScreenState extends State<RouteDetailScreen> {
  final _store = JourneyStore.instance;
  final _offline = OfflineMapService.instance;
  final _map = MapController();

  late final TileProvider _tiles;
  late final Future<void> _ready = Future.wait([
    _store.load(),
    _offline.ensureInitialised(),
  ]).then((_) => _tiles = _offline.tileProvider());

  bool _fitted = false;

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  void _fit(Journey j) {
    if (_fitted) return;
    final pts = [...j.points, ...j.places.map((p) => p.position)];
    if (pts.isEmpty) return;
    _fitted = true;
    try {
      if (pts.length == 1) {
        _map.move(pts.first, 16);
        return;
      }
      _map.fitCamera(
        CameraFit.bounds(
          bounds: LatLngBounds.fromPoints(pts),
          padding: const EdgeInsets.all(40),
          maxZoom: 17,
        ),
      );
    } catch (_) {}
  }

  Widget _dot(Color c) => Container(
    decoration: BoxDecoration(
      color: c,
      shape: BoxShape.circle,
      border: Border.all(color: Colors.white, width: 2),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Column(
        children: [
          const JourneyHeader(title: 'YOUR ROUTE'),
          Expanded(
            child: FutureBuilder<void>(
              future: _ready,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                return ListenableBuilder(
                  listenable: _store,
                  builder: (context, _) {
                    final j = _store.byId(widget.routeId);
                    if (j == null)
                      return const Center(child: Text('Route not found.'));
                    return _body(context, j);
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _body(BuildContext context, Journey j) {
    final center = j.points.isNotEmpty
        ? j.points.first
        : (j.places.isNotEmpty
              ? j.places.first.position
              : const LatLng(10.7020, 122.5600));

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  journeyDateLabel(j.startedAt),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                  ),
                ),
              ),
              Text(
                '${formatDistance(j.distanceMeters)} · ${journeyDurationLabel(j.duration)}',
                style: const TextStyle(
                  color: mapMagenta,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          flex: 5,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: FlutterMap(
                mapController: _map,
                options: MapOptions(
                  initialCenter: center,
                  initialZoom: 15,
                  minZoom: OfflineMapService.minZoom.toDouble(),
                  maxZoom: 18,
                  onMapReady: () => _fit(j),
                ),
                children: [
                  TileLayer(
                    urlTemplate: OfflineMapService.urlTemplate,
                    userAgentPackageName: OfflineMapService.userAgent,
                    tileProvider: _tiles,
                    maxNativeZoom: OfflineMapService.maxCachedZoom,
                  ),
                  if (j.points.length > 1)
                    PolylineLayer(
                      polylines: [
                        Polyline(
                          points: j.points,
                          strokeWidth: 5,
                          color: mapMagenta,
                          borderStrokeWidth: 1.5,
                          borderColor: Colors.white,
                        ),
                      ],
                    ),
                  MarkerLayer(
                    markers: [
                      for (final p in j.places)
                        Marker(
                          point: p.position,
                          width: 40,
                          height: 44,
                          alignment: Alignment.topCenter,
                          child: Icon(
                            Icons.location_on_outlined,
                            size: 40,
                            color: p.category.color,
                          ),
                        ),
                      if (j.points.isNotEmpty)
                        Marker(
                          point: j.points.first,
                          width: 18,
                          height: 18,
                          child: _dot(Colors.green),
                        ),
                      if (j.points.length > 1)
                        Marker(
                          point: j.points.last,
                          width: 18,
                          height: 18,
                          child: _dot(mapMagenta),
                        ),
                    ],
                  ),
                  const SimpleAttributionWidget(
                    source: Text('© OpenStreetMap contributors'),
                  ),
                ],
              ),
            ),
          ),
        ),
        Expanded(
          flex: 4,
          child: j.places.isEmpty
              ? const Center(child: Text('No places passed on this route.'))
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  children: [
                    const Text(
                      'Places on this route',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    for (final p in j.places)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          Icons.location_on,
                          color: p.category.color,
                        ),
                        title: Text(
                          p.name,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          journeyDateLabel(p.at),
                          style: const TextStyle(
                            color: mapLegendText,
                            fontSize: 11,
                          ),
                        ),
                        trailing: const Icon(
                          Icons.chevron_right,
                          color: mapMagenta,
                        ),
                        onTap: () => context.go(AppRoutes.mapFocus(p.slug)),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}
