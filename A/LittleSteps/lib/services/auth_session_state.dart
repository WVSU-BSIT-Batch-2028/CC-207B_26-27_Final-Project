import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/auth_user.dart';
import '../models/child.dart';
import '../models/weather.dart';
import 'auth_service.dart';
import 'local_persistence.dart';

/// Manages the authentication session, preferences, and active child profile.
///
/// Keeps auth credentials in memory without plaintext disk storage while
/// optionally persisting non-sensitive preferences such as the selected
/// weather city via [KeyValuePersistence].
class AuthSessionState extends ChangeNotifier {
  /// Creates an [AuthSessionState] with the provided [authService], optional
  /// [onClearCache], and optional [preferences] store.
  AuthSessionState({
    required this.authService,
    this.onClearCache,
    this.preferences,
  });

  static const String _prefsKey = 'caregiver_preferences';

  /// The underlying authentication service.
  final AuthService authService;

  /// Optional callback invoked on sign-out or session expiry to clear local caches.
  final VoidCallback? onClearCache;

  /// Optional persistence store for non-sensitive caregiver preferences.
  final KeyValuePersistence? preferences;

  AuthUser? _currentUser;
  Child? _activeChild;
  String? _unsavedDraft;
  WeatherLocation? _weatherLocation = WeatherLocation.iloiloCity;
  Future<String?>? _refreshInFlight;
  final Map<String, Set<String>> _todayPlannedActivityIds =
      <String, Set<String>>{};
  final Set<String> _loadedTodayPlanKeys = <String>{};

  String _todayPlanKey(String childId, String date) => '$childId|$date';

  /// Returns an unmodifiable set of activity IDs scheduled for [childId] on [date].
  Set<String> todayPlannedActivityIds(String childId, String date) {
    final ids = _todayPlannedActivityIds[_todayPlanKey(childId, date)];
    return ids == null ? const <String>{} : Set.unmodifiable(ids);
  }

  /// Whether [activityId] is already scheduled for [childId] on [date].
  bool isActivityPlannedToday(String childId, String activityId, String date) {
    final ids = _todayPlannedActivityIds[_todayPlanKey(childId, date)];
    return ids != null && ids.contains(activityId);
  }

  /// Whether today's plan IDs for [childId] on [date] have been hydrated.
  bool hasLoadedTodayPlans(String childId, String date) {
    return _loadedTodayPlanKeys.contains(_todayPlanKey(childId, date));
  }

  /// Replaces the tracked scheduled activity IDs for [childId] on [date].
  void setTodayPlannedActivityIds(
    String childId,
    String date,
    Iterable<String> activityIds,
  ) {
    final key = _todayPlanKey(childId, date);
    final next = Set<String>.from(activityIds);
    final previous = _todayPlannedActivityIds[key];
    final wasLoaded = _loadedTodayPlanKeys.contains(key);
    _loadedTodayPlanKeys.add(key);
    if (wasLoaded && previous != null && setEquals(previous, next)) {
      return;
    }
    _todayPlannedActivityIds[key] = next;
    notifyListeners();
  }

  /// Records [activityId] as scheduled for [childId] on [date].
  void markActivityPlannedToday(
    String childId,
    String date,
    String activityId,
  ) {
    final key = _todayPlanKey(childId, date);
    final ids = _todayPlannedActivityIds.putIfAbsent(key, () => <String>{});
    _loadedTodayPlanKeys.add(key);
    if (ids.add(activityId)) {
      notifyListeners();
    }
  }

  /// Removes [activityId] from the tracked schedule for [childId] on [date].
  void unmarkActivityPlannedToday(
    String childId,
    String date,
    String activityId,
  ) {
    final key = _todayPlanKey(childId, date);
    final ids = _todayPlannedActivityIds[key];
    if (ids != null && ids.remove(activityId)) {
      notifyListeners();
    }
  }

  /// Currently signed-in caregiver user, or `null` if unauthenticated.
  AuthUser? get currentUser => _currentUser;

  /// Whether a caregiver is currently signed in.
  bool get isAuthenticated => _currentUser != null;

  /// Currently selected active child profile, or `null` if none selected.
  Child? get activeChild => _activeChild;

