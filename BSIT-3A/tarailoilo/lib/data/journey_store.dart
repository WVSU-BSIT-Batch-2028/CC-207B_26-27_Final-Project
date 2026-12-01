import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'iloilo_places.dart';
import 'remote/supabase_service.dart';

class JourneyPlace {
  const JourneyPlace({
    required this.slug,
    required this.name,
    required this.category,
    required this.at,
    required this.position,
  });

  final String slug;
  final String name;
  final PlaceCategory category;
  final DateTime at;
  final LatLng position;

  Map<String, dynamic> toJson() => {
    'slug': slug,
    'name': name,
    'cat': category.name,
    'at': at.toIso8601String(),
    'lat': position.latitude,
    'lng': position.longitude,
  };

  factory JourneyPlace.fromJson(Map<String, dynamic> j) => JourneyPlace(
    slug: j['slug'] as String,
    name: j['name'] as String,
    category: PlaceCategory.values.firstWhere(
      (c) => c.name == j['cat'],
      orElse: () => PlaceCategory.other,
    ),
    at: DateTime.parse(j['at'] as String),
    position: LatLng(
      (j['lat'] as num).toDouble(),
      (j['lng'] as num).toDouble(),
    ),
  );
}

class Journey {
  Journey({
    required this.id,
    required this.startedAt,
    this.endedAt,
    DateTime? touched,
    List<LatLng>? points,
    List<JourneyPlace>? places,
  }) : touched = touched ?? startedAt,
       points = points ?? <LatLng>[],
       places = places ?? <JourneyPlace>[];

  static const _distance = Distance();

  final String id;
  final DateTime startedAt;
  DateTime? endedAt;

  DateTime touched;
  final List<LatLng> points;
  final List<JourneyPlace> places;

  /// Hides empty journeys (opened the map but never moved).
  bool get isMeaningful => points.length >= 2 || places.isNotEmpty;

  double get distanceMeters {
    var total = 0.0;
    for (var i = 1; i < points.length; i++) {
      total += _distance.as(LengthUnit.Meter, points[i - 1], points[i]);
    }
    return total;
  }

  Duration get duration => (endedAt ?? touched).difference(startedAt);

  static double _r(double v) => double.parse(v.toStringAsFixed(5));

  Map<String, dynamic> toJson({int maxPoints = 4000}) {
    // Very long trips are thinned out so the saved data stays small.
    final step = points.length > maxPoints
        ? (points.length / maxPoints).ceil()
        : 1;
    final flat = <double>[];
    for (var i = 0; i < points.length; i += step) {
      flat
        ..add(_r(points[i].latitude))
        ..add(_r(points[i].longitude));
    }
    if (points.isNotEmpty && (points.length - 1) % step != 0) {
      flat
        ..add(_r(points.last.latitude))
        ..add(_r(points.last.longitude));
    }
    return {
      'id': id,
      'start': startedAt.toIso8601String(),
      'end': endedAt?.toIso8601String(),
      'touched': touched.toIso8601String(),
      'pts': flat,
      'places': [for (final p in places) p.toJson()],
    };
  }

  factory Journey.fromJson(Map<String, dynamic> j) {
    final start = DateTime.parse(j['start'] as String);
    final touched = DateTime.tryParse((j['touched'] as String?) ?? '') ?? start;
    final flat = (j['pts'] as List? ?? const [])
        .map((e) => (e as num).toDouble())
        .toList();
    return Journey(
      id: j['id'] as String,
      startedAt: start,
      endedAt: DateTime.tryParse((j['end'] as String?) ?? '') ?? touched,
      touched: touched,
      points: [
        for (var i = 0; i + 1 < flat.length; i += 2)
          LatLng(flat[i], flat[i + 1]),
      ],
      places: [
        for (final p in (j['places'] as List? ?? const []))
          JourneyPlace.fromJson(p as Map<String, dynamic>),
      ],
    );
  }
}

/// My Journey trips. Saved on the phone per account, and also in the
/// Supabase `journeys` table so they follow the account to any phone.
class JourneyStore extends ChangeNotifier {
  JourneyStore._();
  static final JourneyStore instance = JourneyStore._();

  static const _maxJourneys = 30;

  static String get _uid => SupabaseService.currentUser?.id ?? 'device';
  String get _key => 'journeys_v1:$_uid';

  final List<Journey> _items = []; // oldest first
  String? _loadedFor; // account whose journeys are in _items

  /// Newest first, without empty journeys.
  List<Journey> get journeys => [
    for (final j in _items.reversed)
      if (j.isMeaningful) j,
  ];

  Journey? byId(String id) {
    for (final j in _items) {
      if (j.id == id) return j;
    }
    return null;
  }

  Future<void> load() async {
    // Reload when another account signs in, so accounts never see each other's trips.
    if (_loadedFor == _uid) return;
    _loadedFor = _uid;
    _items.clear();
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw != null) {
        final saved = (jsonDecode(raw) as List)
            .map((e) => Journey.fromJson(e as Map<String, dynamic>))
            .toList();
        final have = _items.map((j) => j.id).toSet();
        _items.insertAll(0, saved.where((j) => !have.contains(j.id)));
      }
    } catch (_) {
      // unreadable saved data: start fresh
    }
    notifyListeners();
    await _pullFromAccount();
  }

  /// Adds trips this account saved on other phones (Supabase `journeys`).
  Future<void> _pullFromAccount() async {
    if (SupabaseService.currentUser == null) return;
    try {
      final rows = await SupabaseService.client.from('journeys').select('data');
      final have = {for (final j in _items) j.id};
      final fromAccount = [
        for (final r in rows) Journey.fromJson(r['data'] as Map<String, dynamic>),
      ].where((j) => !have.contains(j.id)).toList();
      if (fromAccount.isEmpty) return;
      _items
        ..addAll(fromAccount)
        ..sort((a, b) => a.startedAt.compareTo(b.startedAt));
      notifyListeners();
      await _persist();
    } catch (_) {
      // Offline: the phone's copy is still shown.
    }
  }

  void upsert(Journey j, {bool persist = false}) {
    j.touched = DateTime.now();
    final i = _items.indexWhere((x) => x.id == j.id);
    if (i == -1) {
      _items.add(j);
    } else {
      _items[i] = j;
    }
    notifyListeners();
    if (persist) {
      _persist();
      _pushToAccount(j);
    }
  }

  Future<void> remove(String id) async {
    _items.removeWhere((j) => j.id == id);
    notifyListeners();
    await _persist();
    if (SupabaseService.currentUser == null) return;
    try {
      await SupabaseService.client.from('journeys').delete().eq('id', id);
    } catch (_) {}
  }

  /// Saves one trip to the account.
  // shortcut: a save that fails offline is retried only when the trip is saved
  // again; add an outbox table if trips must sync after a long offline period.
  Future<void> _pushToAccount(Journey j) async {
    if (SupabaseService.currentUser == null || !j.isMeaningful) return;
    try {
      await SupabaseService.client
          .from('journeys')
          .upsert({'id': j.id, 'data': j.toJson()}, onConflict: 'user_id,id');
    } catch (_) {}
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final keep = _items.where((j) => j.isMeaningful).toList();
      final trimmed = keep.length > _maxJourneys
          ? keep.sublist(keep.length - _maxJourneys)
          : keep;
      await prefs.setString(
        _key,
        jsonEncode([for (final j in trimmed) j.toJson()]),
      );
    } catch (_) {}
  }
}
