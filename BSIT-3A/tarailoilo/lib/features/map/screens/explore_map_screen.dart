import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/routes.dart';
import '../controllers/places_tracker.dart';
import '../controllers/route_navigator.dart';
import '../../../data/iloilo_places.dart';
import '../../../data/offline_map_service.dart';
import '../../../data/places_repository.dart';
import '../widgets/explore_map_widgets.dart';
import '../../../data/remote/supabase_service.dart';
import '../../../widgets/favorite_button.dart' show requireAccount;
import '../../../app/providers.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

class ExploreMapScreen extends StatefulWidget {
  const ExploreMapScreen({
    super.key,
    this.focusSlug,
    this.startRoute = false,
    this.toLat,
    this.toLng,
    this.toName,
  });

  final String? focusSlug;
  final bool startRoute;
  final double? toLat;
  final double? toLng;
  final String? toName;

  @override
  State<ExploreMapScreen> createState() => _ExploreMapScreenState();
}

class _ExploreMapScreenState extends State<ExploreMapScreen>
    with WidgetsBindingObserver {
  final _mapController = MapController();
  final _tracker = PlacesTracker.instance;
  final _offline = OfflineMapService.instance;
  final _repo = PlacesRepository.instance;
  final _nav = RouteNavigator.instance;

  late final Future<void> _ready;
  late final TileProvider _tiles;
  PlaceCategory? _filter;
  Place? _selected;

  bool _mapReady = false;
  bool _routeFitted = false;
  LatLng? _pendingCenter;
  String? _pendingFocus;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    _ready = _offline.ensureInitialised().then(
      (_) => _tiles = _offline.tileProvider(),
    );
    _offline.downloadWhenOnline();

    _repo.addListener(_onRepoChanged);
    _nav.addListener(_onNavChanged);
    _tracker.onPlacePassed = _showPassedBanner;
    _tracker.addListener(_onTrackerChanged);

    _repo.startAutoRefresh();
    _repo.loadCached().then((_) {
      if (!mounted) return;
      _repo.refresh();
      _applyDeepLink();
    });

    // Recording saves a journey, so it starts automatically only for logged-in users.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final isGuest = ProviderScope.containerOf(
        context,
        listen: false,
      ).read(sessionProvider).isGuest;
      if (!isGuest) _startTracking();
    });
  }

  @override
  void didUpdateWidget(covariant ExploreMapScreen old) {
    super.didUpdateWidget(old);
    // The Map tab stays alive, so new links arrive as updated widget params.
    if (old.focusSlug != widget.focusSlug ||
        old.startRoute != widget.startRoute ||
        old.toLat != widget.toLat ||
        old.toLng != widget.toLng) {
      _applyDeepLink();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _repo.refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _repo.removeListener(_onRepoChanged);
    _nav.removeListener(_onNavChanged);
    _tracker.removeListener(_onTrackerChanged);
    if (_tracker.onPlacePassed == _showPassedBanner) {
      _tracker.onPlacePassed = null;
    }
    _repo.stopAutoRefresh();
    _mapController.dispose();
    super.dispose();
  }

  void _onRepoChanged() {
    if (!mounted) return;
    final slug = _pendingFocus;
    if (slug != null && _repo.bySlug(slug) != null) {
      _pendingFocus = null;
      _focusSlug(slug);
    }
    setState(() {});
  }

  void _onTrackerChanged() {
    if (!mounted) return;
    final here = _tracker.current;
    if (here != null && _nav.active) _nav.updateFrom(here);
    setState(() {});
  }

  void _onNavChanged() {
    if (!mounted) return;
    if (!_nav.active) {
      _routeFitted = false;
    } else if (!_routeFitted && _nav.points.length > 1) {
      _routeFitted = true;
      _fitRoute();
    }
    setState(() {});
  }

  Future<void> _startTracking() async {
    final ok = await _tracker.start();
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Turn on location access to track your route.'),
        ),
      );
    }
  }

  void _showPassedBanner(Place place) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('You passed ${place.name}')));
  }

  void _applyDeepLink() {
    final slug = widget.focusSlug;
    if (slug != null) {
      if (_repo.bySlug(slug) != null) {
        _pendingFocus = null;
        _focusSlug(slug);
      } else {
        _pendingFocus =
            slug; // places still loading; _onRepoChanged finishes it
      }
    } else if (widget.toLat != null && widget.toLng != null) {
      _startRoute(
        LatLng(widget.toLat!, widget.toLng!),
        widget.toName ?? 'Destination',
      );
    }
  }

  void _focusSlug(String slug) {
    final p = _repo.bySlug(slug);
    if (p == null) return;
    if (_filter != null && _filter != p.category)
      setState(() => _filter = null);
    if (widget.startRoute) {
      _startRoute(p.position, p.name);
    } else {
      _openPlace(p);
    }
  }

  void _moveTo(LatLng c, double zoom) {
    if (_mapReady) {
      _mapController.move(c, zoom);
    } else {
      _pendingCenter = c;
    }
  }

  void _openPlace(Place p) {
    setState(() => _selected = p);
    _moveTo(LatLng(p.position.latitude + 0.0017, p.position.longitude), 16);
  }

  Future<void> _startRoute(LatLng to, String name) async {
    _routeFitted = false;
    LatLng? from = _tracker.current;
    if (from == null) {
      try {
        final pos = await Geolocator.getCurrentPosition().timeout(
          const Duration(seconds: 10),
        );
        from = LatLng(pos.latitude, pos.longitude);
      } catch (_) {
        // no permission/signal yet; the route starts when tracking gets a fix
      }
    }
    await _nav.start(to: to, name: name, from: from);
  }

  void _fitRoute() {
    if (!_mapReady || _nav.points.length < 2) return;
    try {
      _mapController.fitCamera(
        CameraFit.bounds(
          bounds: LatLngBounds.fromPoints(_nav.points),
          padding: const EdgeInsets.fromLTRB(40, 60, 40, 190),
          maxZoom: 17,
        ),
      );
    } catch (_) {}
  }

  Future<void> _openExternal() async {
    final t = _nav.target;
    if (t == null) return;
    final travel = _nav.mode == TravelMode.walk ? 'walking' : 'driving';
    final uri = Uri.parse(
      'https://www.google.com/maps/dir/?api=1&destination=${t.latitude},${t.longitude}&travelmode=$travel',
    );
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open Google Maps.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Column(
        children: [
          MapHeader(
            onScan: () => requireAccount(
              context,
              'TARA Lens',
              () => context.push(AppRoutes.scan(mode: 'landmark')),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const MapLegend(),
                const SizedBox(height: 8),
                Row(
                  children: [
                    PlaceFilterDropdown(
                      value: _filter,
                      onChanged: (v) => setState(() => _filter = v),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(28),
                child: FutureBuilder<void>(
                  future: _ready,
                  builder: (context, snap) {
                    if (snap.connectionState != ConnectionState.done) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    return _buildMap();
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _statusBanner() {
    String? text;
    Widget? action;
    if (!SupabaseService.isReady && _repo.places.isEmpty) {
      text = 'Places come from Supabase, which is not configured';
    } else if (_repo.places.isEmpty && _repo.syncing) {
      text = 'Loading places…';
    } else if (_repo.places.isEmpty) {
      text = _repo.lastError != null
          ? 'Couldn\'t load places. Check your internet connection.'
          : 'No places yet.';
      action = TextButton(onPressed: _repo.refresh, child: const Text('Retry'));
    }
    if (text == null) return const SizedBox.shrink();
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          children: [
            Expanded(child: Text(text, style: const TextStyle(fontSize: 12))),
            if (action != null) action,
          ],
        ),
      ),
    );
  }

  Widget _buildMap() {
    final places = _repo.places
        .where((p) => _filter == null || p.category == _filter)
        .toList();

    return Stack(
      children: [
        FlutterMap(
          mapController: _mapController,
          options: MapOptions(
            initialCenter: const LatLng(10.7020, 122.5600),
            initialZoom: 13.5,
            minZoom: OfflineMapService.minZoom.toDouble(),
            maxZoom: 18,
            cameraConstraint: CameraConstraint.containCenter(
              bounds: OfflineMapService.bounds,
            ),
            onTap: (_, __) {
              // <-- new
              if (_selected != null) setState(() => _selected = null);
            },
            onMapReady: () {
              _mapReady = true;
              final c = _pendingCenter;
              if (c != null) {
                _pendingCenter = null;
                _mapController.move(c, 16);
              }
              if (_nav.active && _nav.points.length > 1) _fitRoute();
            },
          ),

          children: [
            TileLayer(
              urlTemplate: OfflineMapService.urlTemplate,
              userAgentPackageName: OfflineMapService.userAgent,
              tileProvider: _tiles,
              maxNativeZoom:
                  OfflineMapService.maxCachedZoom, // overzoom cached tiles
            ),
            if (_tracker.path.length > 1)
              PolylineLayer(
                polylines: [
                  Polyline(
                    points: List.of(_tracker.path),
                    strokeWidth: 5,
                    color: mapMagenta,
                    borderStrokeWidth: 1.5,
                    borderColor: Colors.white,
                  ),
                ],
              ),

            if (_nav.active && _nav.points.length > 1)
              PolylineLayer(
                polylines: [
                  Polyline(
                    points: _nav.points,
                    strokeWidth: 6,
                    color: mapRouteBlue.withValues(
                      alpha: _nav.estimated ? 0.6 : 1,
                    ),
                    borderStrokeWidth: 2,
                    borderColor: Colors.white,
                    pattern: _nav.estimated
                        ? StrokePattern.dotted()
                        : const StrokePattern.solid(),
                  ),
                ],
              ),

            MarkerLayer(
              markers: [
                for (final p in places) placeMarker(p, () => _openPlace(p)),
              ],
            ),

            if (_nav.active && _nav.target != null)
              MarkerLayer(
                markers: [
                  Marker(
                    point: _nav.target!,
                    width: 28,
                    height: 28,
                    child: Container(
                      decoration: BoxDecoration(
                        color: mapRouteBlue,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                      child: const Icon(
                        Icons.flag,
                        size: 15,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            if (_tracker.current != null)
              MarkerLayer(
                markers: [
                  Marker(
                    point: _tracker.current!,
                    width: 22,
                    height: 22,
                    child: Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFF1E88E5),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 3),
                      ),
                    ),
                  ),
                ],
              ),

            if (_selected != null)
              MarkerLayer(
                markers: [
                  placeBubbleMarker(
                    _selected!,
                    onDirections: () {
                      final p = _selected!;
                      setState(() => _selected = null);
                      _startRoute(p.position, p.name);
                    },
                    onDetails: () {
                      final p = _selected!;
                      if (p.fromDining) {
                        context.go(AppRoutes.restaurant(p.slug));
                      } else {
                        context.push(AppRoutes.landmark(p.slug));
                      }
                    },
                  ),
                ],
              ),

            const SimpleAttributionWidget(
              source: Text('© OpenStreetMap contributors'),
            ),
          ],
        ),
        Positioned(
          top: 10,
          left: 10,
          right: 10,
          child: Column(
            children: [
              OfflineDownloadBanner(service: _offline),
              _statusBanner(),
            ],
          ),
        ),

        // Directions card
        if (_nav.active)
          Positioned(
            left: 10,
            right: 64,
            bottom: 12,
            child: RouteInfoCard(
              navigator: _nav,
              onClose: _nav.clear,
              onOpenExternal: _openExternal,
            ),
          ),

        Positioned(
          right: 12,
          bottom: 12,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FloatingActionButton.small(
                heroTag: 'sync',
                backgroundColor: Colors.white,
                onPressed: _repo.refresh,
                tooltip: 'Refresh places',
                child: _repo.syncing
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: mapMagenta,
                        ),
                      )
                    : const Icon(Icons.sync, color: mapMagenta),
              ),
              const SizedBox(height: 8),
              MapOverlayControls(
                tracking: _tracker.tracking,
                onRecenter: () {
                  final c = _tracker.current;
                  if (c != null) _mapController.move(c, 16);
                },
                onToggleRecording: () => _tracker.tracking
                    ? _tracker.stop()
                    : requireAccount(
                        context,
                        'Route recording',
                        _startTracking,
                      ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
