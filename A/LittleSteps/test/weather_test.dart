import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:littlesteps/models/auth_user.dart';
import 'package:littlesteps/models/weather.dart';
import 'package:littlesteps/screens/account/settings_screen.dart';
import 'package:littlesteps/screens/ai/ai_suggestions_screen.dart';
import 'package:littlesteps/screens/ai/widgets/ai_idea_form_card.dart';
import 'package:littlesteps/screens/today/today_screen.dart';
import 'package:littlesteps/services/ai_service.dart';
import 'package:littlesteps/services/api_client.dart';
import 'package:littlesteps/services/auth_service.dart';
import 'package:littlesteps/services/auth_session_state.dart';
import 'package:littlesteps/services/catalog_service.dart';
import 'package:littlesteps/services/plan_service.dart';
import 'package:littlesteps/theme/app_theme.dart';
import 'package:littlesteps/utils/domain_labels.dart';
import 'package:littlesteps/widgets/auth_scope.dart';

class _NoopAuthService implements AuthService {
  @override
  Future<AuthUser> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) => throw UnimplementedError();

  @override
  Future<AuthUser> signUpWithEmailAndPassword({
    required String email,
    required String password,
  }) => throw UnimplementedError();

  @override
  Future<AuthUser> refreshToken(String refreshToken) =>
      throw UnimplementedError();

  @override
  Future<void> sendPasswordResetEmail(String email) async {}

  @override
  Future<void> signOut() async {}
}

class _CapturingCatalogService extends CatalogService {
  _CapturingCatalogService({required this.hint})
    : super(apiClient: ApiClient());

  final WeatherHint hint;
  double? lastLatitude;
  double? lastLongitude;
  int callCount = 0;

  @override
  Future<WeatherHint> getWeather({
    double latitude = 10.72,
    double longitude = 122.56,
  }) async {
    callCount++;
    lastLatitude = latitude;
    lastLongitude = longitude;
    return hint;
  }
}

