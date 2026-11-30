import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wvsu_wayfinder/core/mode.dart';
import 'package:wvsu_wayfinder/data/schedule.dart';
import 'package:wvsu_wayfinder/wf/app.dart';
import 'package:wvsu_wayfinder/wf/core.dart';
import 'account_profile_test.dart' show Account;
import 'wf_smoke_test.dart' show loadFonts;

class LoginAccount extends Account {
  LoginAccount() { owner = null; }
  bool googleOpened = false;
  final changes = StreamController<String?>.broadcast();
  @override
  Stream<String?> get accountChanges => changes.stream;
  @override
  Future<List<ClassSession>> load(String owner) async => [];
  @override
  Future<void> signIn(String email, String password) async { owner = 'first'; }
  @override
  Future<bool> createAccount(String email, String password) async { owner = 'first'; return true; }
  @override
  Future<bool> signInWithGoogle() async { googleOpened = true; owner = 'first'; changes.add(owner); return true; }
}

void main() {
  setUpAll(loadFonts);
  for (final returning in [false, true]) {
    testWidgets('single Google button routes ${returning ? 'returning' : 'new'} users correctly', (t) async {
      final data = await t.runAsync(WFData.load);
      final account = LoginAccount();
      addTearDown(account.changes.close);
      if (returning) account.metadata = {'wayfinder_profile': {'first': 'Ana', 'last': 'Cruz', 'id': '2024M0012', 'college': 'cict', 'program': 'BS Information Technology', 'year': '3rd', 'section': 'B', 'campus': 'La Paz (main campus)', 'consent': true}};
      final state = WFState(data!, mode: AppMode.live, timetable: account);
      await t.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(WFApp(state: state, initial: '/login'));
      await t.pumpAndSettle();
      expect(find.text('Continue with Google'), findsOneWidget);
      expect(find.text('Continue as guest'), findsOneWidget);
      expect(find.text('Sign in with email'), findsNothing);
      expect(find.text('Create account'), findsNothing);
      final entry = find.text('Continue with Google');
      await t.ensureVisible(entry);
      await t.pumpAndSettle();
      await t.tap(entry);
      await t.pumpAndSettle();
      expect(account.googleOpened, isTrue);
      expect(find.text('About you'), returning ? findsNothing : findsOneWidget);
      expect(state.signed, isTrue);
      if (!returning) expect(find.text('Ana'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    });
  }
}
