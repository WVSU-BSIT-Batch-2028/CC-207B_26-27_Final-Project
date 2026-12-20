import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:littlesteps/models/auth_user.dart';
import 'package:littlesteps/models/child.dart';
import 'package:littlesteps/screens/children/add_child_screen.dart';
import 'package:littlesteps/screens/children/child_profile_screen.dart';
import 'package:littlesteps/services/api_client.dart';
import 'package:littlesteps/services/auth_service.dart';
import 'package:littlesteps/services/auth_session_state.dart';
import 'package:littlesteps/services/children_service.dart';
import 'package:littlesteps/theme/app_theme.dart';
import 'package:littlesteps/widgets/auth_scope.dart';

class _StubAuthService implements AuthService {
  @override
  Future<AuthUser> refreshToken(String refreshToken) =>
      throw UnimplementedError();

  @override
  Future<void> sendPasswordResetEmail(String email) async {}

  @override
  Future<AuthUser> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) => throw UnimplementedError();

  @override
  Future<void> signOut() async {}

  @override
  Future<AuthUser> signUpWithEmailAndPassword({
    required String email,
    required String password,
  }) => throw UnimplementedError();
}

void main() {
  testWidgets('tapping anywhere on an inactive child card switches child', (
    tester,
  ) async {
    Child? selectedChild;
    final now = DateTime(2026, 11, 24);
    final children = [
      Child(
        id: 'c1',
        nickname: 'Maya',
        ageBand: '12-23m',
        createdAt: now,
        updatedAt: now,
      ),
      Child(
        id: 'c2',
        nickname: 'Leo',
        ageBand: '6-11m',
        createdAt: now,
        updatedAt: now,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: ChildProfileScreen(
          children: children,
          onChildSelected: (child) => selectedChild = child,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Maya'), findsOneWidget);
    expect(find.text('Leo'), findsOneWidget);
    expect(find.text('Tap to switch'), findsWidgets);

    // Tapping the nickname on the card body selects that child.
    await tester.tap(find.text('Leo'));
    await tester.pumpAndSettle();

    expect(selectedChild?.id, 'c2');
    expect(selectedChild?.nickname, 'Leo');
    expect(find.text('Switched to Leo'), findsOneWidget);
  });

  testWidgets(
    'renaming a child older than 71 months omits unchanged birth date',
    (tester) async {
      Map<String, dynamic>? patchBody;
      final olderBirth = DateTime(DateTime.now().year - 7, 1);
      final birthStr = '${olderBirth.year}-01';
      final olderChild = Child(
        id: 'c-old',
        nickname: 'Kuya',
        ageBand: '36-71m',
        birthMonthYear: birthStr,
        createdAt: DateTime(2025, 1, 1),
        updatedAt: DateTime(2025, 1, 1),
      );

      final apiClient = ApiClient(
        baseUrl: 'http://test',
        httpClient: MockClient((request) async {
          if (request.method == 'PATCH') {
            patchBody = jsonDecode(request.body) as Map<String, dynamic>;
            return http.Response(
              jsonEncode({
                'id': 'c-old',
                'nickname': patchBody!['nickname'],
                'ageBand': '36-71m',
                'birthMonthYear': birthStr,
                'createdAt': '2025-01-01T00:00:00.000Z',
                'updatedAt': '2026-11-30T00:00:00.000Z',
              }),
              200,
            );
          }
          return http.Response(jsonEncode({}), 200);
        }),
      );

      final session = AuthSessionState(authService: _StubAuthService());
      await tester.pumpWidget(
        AuthScope(
          sessionState: session,
          apiClient: apiClient,
          child: MaterialApp(
            theme: AppTheme.light(),
            home: AddChildScreen(
              child: olderChild,
              childrenService: ChildrenService(apiClient: apiClient),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Nickname'),
        'Ate',
      );
      await tester.ensureVisible(find.widgetWithText(FilledButton, 'Save'));
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();

      expect(patchBody, {'nickname': 'Ate'});
    },
  );

  testWidgets('ChildProfileScreen clears offline flag and loads on Retry', (
    tester,
  ) async {
    var shouldFailNetwork = true;
    final apiClient = ApiClient(
      baseUrl: 'http://test',
      httpClient: MockClient((request) async {
        if (shouldFailNetwork) {
          throw const SocketException('Offline');
        }
        return http.Response(
          jsonEncode([
            {
              'id': 'c1',
              'nickname': 'Maya',
              'ageBand': '12-23m',
              'createdAt': '2026-01-01T00:00:00.000Z',
              'updatedAt': '2026-01-01T00:00:00.000Z',
            },
          ]),
          200,
        );
      }),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: ChildProfileScreen(
          childrenService: ChildrenService(apiClient: apiClient),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(apiClient.isOffline, isTrue);
    expect(find.text('Try again'), findsOneWidget);

    shouldFailNetwork = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();

    expect(apiClient.isOffline, isFalse);
    expect(find.text('Maya'), findsOneWidget);
  });

  testWidgets(
    'AddChildScreen shows calm error message on unexpected non-network failure',
    (tester) async {
      final apiClient = ApiClient(
        baseUrl: 'http://test',
        httpClient: MockClient((request) async {
          throw StateError('Unexpected client failure');
        }),
      );
      final session = AuthSessionState(authService: _StubAuthService());

      await tester.pumpWidget(
        AuthScope(
          sessionState: session,
          apiClient: apiClient,
          child: MaterialApp(
            theme: AppTheme.light(),
            home: AddChildScreen(
              childrenService: ChildrenService(apiClient: apiClient),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Nickname'),
        'Maya',
      );
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Age band'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('12-23 months').last);
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.widgetWithText(FilledButton, 'Save'));
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();

      expect(
        find.text("We couldn't save this profile. Please try again."),
        findsOneWidget,
      );
      expect(find.text('Save children while online'), findsNothing);
    },
  );
}