void main() {
  group('WeatherLocation and WeatherHint', () {
    test('resolves Philippine cities case-insensitively', () {
      expect(WeatherLocation.philippinesCities.length, 5);
      expect(
        WeatherLocation.byName('manila'),
        const WeatherLocation(
          name: 'Manila',
          latitude: 14.5995,
          longitude: 120.9842,
        ),
      );
      expect(WeatherLocation.byName(''), isNull);
      expect(WeatherLocation.byName('Unknown'), isNull);
    });

    test('detects rainy WMO conditions and high rain chance', () {
      const rainyHint = WeatherHint(
        condition: 'showers',
        rainChance: 30,
        heatFlag: false,
        suggestedSetting: 'indoor',
        hint: 'Rain likely this afternoon · Indoor ideas',
        attribution: 'Weather data by Open-Meteo.com',
      );
      const sunnyHint = WeatherHint(
        condition: 'clear',
        rainChance: 10,
        heatFlag: false,
        suggestedSetting: 'outdoor',
        hint: 'Good weather for outdoor play · Outdoor ideas',
        attribution: 'Weather data by Open-Meteo.com',
      );
      const highChanceCloudy = WeatherHint(
        condition: 'cloudy',
        rainChance: 65,
        heatFlag: false,
        suggestedSetting: 'indoor',
        hint: 'Rain likely this afternoon · Indoor ideas',
        attribution: 'Weather data by Open-Meteo.com',
      );

      expect(rainyHint.isRainy, isTrue);
      expect(sunnyHint.isRainy, isFalse);
      expect(highChanceCloudy.isRainy, isTrue);
      expect(rainyHint.isIndoorSuggested, isTrue);
      expect(sunnyHint.isOutdoorSuggested, isTrue);
      expect(
        rainyHint.displayMessage(stripActionSuffix: true),
        'Rain likely this afternoon',
      );
      expect(
        sunnyHint.displayMessage(stripActionSuffix: true),
        'Good weather for outdoor play',
      );
    });
  });

  group('SettingsScreen weather selector', () {
    testWidgets('updates AuthSessionState weatherLocation when city changes', (
      tester,
    ) async {
      final session = AuthSessionState(authService: _NoopAuthService());
      expect(session.weatherLocation, WeatherLocation.iloiloCity);

      await tester.pumpWidget(
        AuthScope(
          sessionState: session,
          apiClient: ApiClient(),
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const SettingsScreen(email: 'caregiver@example.com'),
          ),
        ),
      );

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('settings_weather_city_dropdown')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      expect(find.text('Weather for activity ideas'), findsOneWidget);
      expect(find.textContaining('Open-Meteo.com'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey('settings_weather_city_dropdown')),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Manila').last);
      await tester.pumpAndSettle();
      expect(session.weatherLocation?.name, 'Manila');

      await tester.tap(
        find.byKey(const ValueKey('settings_weather_city_dropdown')),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Off (no weather hints)').last);
      await tester.pumpAndSettle();
      expect(session.weatherLocation, isNull);
    });
  });

  group('AiSuggestionsScreen Open-Meteo integration', () {
    testWidgets('uses selected city coordinates and shows Open-Meteo credit', (
      tester,
    ) async {
      final session = AuthSessionState(authService: _NoopAuthService());
      session.setWeatherLocation(WeatherLocation.byName('Baguio'));
      final catalog = _CapturingCatalogService(
        hint: const WeatherHint(
          condition: 'rain',
          rainChance: 80,
          heatFlag: false,
          suggestedSetting: 'indoor',
          hint: 'Rain likely this afternoon · Indoor ideas',
          attribution: 'Weather data by Open-Meteo.com',
        ),
      );

      await tester.pumpWidget(
        AuthScope(
          sessionState: session,
          apiClient: ApiClient(),
          child: MaterialApp(
            theme: AppTheme.light(),
            home: AiSuggestionsScreen(catalogService: catalog),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(catalog.callCount, 1);
      expect(catalog.lastLatitude, closeTo(16.4023, 0.001));
      expect(catalog.lastLongitude, closeTo(120.5960, 0.001));
      expect(
        find.text('Rain likely this afternoon · Indoor ideas'),
        findsOneWidget,
      );
      expect(
        find.text('Baguio · Weather data by Open-Meteo.com'),
        findsOneWidget,
      );
    });

    testWidgets('skips weather fetch when weather hints are turned off', (
      tester,
    ) async {
      final session = AuthSessionState(authService: _NoopAuthService());
      session.setWeatherLocation(null);
      final catalog = _CapturingCatalogService(
        hint: const WeatherHint(
          condition: 'clear',
          rainChance: 5,
          heatFlag: false,
          suggestedSetting: 'outdoor',
          hint: 'Good weather for outdoor play · Outdoor ideas',
          attribution: 'Weather data by Open-Meteo.com',
        ),
      );

      await tester.pumpWidget(
        AuthScope(
          sessionState: session,
          apiClient: ApiClient(),
          child: MaterialApp(
            theme: AppTheme.light(),
            home: AiSuggestionsScreen(catalogService: catalog),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(catalog.callCount, 0);
      expect(find.textContaining('Open-Meteo.com'), findsNothing);
    });
  });

  group('TodayScreen weather location refresh', () {
    testWidgets(
      'refreshes weather hint when Settings city changes and clears when off',
      (tester) async {
        final session = AuthSessionState(authService: _NoopAuthService());
        final catalog = _CapturingCatalogService(
          hint: const WeatherHint(
            condition: 'clear',
            rainChance: 10,
            heatFlag: false,
            suggestedSetting: 'outdoor',
            hint: 'Good weather for outdoor play · Outdoor ideas',
            attribution: 'Weather data by Open-Meteo.com',
          ),
        );

        await tester.pumpWidget(
          AuthScope(
            sessionState: session,
            apiClient: ApiClient(),
            child: MaterialApp(
              theme: AppTheme.light(),
              home: Scaffold(
                body: TodayScreen(
                  initialState: TodayViewState.empty,
                  initialPlans: const [],
                  catalogService: catalog,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(catalog.callCount, 0);
        expect(find.textContaining('Outdoor ideas'), findsNothing);

        session.setWeatherLocation(WeatherLocation.byName('Manila'));
        await tester.pumpAndSettle();

        expect(catalog.callCount, 1);
        expect(catalog.lastLatitude, closeTo(14.5995, 0.001));
        expect(catalog.lastLongitude, closeTo(120.9842, 0.001));
        expect(find.text('Good weather for outdoor play'), findsOneWidget);
        expect(find.text('Find outdoor ideas'), findsOneWidget);

        session.setWeatherLocation(null);
        await tester.pumpAndSettle();

        expect(catalog.callCount, 1);
        expect(find.text('Good weather for outdoor play'), findsNothing);
        expect(find.text('Find outdoor ideas'), findsNothing);
      },
    );
  });

  group('Weather override guidance', () {
    testWidgets(
      'shows inline caution note for moderate rain when outdoor is chosen',
      (tester) async {
        final controller = TextEditingController();
        addTearDown(controller.dispose);
        var selectedSetting = PlaySetting.outdoor;

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: SingleChildScrollView(
                child: StatefulBuilder(
                  builder: (context, setState) => AiIdeaFormCard(
                    timeOptions: const [10, 15],
                    selectedTimeMinutes: 15,
                    selectedSetting: selectedSetting,
                    selectedAgeBand: '12-23m',
                    selectedLanguage: 'en',
                    materialsController: controller,
                    weatherHint: const WeatherHint(
                      condition: 'rain',
                      rainChance: 70,
                      heatFlag: false,
                      suggestedSetting: PlaySetting.indoor,
                      hint: 'Rain likely this afternoon · Indoor ideas',
                      attribution: 'Weather data by Open-Meteo.com',
                      advisoryLevel: WeatherHint.advisoryCaution,
                      advisoryReason: WeatherHint.reasonRain,
                    ),
                    weatherCityLabel: 'Iloilo City',
                    onTimeChanged: (_) {},
                    onSettingChanged: (val) =>
                        setState(() => selectedSetting = val),
                    onAgeBandChanged: (_) {},
                    onLanguageChanged: (_) {},
                    onSubmit: () {},
                  ),
                ),
              ),
            ),
          ),
        );

        expect(
          find.textContaining('Rain is expected in Iloilo City'),
          findsOneWidget,
        );
        await tester.tap(find.text('Use indoor ideas instead'));
        await tester.pumpAndSettle();
        expect(selectedSetting, PlaySetting.indoor);
      },
    );

    testWidgets(
      'shows informational hint when indoor is chosen on pleasant outdoor weather',
      (tester) async {
        final controller = TextEditingController();
        addTearDown(controller.dispose);
        var selectedSetting = PlaySetting.indoor;

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: SingleChildScrollView(
                child: StatefulBuilder(
                  builder: (context, setState) => AiIdeaFormCard(
                    timeOptions: const [10, 15],
                    selectedTimeMinutes: 15,
                    selectedSetting: selectedSetting,
                    selectedAgeBand: '12-23m',
                    selectedLanguage: 'en',
                    materialsController: controller,
                    weatherHint: const WeatherHint(
                      condition: 'clear',
                      rainChance: 5,
                      heatFlag: false,
                      suggestedSetting: PlaySetting.outdoor,
                      hint: 'Good weather for outdoor play · Outdoor ideas',
                      attribution: 'Weather data by Open-Meteo.com',
                      advisoryLevel: WeatherHint.advisoryNone,
                      advisoryReason: WeatherHint.reasonNone,
                    ),
                    weatherCityLabel: 'Cebu City',
                    onTimeChanged: (_) {},
                    onSettingChanged: (val) =>
                        setState(() => selectedSetting = val),
                    onAgeBandChanged: (_) {},
                    onLanguageChanged: (_) {},
                    onSubmit: () {},
                  ),
                ),
              ),
            ),
          ),
        );

        expect(
          find.textContaining('Weather in Cebu City looks pleasant'),
          findsOneWidget,
        );
        await tester.tap(find.text('Switch to outdoor ideas'));
        await tester.pumpAndSettle();
        expect(selectedSetting, PlaySetting.outdoor);
      },
    );

    testWidgets(
      'prompts confirmation dialog on severe thunderstorm override and switches to indoor',
      (tester) async {
        String? sentSetting;
        final mockClient = MockClient((request) async {
          if (request.url.path == '/api/v1/catalog/weather') {
            return http.Response(
              jsonEncode({
                'condition': 'thunderstorm',
                'rainChance': 90,
                'heatFlag': false,
                'advisoryLevel': 'warning',
                'advisoryReason': 'thunderstorm',
                'suggestedSetting': 'indoor',
                'hint': 'Stormy weather ahead · Indoor play advised',
                'provenance': {
                  'source': 'Open-Meteo',
                  'attribution': 'Weather data by Open-Meteo.com',
                  'license': 'CC BY 4.0',
                },
              }),
              200,
            );
          }
          if (request.url.path == '/api/v1/ai/recommendations') {
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            sentSetting = body['setting'] as String?;
            return http.Response(
              jsonEncode({
                'source': 'catalog_fallback',
                'tier': 3,
                'suggestions': [],
              }),
              200,
            );
          }
          return http.Response(jsonEncode({'items': []}), 200);
        });

        final apiClient = ApiClient(
          baseUrl: 'http://test',
          httpClient: mockClient,
        );
        final session = AuthSessionState(authService: _NoopAuthService());

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: AuthScope(
              sessionState: session,
              apiClient: apiClient,
              child: AiSuggestionsScreen(
                initialSetting: PlaySetting.outdoor,
                aiService: AiService(apiClient: apiClient),
                catalogService: CatalogService(apiClient: apiClient),
                planService: PlanService(apiClient: apiClient),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final submitFinder = find.text('Find play ideas');
        await tester.ensureVisible(submitFinder);
        await tester.tap(submitFinder);
        await tester.pumpAndSettle();

        expect(find.textContaining('Thunderstorm alert'), findsOneWidget);
        await tester.tap(find.text('Switch to indoor ideas'));
        await tester.pumpAndSettle();

        expect(sentSetting, PlaySetting.indoor);
      },
    );
  });
}
