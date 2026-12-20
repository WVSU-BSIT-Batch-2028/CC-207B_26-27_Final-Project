import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:foodwise/services/saved_plan_service.dart';

import 'helpers/fixtures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late String? user;
  late SavedPlanService service;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    user = 'alice';
    service = SavedPlanService(currentUser: () => user);
  });
  test('save, load, replace and delete persist snapshots', () async {
    expect(await service.load(), isEmpty);
    await service.save(savedPlan());
    expect((await service.load()).single.totalCentavos, 9000);
    await expectLater(service.save(savedPlan()), throwsStateError);
    await service.save(savedPlan(budget: 12000), replace: true);
    expect((await service.load()).single.budgetCentavos, 12000);
    await service.delete('2026-12-01');
    expect(await service.load(), isEmpty);
  });
  test('isolates accounts', () async {
    await service.save(savedPlan());
    user = 'bob';
    expect(await service.load(), isEmpty);
    user = 'alice';
    expect(await service.load(), hasLength(1));
  });
  test('requires sign in', () async {
    user = null;
    await expectLater(service.load(), throwsStateError);
    expect(() => service.save(savedPlan()), throwsStateError);
  });
  test('concurrent saves serialize and sort newest first', () async {
    await Future.wait([
      service.save(savedPlan()),
      service.save(savedPlan(day: '2026-12-02')),
    ]);
    expect((await service.load()).map((p) => p.day), [
      '2026-12-02',
      '2026-12-01',
    ]);
  });
  test('session changes invalidate queued writes', () async {
    final pending = service.save(savedPlan());
    user = 'bob';
    await expectLater(pending, throwsStateError);
    expect(await service.load(), isEmpty);
  });
  test(
    'corrupt data reports an error without silently overwriting it',
    () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'foodwise.savedPlans.v1.alice',
        jsonEncode({'invalid': true}),
      );
      await expectLater(service.load(), throwsFormatException);
      await expectLater(service.save(savedPlan()), throwsFormatException);
      expect(
        prefs.getString('foodwise.savedPlans.v1.alice'),
        jsonEncode({'invalid': true}),
      );
    },
  );
}
