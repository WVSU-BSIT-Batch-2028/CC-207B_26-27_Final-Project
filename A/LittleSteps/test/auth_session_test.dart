import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:littlesteps/models/auth_user.dart';
import 'package:littlesteps/models/child.dart';
import 'package:littlesteps/services/auth_service.dart';
import 'package:littlesteps/services/auth_session_state.dart';

class MockAuthService implements AuthService {
  AuthUser? mockUser;
  bool signedOut = false;
  String? lastRefreshedToken;
  int refreshCalls = 0;
  Completer<AuthUser>? refreshGate;

  @override
  Future<AuthUser> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    return mockUser ??
        AuthUser(
          id: 'u1',
          email: email,
          idToken: 'token123',
          refreshToken: 'refresh123',
        );
  }

  @override
  Future<AuthUser> signUpWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    return AuthUser(
      id: 'u2',
      email: email,
      idToken: 'newtoken123',
      refreshToken: 'newrefresh123',
    );
  }

  @override
  Future<AuthUser> refreshToken(String refreshToken) async {
    refreshCalls++;
    lastRefreshedToken = refreshToken;
    if (refreshGate != null) {
      return refreshGate!.future;
    }
    return const AuthUser(
      id: 'u1',
      email: 'caregiver@example.com',
      idToken: 'refreshed-id-token',
      refreshToken: 'new-refresh-token',
    );
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {}

  @override
  Future<void> signOut() async {
    signedOut = true;
  }
}

void main() {
  group('AuthSessionState Session Management', () {
    late MockAuthService authService;
    late AuthSessionState sessionState;

    setUp(() {
      authService = MockAuthService();
      sessionState = AuthSessionState(authService: authService);
    });

    test('starts unauthenticated with no active child', () {
      expect(sessionState.isAuthenticated, isFalse);
      expect(sessionState.currentUser, isNull);
      expect(sessionState.activeChild, isNull);
      expect(sessionState.idToken, isNull);
    });

    test('updates state and token when signed in', () async {
      await sessionState.signIn(
        email: 'littlesteps@demo.com',
        password: 'password123',
      );

      expect(sessionState.isAuthenticated, isTrue);
      expect(sessionState.currentUser?.email, 'littlesteps@demo.com');
      expect(sessionState.idToken, 'token123');
    });

    test('clears child data and session upon sign out', () async {
      await sessionState.signIn(
        email: 'caregiver@example.com',
        password: 'pass',
      );
      sessionState.setActiveChild(
        Child(
          id: 'c1',
          nickname: 'Maya',
          ageBand: '12-23m',
          createdAt: DateTime(2026, 1, 1),
          updatedAt: DateTime(2026, 1, 1),
        ),
      );

      expect(sessionState.activeChild?.nickname, 'Maya');

      await sessionState.signOut();

      expect(sessionState.isAuthenticated, isFalse);
      expect(sessionState.currentUser, isNull);
      expect(sessionState.activeChild, isNull); // Child data is cleared!
      expect(authService.signedOut, isTrue);
    });

    test('preserves unsaved drafts when session expires', () {
      sessionState.setActiveChild(
        Child(
          id: 'c1',
          nickname: 'Maya',
          ageBand: '12-23m',
          createdAt: DateTime(2026, 1, 1),
          updatedAt: DateTime(2026, 1, 1),
        ),
      );
      sessionState.setUnsavedDraft(
        'My unsaved observation notes about walking.',
      );

      sessionState.handleSessionExpired();

      expect(sessionState.isAuthenticated, isFalse);
      expect(sessionState.activeChild, isNull);
      // Draft remains preserved!
      expect(
        sessionState.unsavedDraft,
        'My unsaved observation notes about walking.',
      );

      sessionState.clearUnsavedDraft();
      expect(sessionState.unsavedDraft, isNull);
    });

    test('refreshes ID token and updates current user', () async {
      await sessionState.signIn(
        email: 'caregiver@example.com',
        password: 'pass',
      );
      final newToken = await sessionState.refreshToken();

      expect(newToken, 'refreshed-id-token');
      expect(sessionState.idToken, 'refreshed-id-token');
      expect(authService.lastRefreshedToken, 'refresh123');
    });

    test('deduplicates concurrent refreshToken calls', () async {
      await sessionState.signIn(
        email: 'caregiver@example.com',
        password: 'pass',
      );
      final gate = Completer<AuthUser>();
      authService.refreshGate = gate;

      final first = sessionState.refreshToken();
      final second = sessionState.refreshToken();
      expect(authService.refreshCalls, 1);

      gate.complete(
        const AuthUser(
          id: 'u1',
          email: 'caregiver@example.com',
          idToken: 'deduped-token',
          refreshToken: 'new-refresh',
        ),
      );
      final results = await Future.wait([first, second]);
      expect(results, ['deduped-token', 'deduped-token']);
      expect(authService.refreshCalls, 1);
    });

    test(
      'tracks planned activity IDs per child and date and clears on signOut',
      () async {
        await sessionState.signIn(
          email: 'caregiver@example.com',
          password: 'pass',
        );
        expect(sessionState.hasLoadedTodayPlans('c1', '2026-12-02'), isFalse);

        sessionState.setTodayPlannedActivityIds('c1', '2026-12-02', ['act-1']);
        expect(sessionState.hasLoadedTodayPlans('c1', '2026-12-02'), isTrue);
        expect(
          sessionState.isActivityPlannedToday('c1', 'act-1', '2026-12-02'),
          isTrue,
        );
        expect(
          sessionState.isActivityPlannedToday('c2', 'act-1', '2026-12-02'),
          isFalse,
        );
        expect(
          sessionState.isActivityPlannedToday('c1', 'act-1', '2026-12-03'),
          isFalse,
        );

        sessionState.markActivityPlannedToday('c1', '2026-12-02', 'rhyme-lobo');
        expect(sessionState.todayPlannedActivityIds('c1', '2026-12-02'), {
          'act-1',
          'rhyme-lobo',
        });

        sessionState.unmarkActivityPlannedToday('c1', '2026-12-02', 'act-1');
        expect(sessionState.todayPlannedActivityIds('c1', '2026-12-02'), {
          'rhyme-lobo',
        });

        await sessionState.signOut();
        expect(sessionState.hasLoadedTodayPlans('c1', '2026-12-02'), isFalse);
        expect(
          sessionState.isActivityPlannedToday('c1', 'rhyme-lobo', '2026-12-02'),
          isFalse,
        );
      },
    );
  });
}
