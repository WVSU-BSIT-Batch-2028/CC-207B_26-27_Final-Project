import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meditech/models/signed_in_account.dart';
import 'package:meditech/providers/session_providers.dart';
import 'package:meditech/services/auth_service.dart';
import 'package:meditech/utils/app_failure.dart';
import 'package:mocktail/mocktail.dart';

String _jwtWithClaims(Map<String, dynamic> claims) {
  final header = base64Url.encode(utf8.encode('{"alg":"none","typ":"JWT"}'));
  final payload = base64Url.encode(utf8.encode(jsonEncode(claims)));
  return '$header.$payload.';
}

class MockAuthService extends Mock implements AuthService {}

void main() {
  
  test('a lockout does not sign anyone in', () async {
    final fake = MockAuthService();
    when(
      () => fake.signIn(
        identifier: any(named: 'identifier'),
        password: any(named: 'password'),
        app: any(named: 'app'),
      ),
    ).thenThrow(
      const AppFailure('Too many wrong passwords. Try again in 15 minutes.'),
    );

    final container = ProviderContainer(
      overrides: [authServiceProvider.overrideWithValue(fake)],
    );
    addTearDown(container.dispose);

    expect(
      () => container.read(sessionProvider.notifier).signIn(
            identifier: 'demo_pharma',
            password: 'wrong',
            app: 'pharmacy',
          ),
      throwsA(
        isA<AppFailure>().having(
          (error) => error.message,
          'message',
          'Too many wrong passwords. Try again in 15 minutes.',
        ),
      ),
    );
    expect(container.read(sessionProvider), isNull);
  });

  test('access token JWT restores signed-in account claims', () {
    final token = _jwtWithClaims({
      'app_account_type': 'pharmacy',
      'app_state': 'active',
      'app_role': 'owner',
      'must_change_password': true,
    });

    final account = signedInAccountFromAccessToken(token);

    expect(account?.accountType, 'pharmacy');
    expect(account?.role, 'owner');
    expect(account?.mustChangePassword, isTrue);
  });

  test('invalid access token does not restore a session', () {
    expect(signedInAccountFromAccessToken(null), isNull);
    expect(signedInAccountFromAccessToken('not-a-jwt'), isNull);
  });

  test('passwordWasChanged clears mustChangePassword', () {
    final container = ProviderContainer(
      overrides: [authServiceProvider.overrideWithValue(MockAuthService())],
    );
    addTearDown(container.dispose);

    container
        .read(sessionProvider.notifier)
        .setSignedIn(
          const SignedInAccount(
            accountType: 'staff',
            state: 'active',
            mustChangePassword: true,
          ),
        );
    container.read(sessionProvider.notifier).passwordWasChanged();

    expect(container.read(sessionProvider)?.mustChangePassword, isFalse);
  });

  test('restoreSessionIfNeeded skips when session is already set', () {
    var called = false;
    restoreSessionIfNeeded(
      currentSession: const SignedInAccount(
        accountType: 'customer',
        state: 'active',
      ),
      setSignedIn: (_) => called = true,
    );
    expect(called, isFalse);
  });
}