  /// Any unsaved draft text preserved across session expirations.
  String? get unsavedDraft => _unsavedDraft;

  /// Selected Philippine city for optional Open-Meteo play-weather hints,
  /// or `null` when weather hints are turned off.
  WeatherLocation? get weatherLocation => _weatherLocation;

  /// Active ID token for API authorization.
  String? get idToken => _currentUser?.idToken;

  /// Restores persisted non-sensitive preferences such as the weather city.
  Future<void> hydratePreferences() async {
    final prefs = preferences;
    if (prefs == null) return;
    final stored = await prefs.readJson(_prefsKey);
    if (stored == null || !stored.containsKey('weatherCity')) return;
    final rawCity = stored['weatherCity'] as String?;
    final nextLocation = rawCity == null
        ? null
        : WeatherLocation.byName(rawCity);
    if (_weatherLocation != nextLocation) {
      _weatherLocation = nextLocation;
      notifyListeners();
    }
  }

  /// Updates the city used for optional play-weather hints.
  ///
  /// Pass `null` to disable weather hints across the app.
  void setWeatherLocation(WeatherLocation? location) {
    if (_weatherLocation == location) return;
    _weatherLocation = location;
    final prefs = preferences;
    if (prefs != null) {
      unawaited(prefs.writeJson(_prefsKey, {'weatherCity': location?.name}));
    }
    notifyListeners();
  }

  /// Updates or preserves an unsaved draft before signing out or upon expiry.
  void setUnsavedDraft(String? draft) {
    _unsavedDraft = draft;
    notifyListeners();
  }

  /// Clears any preserved unsaved draft.
  void clearUnsavedDraft() {
    _unsavedDraft = null;
    notifyListeners();
  }

  /// Sets the currently active child profile.
  void setActiveChild(Child? child) {
    _activeChild = child;
    notifyListeners();
  }

  /// Signs in a caregiver using [email] and [password].
  Future<void> signIn({required String email, required String password}) async {
    final user = await authService.signInWithEmailAndPassword(
      email: email,
      password: password,
    );
    _currentUser = user;
    notifyListeners();
  }

  /// Creates a new caregiver account with [email] and [password].
  Future<void> createAccount({
    required String email,
    required String password,
  }) async {
    final user = await authService.signUpWithEmailAndPassword(
      email: email,
      password: password,
    );
    _currentUser = user;
    notifyListeners();
  }

  /// Refreshes the active ID token using the saved refresh token.
  Future<String?> refreshToken() {
    final existing = _refreshInFlight;
    if (existing != null) {
      return existing;
    }
    final future = _performRefreshToken();
    _refreshInFlight = future;
    return future;
  }

  Future<String?> _performRefreshToken() async {
    final token = _currentUser?.refreshToken;
    if (token == null || token.isEmpty) {
      _refreshInFlight = null;
      return null;
    }

    try {
      final refreshed = await authService.refreshToken(token);
      _currentUser = _currentUser?.copyWith(
        idToken: refreshed.idToken,
        refreshToken: refreshed.refreshToken ?? token,
        expiresAt: refreshed.expiresAt,
      );
      notifyListeners();
      return _currentUser?.idToken;
    } catch (_) {
      return null;
    } finally {
      _refreshInFlight = null;
    }
  }

  /// Handles unrecoverable session expiry: signs out and clears child data
  /// while preserving any unsaved drafts.
  void handleSessionExpired() {
    _currentUser = null;
    _activeChild = null;
    _todayPlannedActivityIds.clear();
    _loadedTodayPlanKeys.clear();
    onClearCache?.call();
    notifyListeners();
  }

  /// Sends a password reset link to [email].
  Future<void> sendPasswordResetEmail(String email) {
    return authService.sendPasswordResetEmail(email);
  }

  /// Signs out the caregiver and clears all cached child data.
  Future<void> signOut() async {
    try {
      await authService.signOut();
    } finally {
      _currentUser = null;
      _activeChild = null;
      _unsavedDraft = null;
      _todayPlannedActivityIds.clear();
      _loadedTodayPlanKeys.clear();
      onClearCache?.call();
      notifyListeners();
    }
  }
}
