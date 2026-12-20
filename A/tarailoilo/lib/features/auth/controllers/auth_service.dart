import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;

import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../../../app/providers.dart';
import '../../../core/env.dart';
import '../../../data/remote/supabase_service.dart';

/// Account backend used by the auth screens (Supabase Auth + MFA).
///
/// Flows:
/// * Sign up: [signUp] → [startAuthenticator] + [verifyAuthenticator]
///   (scan the QR in Google Authenticator) → [saveProfile].
/// * Log in: [login] (through the `auth-guard` lockout) →
///   [startAuthenticator] + [verifyAuthenticator] (enter the 6-digit code).
///
/// Every error is turned into an [AuthException] with a message that is
/// safe to show on screen.
class AuthException implements Exception {
  AuthException(this.message);
  final String message;
  @override
  String toString() => message;
}

class AuthUser {
  const AuthUser(this.email);
  final String email;
}

/// What the Verify screen needs to set up Google Authenticator.
class TotpSetup {
  const TotpSetup({required this.factorId, required this.qrSvg, required this.secret, required this.uri});

  final String factorId;

  /// QR code as an SVG string (scan it from another device).
  final String qrSvg;

  /// Setup key for typing into Google Authenticator by hand.
  final String secret;

  /// `otpauth://` link that opens Google Authenticator on this phone.
  final String uri;
}

sb.SupabaseClient get _db {
  if (!SupabaseService.isReady) {
    throw AuthException('Accounts need the app to be connected to the server (.env missing).');
  }
  return SupabaseService.client;
}

/// Runs [action] and converts Supabase/network errors to [AuthException].
Future<T> _guard<T>(Future<T> Function() action) async {
  try {
    return await action();
  } on AuthException {
    rethrow;
  } on sb.FunctionException catch (e) {
    final details = e.details;
    final msg = details is Map ? details['error'] : null;
    throw AuthException(msg is String ? msg : 'Something went wrong. Please try again.');
  } on sb.AuthException catch (e) {
    throw AuthException(e.message);
  } on SocketException {
    throw AuthException('No internet connection. Please try again.');
  }
}

/// Email + password login. Goes through the `auth-guard` Edge Function so
/// 5 wrong passwords lock the account for 15 minutes. The Authenticator code
/// is asked next, on the Verify screen.
Future<AuthUser> login({
  required String email,
  required String password,
  required bool remember,
}) =>
    _guard(() async {
      final res = await _db.functions.invoke('auth-guard', body: {'email': email, 'password': password});
      final session = (res.data as Map)['session'] as Map;
      await _db.auth.setSession(session['refresh_token'] as String);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(PrefKeys.rememberMe, remember);
      return AuthUser(email);
    });

/// Creates the account. Needs "Confirm email" turned OFF in Supabase, since
/// accounts are secured with Google Authenticator instead of an emailed code.
Future<AuthUser> signUp({required String email, required String password}) => _guard(() async {
      final res = await _db.auth.signUp(email: email, password: password);
      if (res.session == null) {
        throw AuthException('This email may already have an account. Try logging in instead.');
      }
      return AuthUser(email);
    });

bool _googleReady = false;

/// Signs in (or creates the account) with a Google account. Google gives the
/// app an ID token, and Supabase turns it into a session. Like email logins,
/// the Google Authenticator code is asked next on the Verify screen.
Future<AuthUser> signInWithGoogle() => _guard(() async {
      // TaraIlo is an Android app; the web build can't open Google's account picker.
      if (kIsWeb) {
        throw AuthException('Google sign-in works in the Android app, not in the browser preview.');
      }
      final google = GoogleSignIn.instance;
      if (!_googleReady) {
        try {
          await google.initialize(serverClientId: Env.googleWebClientId);
        } on StateError {
          // Already initialized: the plugin keeps its setup across a hot
          // restart (or an earlier attempt), so this is safe to ignore.
        }
        _googleReady = true;
      }
      if (!google.supportsAuthenticate()) {
        throw AuthException('Google sign-in works in the Android app, not in the browser preview.');
      }
      final GoogleSignInAccount account;
      try {
        account = await google.authenticate();
      } on GoogleSignInException catch (e) {
        // Android also reports setup problems (wrong SHA-1, package name or
        // client ID) as "canceled", so show Google's own reason too.
        final reason = e.description == null ? '' : ' (${e.description})';
        throw AuthException(e.code == GoogleSignInExceptionCode.canceled
            ? 'Google sign-in was canceled$reason.'
            : 'Google sign-in failed$reason. Please try again.');
      }
      final idToken = account.authentication.idToken;
      if (idToken == null) throw AuthException('Google sign-in failed. Please try again.');
      await _db.auth.signInWithIdToken(provider: sb.OAuthProvider.google, idToken: idToken);
      return AuthUser(account.email);
    });

