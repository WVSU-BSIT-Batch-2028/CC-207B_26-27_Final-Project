import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:foodwise/services/auth_service.dart';
import 'package:foodwise/services/favorites_service.dart';
import 'package:foodwise/services/dietary_preference_service.dart';
import 'package:foodwise/services/student_food_controller.dart';

import 'helpers/fixtures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final requests = <http.Request>[];
  late Future<http.Response> Function(http.Request) respond;
  final user = {
    'id': 'student-1',
    'aud': 'authenticated',
    'role': 'authenticated',
    'email': 'student@example.com',
    'created_at': '2026-01-01T00:00:00Z',
    'app_metadata': <String, dynamic>{},
    'user_metadata': <String, dynamic>{},
  };
  http.Response json(Object value, {int status = 200}) => http.Response(
    jsonEncode(value),
    status,
    headers: {'content-type': 'application/json'},
  );
  Future<http.Response> defaultResponse(http.Request r) async {
    if (r.url.path.endsWith('/token') || r.url.path.endsWith('/signup')) {
      return json({
        'access_token': 'test-access-token',
        'refresh_token': 'test-refresh-token',
        'token_type': 'bearer',
        'expires_in': 3600,
        'user': user,
      });
    }
    if (r.url.path.endsWith('/user')) return json(user);
    if (r.url.path.contains('/rest/v1/')) return json([]);
    return json({});
  }

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    respond = defaultResponse;
    await Supabase.initialize(
      url: 'https://foodwise.test',
      publishableKey: 'test-key',
      httpClient: MockClient((r) async {
        requests.add(r);
        final response = await respond(r);
        return http.Response(
          response.body,
          response.statusCode,
          headers: response.headers,
          request: r,
        );
      }),
      authOptions: const FlutterAuthClientOptions(
        autoRefreshToken: false,
        detectSessionInUri: false,
      ),
    );
  });
  tearDownAll(() async => Supabase.instance.dispose());
  setUp(() async {
    respond = defaultResponse;
    await AuthService.loginStudent(
      email: 'student@example.com',
      password: 'test-password',
    );
    requests.clear();
  });
  test('login trims email and retains password', () async {
    await AuthService.loginStudent(
      email: ' student@example.com ',
      password: ' password ',
    );
    final body = jsonDecode(requests.single.body);
    expect(body['email'], 'student@example.com');
    expect(body['password'], ' password ');
    expect(AuthService.isLoggedIn(), isTrue);
  });
  test(
    'registration trims metadata and excludes blank optional phone',
    () async {
      await AuthService.registerStudent(
        fullName: ' Student ',
        phone: ' ',
        email: ' student@example.com ',
        password: 'password',
      );
      final body = jsonDecode(requests.single.body);
      expect(body['data'], {'full_name': 'Student'});
      expect(body['email'], 'student@example.com');
    },
  );
  test('reset and verification requests use trimmed email', () async {
    await AuthService.sendPasswordReset(' student@example.com ');
    await AuthService.resendVerificationEmail(' student@example.com ');
    expect(
      requests.map((r) => jsonDecode(r.body)['email']),
      everyElement('student@example.com'),
    );
    expect(
      requests.map((r) => r.url.path),
      containsAll(['/auth/v1/recover', '/auth/v1/resend']),
    );
  });
  test('password change reauthenticates before updating', () async {
    await AuthService.changePassword(
      currentPassword: 'old-password',
      newPassword: 'new-password',
    );
    expect(requests.map((r) => r.url.path), [
      '/auth/v1/token',
      '/auth/v1/user',
    ]);
    expect(jsonDecode(requests.first.body)['password'], 'old-password');
    expect(jsonDecode(requests.last.body)['password'], 'new-password');
  });
  test('failed reauthentication never changes password', () async {
    respond = (r) async => json({
      'msg': 'Invalid login credentials',
      'code': 'invalid_credentials',
    }, status: 400);
    await expectLater(
      AuthService.changePassword(
        currentPassword: 'wrong',
        newPassword: 'new-password',
      ),
      throwsA(isA<AuthException>()),
    );
    expect(requests, hasLength(1));
  });
  test(
    'profile updates contain only editable fields and account filter',
    () async {
      respond = (r) async => json({'id': 'student-1', 'full_name': 'Student'});
      await AuthService.updateProfile(
        fullName: ' Student ',
        phone: ' 1234567890 ',
      );
      expect(jsonDecode(requests.single.body), {
        'full_name': 'Student',
        'phone': '1234567890',
      });
      expect(requests.single.url.queryParameters['id'], 'eq.student-1');
    },
  );
  test('invalid profile and avatar input fails before networking', () async {
    await expectLater(
      AuthService.updateProfile(fullName: ' '),
      throwsArgumentError,
    );
    await expectLater(AuthService.updateEmail(' '), throwsArgumentError);
    await expectLater(
      AuthService.uploadProfileAvatar(
        XFile.fromData(Uint8List(1), name: 'bad.gif'),
      ),
      throwsFormatException,
    );
    await expectLater(
      AuthService.uploadProfileAvatar(
        XFile.fromData(Uint8List(0), name: 'empty.png'),
      ),
      throwsFormatException,
    );
    await expectLater(
      AuthService.uploadProfileAvatar(
        XFile.fromData(Uint8List(5 * 1024 * 1024 + 1), name: 'large.jpg'),
      ),
      throwsFormatException,
    );
    expect(requests, isEmpty);
  });
  test('favorites paginate and deduplicate stable IDs', () async {
    var calls = 0;
    respond = (r) async {
      expect(r.url.queryParameters['user_id'], 'eq.student-1');
      return json(
        calls++ == 0
            ? List.generate(200, (i) => {'food_document_id': '$i'})
            : [
                {'food_document_id': '199'},
                {'food_document_id': '200'},
              ],
      );
    };
    expect(await FavoritesService().fetchFavorites(), hasLength(201));
    expect(calls, 2);
  });
  test('favorite save and removal are scoped to current account', () async {
    final service = FavoritesService();
    await service.setFavorite('food-1', true);
    await service.setFavorite('food-1', false);
    expect(jsonDecode(requests.first.body), {
      'user_id': 'student-1',
      'food_document_id': 'food-1',
    });
    expect(requests.last.method, 'DELETE');
    expect(requests.last.url.queryParameters['food_document_id'], 'eq.food-1');
    await expectLater(service.setFavorite(' ', true), throwsArgumentError);
  });
  test(
    'dietary load discards unknown labels and invalid strict settings',
    () async {
      respond = (r) async => json([
        {
          'labels': ['pref_rice', 'avoid_egg', 'unknown', 7],
          'always_exclude_labels': ['avoid_egg', 'pref_rice', 'avoid_dairy'],
        },
      ]);
      final prefs = await DietaryPreferenceService.load();
      expect(prefs.labels, {'pref_rice', 'avoid_egg'});
      expect(prefs.alwaysExcludeLabels, {'avoid_egg'});
    },
  );
  test(
    'dietary save validates conflicts and persists allowed settings',
    () async {
      await expectLater(
        DietaryPreferenceService.save({'diet_vegan', 'diet_vegetarian'}),
        throwsArgumentError,
      );
      expect(requests, isEmpty);
      final prefs = await DietaryPreferenceService.save(
        {'avoid_egg', 'pref_rice', 'unknown'},
        alwaysExcludeLabels: {'avoid_egg', 'pref_rice'},
      );
      expect(prefs.labels, {'avoid_egg', 'pref_rice'});
      expect(jsonDecode(requests.single.body)['always_exclude_labels'], [
        'avoid_egg',
      ]);
    },
  );
  test('signed-out services refuse account mutations', () async {
    final favorites = FavoritesService();
    await AuthService.logout();
    requests.clear();
    expect(AuthService.isLoggedIn(), isFalse);
    expect(await AuthService.getProfile(), isNull);
    await expectLater(favorites.fetchFavorites(), throwsStateError);
    await expectLater(DietaryPreferenceService.load(), throwsStateError);
    await expectLater(
      AuthService.updateProfile(fullName: 'Student'),
      throwsStateError,
    );
    expect(requests, isEmpty);
  });
  test(
    'student controller loads catalog, toggles favorites and disposes',
    () async {
      await http.runWithClient(
        () async {
          final controller = StudentFoodController();
          await controller.foodFuture;
          // Allow the independently started favorites load to complete.
          for (var i = 0; i < 20 && controller.favoritesLoading; i++) {
            await Future<void>.delayed(Duration.zero);
          }
          expect(controller.favoritesReady, isTrue);
          expect(await controller.setFavorite(food(), true), isTrue);
          expect(controller.isFavorite(food()), isTrue);
          expect(await controller.setFavorite(food(), true), isFalse);
          expect(await controller.setFavorite(food(), false), isTrue);
          await controller.setLanguage('fil');
          expect(controller.language, 'fil');
          controller.dispose();
          expect(controller.canChangeFavorite(food()), isFalse);
        },
        () => MockClient(
          (_) async => json({
            'result': [record()],
          }),
        ),
      );
    },
  );
}
