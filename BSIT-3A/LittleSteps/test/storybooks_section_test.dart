import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:littlesteps/models/auth_user.dart';
import 'package:littlesteps/models/child.dart';
import 'package:littlesteps/screens/explore/explore_screen.dart';
import 'package:littlesteps/screens/explore/play_companion_dialog.dart';
import 'package:littlesteps/screens/explore/widgets/rhymes_shelf.dart';
import 'package:littlesteps/services/api_client.dart';
import 'package:littlesteps/services/auth_service.dart';
import 'package:littlesteps/services/auth_session_state.dart';
import 'package:littlesteps/services/catalog_service.dart';
import 'package:littlesteps/services/plan_service.dart';
import 'package:littlesteps/widgets/auth_scope.dart';

class _TestAuthService implements AuthService {
  @override
  Future<AuthUser> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async => AuthUser(id: 'caregiver-1', email: email, idToken: 'token');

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

void main() {
  testWidgets(
    'shows storybook shelves, saves a book, and plans its fallback play idea',
    (tester) async {
      final savedBooks = <Map<String, dynamic>>[];
      final planRequests = <Map<String, dynamic>>[];
      final apiClient = ApiClient(
        baseUrl: 'http://test',
        httpClient: MockClient((request) async {
          final path = request.url.path;
          if (request.method == 'GET' && path == '/api/v1/catalog/activities') {
            return http.Response(jsonEncode({'items': []}), 200);
          }
          if (request.method == 'GET' && path == '/api/v1/catalog/books') {
            return http.Response(
              jsonEncode({
                'books': [
                  {
                    'id': 'OL52987W',
                    'title': 'The Very Hungry Caterpillar',
                    'authors': ['Eric Carle'],
                    'subjects': ['Picture books', 'Animals'],
                  },
                ],
              }),
              200,
            );
          }
          if (request.method == 'GET' &&
              path == '/api/v1/children/child-c1/books') {
            return http.Response(
              jsonEncode({
                'books': savedBooks,
                'totalCount': savedBooks.length,
              }),
              200,
            );
          }
          if (request.method == 'POST' &&
              path == '/api/v1/children/child-c1/books') {
            final now = '2026-11-24T00:00:00.000Z';
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            final saved = {
              ...body,
              'childId': 'child-c1',
              'createdAt': now,
              'updatedAt': now,
            };
            savedBooks.add(saved);
            return http.Response(jsonEncode(saved), 201);
          }
          if (request.method == 'POST' && path == '/api/v1/ai/story-activity') {
            return http.Response(
              jsonEncode({
                'error': {
                  'code': 'SERVICE_UNAVAILABLE',
                  'message': 'Please try again in a moment.',
                },
              }),
              503,
            );
          }
          if (request.method == 'POST' &&
              path == '/api/v1/children/child-c1/plans') {
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            planRequests.add(body);
            final now = '2026-11-24T00:00:00.000Z';
            return http.Response(
              jsonEncode({
                'id': 'plan-1',
                'childId': 'child-c1',
                ...body,
                'status': 'planned',
                'createdAt': now,
                'updatedAt': now,
              }),
              201,
            );
          }
          return http.Response('Not Found', 404);
        }),
      );
      final session = AuthSessionState(authService: _TestAuthService());
      await session.signIn(email: 'caregiver@example.com', password: 'test');
      session.setActiveChild(
        Child(
          id: 'child-c1',
          nickname: 'Maya',
          ageBand: '12-23m',
          createdAt: DateTime.utc(2026, 1),
          updatedAt: DateTime.utc(2026, 1),
        ),
      );

      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: AuthScope(
            sessionState: session,
            apiClient: apiClient,
            child: Scaffold(
              body: ExploreScreen(
                catalogService: CatalogService(apiClient: apiClient),
                planService: PlanService(apiClient: apiClient),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Storybooks'));
      await tester.pumpAndSettle();
      expect(find.text('The Very Hungry Caterpillar'), findsWidgets);
      expect(find.text('Books from Open Library'), findsNothing);
      expect(find.text('Our Bookshelf'), findsOneWidget);
      expect(find.text('Read & Sing Together'), findsOneWidget);

      final semantics = tester.ensureSemantics();
      final saveLabel = find.bySemanticsLabel(
        'Save "The Very Hungry Caterpillar" to bookshelf',
      );
      expect(saveLabel, findsOneWidget);
      await tester.tap(saveLabel);
      await tester.pumpAndSettle();
      expect(savedBooks, hasLength(1));

      await tester.tap(find.text('Our Bookshelf'));
      await tester.pumpAndSettle();
      expect(find.text('1 saved storybook at home'), findsOneWidget);
      expect(
        find.bySemanticsLabel(
          'Remove "The Very Hungry Caterpillar" from bookshelf',
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('Storybooks'));
      await tester.pumpAndSettle();
      final playButton = find.text('Get a play idea');
      await tester.ensureVisible(playButton);
      await tester.pumpAndSettle();
      await tester.tap(playButton);
      await tester.pumpAndSettle();
      expect(find.text('Our pick'), findsOneWidget);
      expect(find.text("Add to today's plan"), findsOneWidget);

      await tester.tap(find.text("Add to today's plan"));
      await tester.pumpAndSettle();
      expect(planRequests, hasLength(1));
      expect(planRequests.single['activityId'], 'story-ol52987w');
      semantics.dispose();
    },
  );

  testWidgets(
    'StorybooksSection deduplicates rapid Save/Play idea taps and recovers from offline Retry',
    (tester) async {
      var failBooks = true;
      var saveCalls = 0;
      var playIdeaCalls = 0;
      final saveGate = Completer<void>();
      final playIdeaGate = Completer<void>();

      final apiClient = ApiClient(
        baseUrl: 'http://test',
        httpClient: MockClient((request) async {
          final path = request.url.path;
          if (request.method == 'GET' && path == '/api/v1/catalog/activities') {
            return http.Response(jsonEncode({'items': []}), 200);
          }
          if (request.method == 'GET' && path == '/api/v1/catalog/books') {
            if (failBooks) {
              throw const SocketException('Offline');
            }
            return http.Response(
              jsonEncode({
                'books': [
                  {
                    'id': 'OL52987W',
                    'title': 'The Very Hungry Caterpillar',
                    'authors': ['Eric Carle'],
                    'subjects': ['Picture books'],
                  },
                ],
              }),
              200,
            );
          }
          if (request.method == 'GET' &&
              path == '/api/v1/children/child-c1/books') {
            return http.Response(
              jsonEncode({'books': [], 'totalCount': 0}),
              200,
            );
          }
          if (request.method == 'POST' &&
              path == '/api/v1/children/child-c1/books') {
            saveCalls++;
            await saveGate.future;
            final now = '2026-11-24T00:00:00.000Z';
            return http.Response(
              jsonEncode({
                'id': 'OL52987W',
                'title': 'The Very Hungry Caterpillar',
                'authors': ['Eric Carle'],
                'subjects': ['Picture books'],
                'childId': 'child-c1',
                'createdAt': now,
                'updatedAt': now,
              }),
              201,
            );
          }
          if (request.method == 'POST' && path == '/api/v1/ai/story-activity') {
            playIdeaCalls++;
            await playIdeaGate.future;
            return http.Response(
              jsonEncode({
                'suggestion': {
                  'title': 'Butterfly Story Play',
                  'domain': 'language',
                  'instructions': 'Act out the caterpillar hatching.',
                  'safetyNotice': 'Stay close.',
                },
                'provenance': {'badge': 'Suggested by AI'},
              }),
              200,
            );
          }
          return http.Response(jsonEncode([]), 200);
        }),
      );

      final session = AuthSessionState(authService: _TestAuthService());
      await session.signIn(email: 'caregiver@example.com', password: 'test');
      session.setActiveChild(
        Child(
          id: 'child-c1',
          nickname: 'Maya',
          ageBand: '12-23m',
          createdAt: DateTime.utc(2026, 1),
          updatedAt: DateTime.utc(2026, 1),
        ),
      );

      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: AuthScope(
            sessionState: session,
            apiClient: apiClient,
            child: Scaffold(
              body: ExploreScreen(
                catalogService: CatalogService(apiClient: apiClient),
                planService: PlanService(apiClient: apiClient),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Storybooks'));
      await tester.pumpAndSettle();
      expect(find.text('Try again'), findsOneWidget);

      failBooks = false;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(apiClient.isOffline, isFalse);
      expect(find.text('The Very Hungry Caterpillar'), findsWidgets);

      final semantics = tester.ensureSemantics();
      final saveLabel = find.bySemanticsLabel(
        'Save "The Very Hungry Caterpillar" to bookshelf',
      );
      await tester.tap(saveLabel);
      await tester.pump();
      await tester.tap(saveLabel);
      await tester.pump();
      expect(saveCalls, 1);

      saveGate.complete();
      await tester.pumpAndSettle();
      expect(saveCalls, 1);

      final playButton = find.text('Get a play idea');
      await tester.ensureVisible(playButton);
      await tester.pumpAndSettle();
      await tester.tap(playButton);
      await tester.pump();
      expect(playIdeaCalls, 1);

      playIdeaGate.complete();
      await tester.pumpAndSettle();
      expect(find.text('Butterfly Story Play'), findsOneWidget);
      semantics.dispose();
    },
  );

  testWidgets(
    'marks rhymes, rhyme details dialog, and storybook companions as Added and resets on child switch',
    (tester) async {
      final childOnePlans = <String>{};
      final childTwoPlans = <String>{};
      var planPostCalls = 0;

      final apiClient = ApiClient(
        baseUrl: 'http://test',
        httpClient: MockClient((request) async {
          final path = request.url.path;
          if (request.method == 'GET' && path == '/api/v1/catalog/activities') {
            return http.Response(jsonEncode({'items': []}), 200);
          }
          if (request.method == 'GET' && path == '/api/v1/catalog/books') {
            return http.Response(
              jsonEncode({
                'books': [
                  {
                    'id': 'OL52987W',
                    'title': 'The Very Hungry Caterpillar',
                    'authors': ['Eric Carle'],
                    'subjects': ['Picture books'],
                  },
                ],
              }),
              200,
            );
          }
          if (request.method == 'GET' && path == '/api/v1/catalog/rhymes') {
            return http.Response(
              jsonEncode({
                'items': [
                  {
                    'id': 'rhyme-ako-ay-may-lobo',
                    'title': 'Ako ay May Lobo',
                    'subtitle': 'Breath control & playful surprise rhyme',
                    'domain': 'language',
                    'domainLabel': 'Talking',
                    'language': 'fil',
                    'lyrics': ['Ako ay may lobo', 'Lumipad sa langit'],
                    'actionPrompt': 'Clap on Pumutok na pala!',
                    'durationMinutes': 5,
                  },
                ],
              }),
              200,
            );
          }
          if (request.method == 'GET' && path.endsWith('/books')) {
            return http.Response(
              jsonEncode({'books': [], 'totalCount': 0}),
              200,
            );
          }
          if (request.method == 'GET' &&
              path == '/api/v1/children/child-c1/plans') {
            return http.Response(
              jsonEncode([
                for (final id in childOnePlans)
                  {
                    'id': 'plan-$id',
                    'childId': 'child-c1',
                    'activityId': id,
                    'scheduledDate': '2026-12-02',
                    'status': 'planned',
                    'createdAt': '2026-12-02T00:00:00.000Z',
                    'updatedAt': '2026-12-02T00:00:00.000Z',
                  },
              ]),
              200,
            );
          }
          if (request.method == 'GET' &&
              path == '/api/v1/children/child-c2/plans') {
            return http.Response(jsonEncode([]), 200);
          }
          if (request.method == 'POST' && path == '/api/v1/ai/story-activity') {
            return http.Response(
              jsonEncode({
                'error': {
                  'code': 'SERVICE_UNAVAILABLE',
                  'message': 'Please try again.',
                },
              }),
              503,
            );
          }
          if (request.method == 'POST' && path.endsWith('/plans')) {
            planPostCalls++;
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            final activityId = body['activityId'] as String;
            final childId = path.contains('child-c2') ? 'child-c2' : 'child-c1';
            if (childId == 'child-c1') {
              childOnePlans.add(activityId);
            } else {
              childTwoPlans.add(activityId);
            }
            return http.Response(
              jsonEncode({
                'id': 'plan-$planPostCalls',
                'childId': childId,
                'activityId': activityId,
                'scheduledDate': body['scheduledDate'],
                'status': 'planned',
                'createdAt': '2026-12-02T00:00:00.000Z',
                'updatedAt': '2026-12-02T00:00:00.000Z',
              }),
              201,
            );
          }
          return http.Response(jsonEncode({}), 200);
        }),
      );

      final childOne = Child(
        id: 'child-c1',
        nickname: 'Maya',
        ageBand: '12-23m',
        createdAt: DateTime.utc(2026, 1),
        updatedAt: DateTime.utc(2026, 1),
      );
      final childTwo = Child(
        id: 'child-c2',
        nickname: 'Leo',
        ageBand: '6-11m',
        createdAt: DateTime.utc(2026, 1),
        updatedAt: DateTime.utc(2026, 1),
      );

      final session = AuthSessionState(authService: _TestAuthService());
      await session.signIn(email: 'caregiver@example.com', password: 'test');
      session.setActiveChild(childOne);

      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: AuthScope(
            sessionState: session,
            apiClient: apiClient,
            child: Scaffold(
              body: ExploreScreen(
                catalogService: CatalogService(apiClient: apiClient),
                planService: PlanService(apiClient: apiClient),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Read & Sing Together'));
      await tester.pumpAndSettle();
      expect(find.text('Ako ay May Lobo'), findsOneWidget);

      await tester.tap(find.text("Add to today's plan"));
      await tester.pumpAndSettle();
      expect(planPostCalls, 1);
      final rhymeAddedBtn = find.descendant(
        of: find.byType(RhymesShelf),
        matching: find.text("Added to today's plan"),
      );
      expect(rhymeAddedBtn, findsOneWidget);

      // Tapping again does not trigger a second request.
      await tester.tap(rhymeAddedBtn);
      await tester.pumpAndSettle();
      expect(planPostCalls, 1);

      // Rhyme details dialog also reflects "Added to today's plan".
      final rhymeTitle = find.descendant(
        of: find.byType(RhymesShelf),
        matching: find.text('Ako ay May Lobo'),
      );
      await tester.ensureVisible(rhymeTitle);
      await tester.pumpAndSettle();
      await tester.tap(rhymeTitle);
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text("Added to today's plan"),
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();

      // Re-opening a storybook play companion shows "Added to today's plan" after adding once.
      await tester.tap(find.text('Storybooks'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Get a play idea'));
      await tester.pumpAndSettle();
      await tester.tap(find.text("Add to today's plan"));
      await tester.pumpAndSettle();
      expect(planPostCalls, 2);

      await tester.tap(find.text('Get a play idea'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(PlayCompanionDialog),
          matching: find.text("Added to today's plan"),
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();

      // Switching active child makes the rhyme schedulable again for Leo.
      session.setActiveChild(childTwo);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Read & Sing Together'));
      await tester.pumpAndSettle();
      expect(find.text("Add to today's plan"), findsOneWidget);
    },
  );
}
