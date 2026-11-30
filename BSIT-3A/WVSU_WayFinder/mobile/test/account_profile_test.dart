import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wvsu_wayfinder/core/mode.dart';
import 'package:wvsu_wayfinder/wf/core.dart';
import 'package:wvsu_wayfinder/wf/live/student_timetable.dart';

class Account extends Fake implements StudentTimetable {
  String? owner = 'first';
  Map<String, dynamic> metadata = {'given_name': 'Ana', 'family_name': 'Cruz', 'student_number': '2024M0012'};
  Map<String, dynamic>? written;
  @override
  String? get userId => owner;
  @override
  String? get email => owner == null ? null : '$owner@example.test';
  @override
  Map<String, dynamic> get profileDetails => metadata;
  @override
  Future<void> saveProfileDetails(Map<String, dynamic> profile) async {
    written = profile;
    metadata = {...metadata, 'wayfinder_profile': profile};
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('account metadata fills profile without inventing missing school details', () {
    final profile = profileFromAccount({'full_name': 'Ana Marie Cruz', 'access_token': 'private'});
    expect(profile.name, 'Ana Marie Cruz');
    expect(profile.id, isEmpty);
    expect(profile.campus, isEmpty);
    expect(profile.toJson().containsKey('access_token'), isFalse);
  });

  test('profile follows current account, saves metadata, and clears on sign out', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final data = await WFData.load();
    final account = Account();
    final state = WFState(data, mode: AppMode.live, prefs: prefs, timetable: account);
    expect(state.me.name, 'Ana Cruz');
    expect(state.me.id, '2024M0012');
    expect(state.email, 'first@example.test');
    await state.saveProfile(state.me.copy()..program = 'BS Information Technology');
    expect(account.written!['program'], 'BS Information Technology');
    state.profileDraft = state.me.copy();
    account.owner = 'second';
    account.metadata = {'name': 'Ben Santos'};
    state.syncAccountProfile();
    expect(state.me.name, 'Ben Santos');
    expect(state.me.program, isEmpty);
    expect(state.profileDraft, isNull);
    account.owner = 'first';
    account.metadata = {'given_name': 'Ana', 'family_name': 'Cruz'};
    state.syncAccountProfile();
    expect(state.me.program, 'BS Information Technology');
    account.owner = null;
    state.syncAccountProfile();
    expect(state.profile, isNull);
    expect(state.signed, isFalse);
    expect(state.email, isEmpty);
  });
}
