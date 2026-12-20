import 'dart:async';
import 'dart:convert';

import 'local_persistence.dart';

/// Cache for child profiles, plans, saved books, and public catalogs.
///
/// Optionally persists non-sensitive cache entries through [KeyValuePersistence]
/// so offline catalogs and scheduled plans remain available across app restarts.
class LocalDataCache {
  /// Creates a [LocalDataCache] with optional [initialCache] and [persistence].
  LocalDataCache({Map<String, dynamic>? initialCache, this.persistence})
    : _store = initialCache != null
          ? Map<String, dynamic>.from(initialCache)
          : <String, dynamic>{};

  static const String _storageKey = 'local_data_cache';

  final Map<String, dynamic> _store;

  /// Optional persistence store backing offline cache across restarts.
  final KeyValuePersistence? persistence;

  // Endpoint prefixes permitted for local offline caching (excludes journal notes).
  static const List<String> _permittedPrefixes = [
    '/api/v1/children',
    '/api/v1/catalog/activities',
    '/api/v1/catalog/milestones',
    '/api/v1/catalog/rhymes',
    '/api/v1/catalog/books',
  ];

  /// Loads previously persisted cache entries into memory.
  Future<void> hydrate() async {
    final store = persistence;
    if (store == null) return;
    final stored = await store.readJson(_storageKey);
    if (stored == null) return;
    for (final entry in stored.entries) {
      final basePath = entry.key.split('?').first;
      if (isCacheablePath(basePath)) {
        _store.putIfAbsent(entry.key, () => entry.value);
      }
    }
  }

  void _persistSnapshot() {
    final store = persistence;
    if (store == null) return;
    final copy = Map<String, dynamic>.from(_store);
    unawaited(store.writeJson(_storageKey, copy));
  }

  /// Returns whether [path] is permitted for local offline caching.
  bool isCacheablePath(String path) {
    if (path.contains('/plans')) return true;
    if (RegExp(r'^/api/v1/children/[^/]+/books$').hasMatch(path)) {
      return true;
    }
    for (final prefix in _permittedPrefixes) {
      if (path == prefix || path.startsWith('$prefix?')) return true;
    }
    return false;
  }

  /// Generates a normalized cache key from [path] and optional [queryParams].
  String generateKey(String path, [Map<String, String>? queryParams]) {
    if (queryParams == null || queryParams.isEmpty) return path;
    final sortedKeys = queryParams.keys.toList()..sort();
    final query = sortedKeys.map((k) => '$k=${queryParams[k]}').join('&');
    return '$path?$query';
  }

  /// Retrieves a defensive copy of cached data for [key], or `null` if absent.
  dynamic get(String key) {
    final raw = _store[key];
    if (raw == null) return null;
    return jsonDecode(jsonEncode(raw));
  }

  /// Stores [data] under [key] when its endpoint path passes [isCacheablePath].
  void set(String key, dynamic data) {
    final basePath = key.split('?').first;
    if (!isCacheablePath(basePath)) return;
    _store[key] = jsonDecode(jsonEncode(data));
    _persistSnapshot();
  }

  /// Returns whether cached data exists for [key].
  bool has(String key) => _store.containsKey(key);

  /// Removes any cached entry associated with [key].
  void remove(String key) {
    _store.remove(key);
    _persistSnapshot();
  }

  /// Clears all cached entries across the application.
  void clear() {
    _store.clear();
    final store = persistence;
    if (store != null) {
      unawaited(store.deleteKey(_storageKey));
    }
  }

  /// Clears cached child profiles and plans while keeping public catalog items.
  void clearChildData() {
    _store.removeWhere(
      (key, _) => key.contains('/children') || key.contains('/plans'),
    );
    _persistSnapshot();
  }

  /// Number of currently cached dataset entries.
  int get entryCount => _store.length;
}
