import 'dart:async';
import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'content.dart';
import 'iloilo_places.dart';
import 'places_repository.dart';
import 'remote/supabase_service.dart';

class ContentRepository extends ChangeNotifier {
  ContentRepository._() {
    PlacesRepository.instance.addListener(notifyListeners);
  }
  static final ContentRepository instance = ContentRepository._();

  static const _dishesKey = 'content_dishes_cache_v1';

  List<Map<String, dynamic>> _dishRows = const [];
  bool _started = false;
  bool syncing = false;
  StreamSubscription<List<ConnectivityResult>>? _conn;
  Timer? _timer;

  bool get loading => syncing || PlacesRepository.instance.syncing;

  List<ContentItem> get landmarks => [
    for (final p in PlacesRepository.instance.places)
      if (!p.fromDining) _fromPlace(p),
  ];

  List<ContentItem> get foods => _dishRows.map(_fromDish).toList();

  List<HeroSlide> get heroSlides => [
    for (final l in landmarks)
      if (l.image.isNotEmpty) HeroSlide(image: l.image, name: l.name),
  ];

  List<ContentItem> get discoveryItems => [...landmarks, ...foods];

  /// Home search over landmarks and dishes (events have their own search in the Events tab).
  List<ContentItem> search(String q) {
    final s = q.trim().toLowerCase();
    if (s.isEmpty) return [];
    return discoveryItems
        .where(
          (i) =>
              [i.name, i.short, ...i.tags].join(' ').toLowerCase().contains(s),
        )
        .toList();
  }

  Future<void> start() async {
    if (_started) return;
    _started = true;
    await Future.wait([
      PlacesRepository.instance.loadCached(),
      _loadCachedDishes(),
    ]);
    notifyListeners();
    unawaited(refreshAll());

    _conn ??= Connectivity().onConnectivityChanged.listen((r) {
      if (!r.contains(ConnectivityResult.none)) refreshAll();
    });
    _timer ??= Timer.periodic(const Duration(minutes: 10), (_) => refreshAll());
  }

  Future<void> refreshAll() async {
    await Future.wait([PlacesRepository.instance.refresh(), _refreshDishes()]);
  }

  Future<void> _loadCachedDishes() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_dishesKey);
      if (raw != null) {
        _dishRows = (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
      }
    } catch (_) {}
  }

  Future<void> _refreshDishes() async {
    if (syncing || !SupabaseService.isReady) return;
    syncing = true;
    notifyListeners();
    try {
      final data = await SupabaseService.client
          .from('dishes')
          .select(
            'id, name, tagline, description, origin, ingredients, image_url',
          )
          .order('name');
      _dishRows = (data as List).cast<Map<String, dynamic>>();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_dishesKey, jsonEncode(_dishRows));
      unawaited(_prefetch(foods));
    } catch (e) {
      debugPrint('Dishes refresh failed: $e'); // saved copy stays
    } finally {
      syncing = false;
      notifyListeners();
    }
  }

  Future<void> _prefetch(List<ContentItem> items) async {
    if (kIsWeb) return;
    final cache = DefaultCacheManager();
    for (final i in items) {
      if (!i.image.startsWith('http')) continue;
      try {
        await cache.getSingleFile(i.image);
      } catch (_) {}
    }
  }

  // ── Mapping rows -> the ContentItem the Home widgets already use ──
  static String _s(dynamic v) => (v as String?)?.trim() ?? '';

  static List<String> _paragraphs(String text) => text
      .split(RegExp(r'\n+'))
      .map((p) => p.trim())
      .where((p) => p.isNotEmpty)
      .toList();

  /// Contentful images: a smaller version keeps offline storage small.
  static String _small(String url) =>
      (url.contains('ctfassets.net') && !url.contains('?'))
      ? '$url?w=900'
      : url;

  /// Old local asset with the same slug, used until the database row has an image.
  static String _fallbackImage(String slug, ContentType type) {
    final list = type == ContentType.landmark ? kLandmarks : kFoods;
    for (final i in list) {
      if (i.slug == slug) return i.image;
    }
    return '';
  }

  static ContentItem _fromPlace(Place p) {
    final img = (p.imageUrl ?? '').isNotEmpty
        ? p.imageUrl!
        : _fallbackImage(p.slug, ContentType.landmark);
    return ContentItem(
      id: p.slug,
      type: ContentType.landmark,
      slug: p.slug,
      image: img,
      name: p.name,
      short: p.description,
      category: p.category.label,
      tags: [p.category.label],
      history: _paragraphs(p.history),
    );
  }

  static ContentItem _fromDish(Map<String, dynamic> r) {
    final id = r['id'].toString();
    final tagline = _s(r['tagline']);
    final url = _s(r['image_url']);
    return ContentItem(
      id: id,
      type: ContentType.food,
      slug: id,
      image: url.isNotEmpty
          ? _small(url)
          : _fallbackImage(id, ContentType.food),
      name: _s(r['name']),
      short: tagline.isNotEmpty ? tagline : _s(r['description']),
      title: tagline.isEmpty ? null : tagline,
      tags: [
        for (final i in (r['ingredients'] as List? ?? const [])) i.toString(),
      ],
      history: _paragraphs(_s(r['origin'])),
    );
  }
}
