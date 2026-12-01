import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/remote/supabase_service.dart';

/// App-wide Riverpod providers that more than one feature needs.
///
/// Feature-specific providers belong in `features/<feature>/controllers/`.

/// SharedPreferences instance. It is loaded in `main()` and injected with
/// `overrideWithValue`, so reading it here is always synchronous.
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('Override in main() with the real prefs'),
);

/// `true` while the device has any network connection.
///
/// Used by the global offline banner and by features that must switch to
/// their offline fallback (chatbot, scan, reviews).
final isOnlineProvider = StreamProvider<bool>((ref) async* {
  final connectivity = Connectivity();
  bool hasNetwork(List<ConnectivityResult> results) =>
      results.any((r) => r != ConnectivityResult.none);

  yield hasNetwork(await connectivity.checkConnectivity());
  yield* connectivity.onConnectivityChanged.map(hasNetwork);
});

/// Keys used in SharedPreferences, kept in one place to avoid typos.
abstract final class PrefKeys {
  static const isGuest = 'is_guest';
  static const language = 'language';
  static const rememberMe = 'remember_me';

  /// The one-time "Turn on notifications?" question was answered.
  static const notificationsAsked = 'notifications_asked';

  /// The user turned notifications on (off until they agree).
  static const notificationsOn = 'notifications_on';
}

/// Everything the router needs to know about who is using the app.
class AppSession {
  const AppSession({
    required this.splashDone,
    required this.isSignedIn,
    required this.isGuest,
  });

  /// S1 finished its sync check and may leave the splash screen.
  final bool splashDone;

  /// A Supabase user is logged in AND passed the Google Authenticator code.
  final bool isSignedIn;

  /// The user tapped "Continue as guest" on S3.
  final bool isGuest;

  /// Can the user see the bottom navigation (signed in OR guest)?
  bool get canEnterApp => isSignedIn || isGuest;

  AppSession copyWith({
    bool? splashDone,
    bool? isSignedIn,
    bool? isGuest,
  }) {
    return AppSession(
      splashDone: splashDone ?? this.splashDone,
      isSignedIn: isSignedIn ?? this.isSignedIn,
      isGuest: isGuest ?? this.isGuest,
    );
  }
}

/// Holds and updates the [AppSession]. The router listens to it and
/// re-runs its redirect whenever the session changes.
///
/// Real sign-in happens in `features/auth/controllers/auth_service.dart`;
/// this only records the result for the router.
class SessionController extends Notifier<AppSession> {
  SharedPreferences get _prefs => ref.read(sharedPreferencesProvider);

  @override
  AppSession build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    var signedIn = SupabaseService.hasVerifiedSession;
    // "Remember this account" was off: end the saved session on app start.
    if (signedIn && !(prefs.getBool(PrefKeys.rememberMe) ?? true)) {
      SupabaseService.signOut();
      signedIn = false;
    }
    return AppSession(
      splashDone: false,
      isSignedIn: signedIn,
      isGuest: prefs.getBool(PrefKeys.isGuest) ?? false,
    );
  }

  /// Called by S1 Splash once the offline-pack / sync check is done.
  void finishSplash() => state = state.copyWith(splashDone: true);

  /// "Continue as guest" on S3. Offline features still work for guests.
  Future<void> continueAsGuest() async {
    await _prefs.setBool(PrefKeys.isGuest, true);
    state = state.copyWith(isGuest: true);
  }

  /// Called after the Authenticator code is accepted (login) or the
  /// profile is saved (sign-up). The router then opens the tabs.
  Future<void> signedIn() async {
    await _prefs.setBool(PrefKeys.isGuest, false);
    state = state.copyWith(isSignedIn: true, isGuest: false);
  }

  /// Logs out (Supabase + guest flag) and sends the user back to S3.
  Future<void> signOut() async {
    await SupabaseService.signOut();
    await _prefs.setBool(PrefKeys.isGuest, false);
    state = state.copyWith(isSignedIn: false, isGuest: false);
  }
}

final sessionProvider = NotifierProvider<SessionController, AppSession>(
  SessionController.new,
);
