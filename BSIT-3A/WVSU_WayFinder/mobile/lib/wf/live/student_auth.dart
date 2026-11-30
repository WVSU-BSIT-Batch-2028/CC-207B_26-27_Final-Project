import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/config.dart';

class StudentAuth extends ChangeNotifier {
  StudentAuth(this.client) {
    _subscription = client.auth.onAuthStateChange.listen(
      (change) => unawaited(_accept(change.session?.user)),
      onError: (Object _) => _showError('Google sign-in couldn’t be completed. Try again.'),
    );
    unawaited(_accept(client.auth.currentUser));
  }

  static const nativeCallback = 'ph.edu.wvsu.wayfinder://login-callback/';
  final SupabaseClient client;
  late final StreamSubscription<AuthState> _subscription;
  String? email, error;
  bool pending = false, _disposed = false;

  static Future<StudentAuth?> open(AppConfig config) async {
    if (!config.isLive || config.supabasePublishableKey.startsWith('sb_secret_')) return null;
    if (!kIsWeb && ![TargetPlatform.android, TargetPlatform.iOS].contains(defaultTargetPlatform)) return null;
    final instance = await Supabase.initialize(
      url: config.supabaseUrl,
      publishableKey: config.supabasePublishableKey,
      authOptions: const FlutterAuthClientOptions(authFlowType: AuthFlowType.pkce),
      debug: false,
    );
    return StudentAuth(instance.client);
  }

  static String? campusEmail(User? user) {
    final address = user?.email;
    if (address == null || user?.emailConfirmedAt == null || user?.appMetadata['provider'] != 'google') return null;
    return RegExp(r'^[^@]+@wvsu\.edu\.ph$', caseSensitive: false).hasMatch(address) ? address : null;
  }

  Future<void> _accept(User? user) async {
    if (_disposed) return;
    email = campusEmail(user);
    if (user?.appMetadata['provider'] == 'google' && email == null) {
      _showError('Sign in with your @wvsu.edu.ph Google account.');
      try {
        await client.auth.signOut(scope: SignOutScope.local);
      } on Exception { /* The account remains unsigned in WayFinder. */ }
    } else {
      if (email != null) error = null;
      notifyListeners();
    }
  }

  void _showError(String message) {
    if (_disposed) return;
    error = message;
    notifyListeners();
  }

  Future<void> signIn() async {
    if (pending) return;
    pending = true;
    error = null;
    notifyListeners();
    try {
      final opened = await client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: kIsWeb ? '${Uri.base.origin}/' : nativeCallback,
        authScreenLaunchMode: kIsWeb ? LaunchMode.platformDefault : LaunchMode.externalApplication,
        queryParams: const {'hd': 'wvsu.edu.ph', 'prompt': 'select_account'},
      );
      if (!opened) _showError('Couldn’t open Google sign-in. Try again.');
    } on Exception {
      _showError('Couldn’t start Google sign-in. Try again.');
    } finally {
      pending = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<bool> signOut() async {
    error = null;
    try {
      await client.auth.signOut(scope: SignOutScope.local);
      return true;
    } on Exception {
      _showError('Couldn’t sign out. Try again.');
      return false;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_subscription.cancel());
    super.dispose();
  }
}
