import 'package:flutter_test/flutter_test.dart';
import 'package:littlesteps/models/auth_user.dart';
import 'package:littlesteps/models/weather.dart';
import 'package:littlesteps/services/auth_service.dart';
import 'package:littlesteps/services/auth_session_state.dart';
import 'package:littlesteps/services/local_cache.dart';
import 'package:littlesteps/services/local_persistence.dart';

class _StubAuthService implements AuthService {
  @override
  Future<AuthUser> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async => AuthUser(id: 'u1', email: email, idToken: 'tok');

  @override
  Future<AuthUser> signUpWithEmailAndPassword({
    required String email,
    required String password,
  }) async => AuthUser(id: 'u1', email: email, idToken: 'tok');

  @override
  Future<AuthUser> refreshToken(String refreshToken) async =>
      const AuthUser(id: 'u1', email: 'a@b.com', idToken: 'tok2');

  @override
  Future<void> sendPasswordResetEmail(String email) async {}

  @override
  Future<void> signOut() async {}
}

void main() {
  group('KeyValuePersistence', () {
    test(
      'persists and hydrates LocalDataCache and weather city preference',
      () async {
        final persistence = MemoryKeyValuePersistence();

        final cache1 = LocalDataCache(persistence: persistence);
        cache1.set('/api/v1/catalog/activities', [
          {'id': 'a1', 'title': 'Peekaboo'},
        ]);
        await Future<void>.delayed(Duration.zero);

        final cache2 = LocalDataCache(persistence: persistence);
        await cache2.hydrate();
        expect(cache2.has('/api/v1/catalog/activities'), isTrue);

        final session1 = AuthSessionState(
          authService: _StubAuthService(),
          preferences: persistence,
        );
        session1.setWeatherLocation(WeatherLocation.byName('Cebu City'));
        await Future<void>.delayed(Duration.zero);

        final session2 = AuthSessionState(
          authService: _StubAuthService(),
          preferences: persistence,
        );
        await session2.hydratePreferences();
        expect(session2.weatherLocation?.name, 'Cebu City');
      },
    );
  });
}
