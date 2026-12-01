import 'dart:async';
import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:latlong2/latlong.dart';

import 'remote/supabase_service.dart';
import 'iloilo_places.dart';

class PlacesRepository extends ChangeNotifier {
  PlacesRepository._();
  static final PlacesRepository instance = PlacesRepository._();

  static const _landmarksKey = 'places_cache_v1';
  static const _restaurantsKey = 'dining_places_cache_v1';
  static const _syncedKey = 'places_synced_at_v1';

  List<Place> _landmarks = const [];
  List<Place> _restaurants = const [];
  List<Place> _places = const [];
  List<Place> get places => _places;

  bool syncing = false;
  String? lastError;
  DateTime? lastSynced;

  bool _cacheLoaded = false;
  StreamSubscription<List<ConnectivityResult>>? _conn;
  Timer? _timer;

  Place? bySlug(String slug) {
    for (final p in _places) {
      if (p.slug == slug) return p;
    }
    return null;
  }

  void _merge() {
    final seen = <String>{};
    _places = [
      for (final p in [..._landmarks, ..._restaurants])
        if (seen.add(p.slug)) p,
    ];
  }

  static List<Place> _decode(String? raw) {
    if (raw == null) return const [];
    return (jsonDecode(raw) as List)
        .map((e) => Place.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static String _encode(List<Place> list) =>
      jsonEncode(list.map((p) => p.toJson()).toList());

  static String? _clean(dynamic v) {
    final s = (v as String?)?.trim();
    return (s == null || s.isEmpty) ? null : s;
  }

  static String? _small(String? url) {
    if (url == null) return null;
    if (url.contains('ctfassets.net') && !url.contains('?'))
      return '$url?w=900';
    return url;
  }

  /// Reads the saved copy from the device.
  Future<void> loadCached() async {
    if (_cacheLoaded) return;
    _cacheLoaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      _landmarks = _decode(prefs.getString(_landmarksKey));
      _restaurants = _decode(prefs.getString(_restaurantsKey));
      final ts = prefs.getString(_syncedKey);
      if (ts != null) lastSynced = DateTime.tryParse(ts);
      _merge();
    } catch (_) {}
    notifyListeners();
  }

  Future<void> refresh() async {
    if (syncing) return;
    syncing = true;
    lastError = null;
    notifyListeners();

    final errors = <String>[];
    var anyOk = false;
    try {
      if (SupabaseService.isReady) {
        final prefs = await SharedPreferences.getInstance();

        try {
          _landmarks = await _fetchLandmarks();
          await prefs.setString(_landmarksKey, _encode(_landmarks));
          anyOk = true;
        } catch (e) {
          errors.add('Landmarks: $e');
        }

        try {
          _restaurants = await _fetchRestaurants();
          await prefs.setString(_restaurantsKey, _encode(_restaurants));
          anyOk = true;
        } catch (e) {
          errors.add('Restaurants: $e');
        }

        _merge();
        if (anyOk) {
          lastSynced = DateTime.now();
          await prefs.setString(_syncedKey, lastSynced!.toIso8601String());
        }
      }
    } catch (e) {
      lastError = e.toString();
    } finally {
      if (errors.isNotEmpty) {
        lastError = errors.join(' | ');
        debugPrint('Places refresh problems: $lastError');
      }
      syncing = false;
      notifyListeners();
    }
    unawaited(_prefetchImages(_places));
  }

  Future<List<Place>> _fetchLandmarks() async {
    final data = await SupabaseService.client
        .from('landmarks')
        .select(
          'id, name, description, history, image_url, latitude, longitude, category',
        );

    final out = <Place>[];
    for (final r in (data as List).cast<Map<String, dynamic>>()) {
      final lat = (r['latitude'] as num?)?.toDouble();
      final lng = (r['longitude'] as num?)?.toDouble();
      final id = r['id']?.toString();
      final name = _clean(r['name']);
      if (lat == null || lng == null || id == null || name == null) continue;

      out.add(
        Place(
          slug: id,
          name: name,
          category: placeCategoryFromString(r['category'] as String?),
          position: LatLng(lat, lng),
          description: _clean(r['description']) ?? '',
          history: _clean(r['history']) ?? '',
          imageUrl: _small(_clean(r['image_url'])),
        ),
      );
    }
    return out;
  }

  Future<List<Place>> _fetchRestaurants() async {
    final data = await SupabaseService.client
        .from('restaurants')
        .select(
          'id, name, cuisine, address, hours, phone, image_url, latitude, longitude',
        );

    final out = <Place>[];
    for (final r in (data as List).cast<Map<String, dynamic>>()) {
      final lat = (r['latitude'] as num?)?.toDouble();
      final lng = (r['longitude'] as num?)?.toDouble();
      final id = r['id']?.toString();
      final name = _clean(r['name']);
      if (lat == null || lng == null || id == null || name == null) continue;

      final lines = <String>[
        if (_clean(r['cuisine']) != null) _clean(r['cuisine'])!,
        if (_clean(r['address']) != null) 'Address: ${_clean(r['address'])}',
        if (_clean(r['hours']) != null) 'Hours: ${_clean(r['hours'])}',
        if (_clean(r['phone']) != null) 'Phone: ${_clean(r['phone'])}',
      ];

      out.add(
        Place(
          slug: id,
          name: name,
          category: PlaceCategory.restaurant,
          position: LatLng(lat, lng),
          description: lines.join('\n'),
          imageUrl: _clean(r['image_url']),
          fromDining: true,
        ),
      );
    }
    return out;
  }

  /// Saves each place's image on the device so detail sheets work offline.
  Future<void> _prefetchImages(List<Place> list) async {
    if (kIsWeb) return;
    final cache = DefaultCacheManager();
    for (final p in list) {
      final u = p.imageUrl;
      if (u == null) continue;
      try {
        await cache.getSingleFile(u);
      } catch (_) {}
    }
  }

  void startAutoRefresh() {
    _conn ??= Connectivity().onConnectivityChanged.listen((r) {
      if (!r.contains(ConnectivityResult.none)) refresh();
    });
    _timer ??= Timer.periodic(const Duration(minutes: 10), (_) => refresh());
  }

  void stopAutoRefresh() {
    _conn?.cancel();
    _conn = null;
    _timer?.cancel();
    _timer = null;
  }
}