/// Returns setup details if this account still needs Google Authenticator,
/// or `null` if it already has it (then only the 6-digit code is needed).
Future<TotpSetup?> startAuthenticator(String email) => _guard(() async {
      final factors = await _db.auth.mfa.listFactors();
      if (factors.totp.isNotEmpty) return null;
      // A setup that was started but never finished blocks a new one.
      for (final f in factors.all.where((f) => f.status == sb.FactorStatus.unverified)) {
        await _db.auth.mfa.unenroll(f.id);
      }
      final res = await _db.auth.mfa.enroll(issuer: 'TaraIlo', friendlyName: email);
      final totp = res.totp!;
      final svgStart = totp.qrCode.indexOf('<svg');
      return TotpSetup(
        factorId: res.id,
        qrSvg: svgStart >= 0 ? totp.qrCode.substring(svgStart) : totp.qrCode,
        secret: totp.secret,
        uri: totp.uri,
      );
    });

/// Checks a 6-digit Google Authenticator code. Pass the [factorId] from
/// [startAuthenticator] during setup; leave it null at login.
Future<void> verifyAuthenticator(String code, {String? factorId}) => _guard(() async {
      final id = factorId ?? (await _db.auth.mfa.listFactors()).totp.first.id;
      try {
        await _db.auth.mfa.challengeAndVerify(factorId: id, code: code);
      } on sb.AuthException {
        throw AuthException('That code is incorrect or expired. Enter the newest code from Google Authenticator.');
      }
    });

/// The signed-in user's `profiles` row (null if not signed in).
Future<Map<String, dynamic>?> loadProfile() => _guard(() async {
      final uid = _db.auth.currentUser?.id;
      if (uid == null) return null;
      return await _db.from('profiles').select().eq('id', uid).maybeSingle();
    });

/// Permanently deletes the signed-in account and its saved data
/// (`delete-account` Edge Function), then signs out on this phone.
Future<void> deleteAccount() => _guard(() async {
      await _db.functions.invoke('delete-account');
      // The user no longer exists on the server, so only clear this phone.
      await _db.auth.signOut(scope: sb.SignOutScope.local);
    });

/// Saves the sign-up / Edit Profile form to `profiles`, uploading the
/// custom photo (if any) to the `avatars` bucket first.
Future<bool> saveProfile(Map<String, String> profile) => _guard(() async {
      final uid = _db.auth.currentUser?.id;
      if (uid == null) throw AuthException('Your session ended. Please log in again.');

      String? avatarUrl;
      final path = profile['avatarPath'];
      if (path != null && path.isNotEmpty) {
        final objectPath = '$uid/avatar.jpg';
        await _db.storage
            .from('avatars')
            .upload(objectPath, File(path), fileOptions: const sb.FileOptions(upsert: true));
        avatarUrl = _db.storage.from('avatars').getPublicUrl(objectPath);
      }

      await _db.from('profiles').update({
        'first_name': profile['firstName']?.trim(),
        'last_name': profile['lastName']?.trim(),
        'age': int.tryParse(profile['age'] ?? ''),
        'gender': profile['gender'],
        'nationality': profile['nationality']?.trim(),
        'contact_number': profile['phone']?.trim(),
        'avatar': profile['avatar'],
        'avatar_url': ?avatarUrl, // only when a new photo was uploaded
      }).eq('id', uid);
      return true;
    });
