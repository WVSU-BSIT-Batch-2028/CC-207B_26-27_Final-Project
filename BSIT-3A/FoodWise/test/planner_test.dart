import 'package:flutter_test/flutter_test.dart';
import 'package:foodwise/services/meal_planner_service.dart';
import 'package:foodwise/services/meal_service.dart';

import 'helpers/fixtures.dart';

void main() {
  List<MealPlan> plan(
    List<FoodWiseMeal> meals, {
    double budget = 100,
    PlanPriority priority = PlanPriority.lowestCost,
    int limit = 20,
    String? fixed,
  }) => MealPlannerService.plan(
    eligibleMeals: meals,
    budget: budget,
    firstSlot: 'lunch',
    secondSlot: 'dinner',
    priority: priority,
    limit: limit,
    fixedFirstId: fixed,
  );
  test('exact decimal budget, unique IDs and deterministic ties', () {
    final result = plan([
      meal(id: 'b', price: 49.90),
      meal(id: 'a', price: 50.10),
    ]);
    expect(result.length, 2);
    expect(result.first.first.id, 'a');
    expect(result.first.totalCentavos, 10000);
    expect(result.first.remainingCentavos, 0);
    expect(plan([meal()]), isEmpty);
    expect(plan([meal(), meal()]), isEmpty);
    expect(plan([meal(id: 'a'), meal(id: 'b')], budget: 99.99), isEmpty);
  });
  for (final budget in [
    0.0,
    -1.0,
    0.001,
    1.999,
    100001.0,
    double.nan,
    double.infinity,
  ]) {
    test(
      'rejects invalid budget $budget',
      () => expect(() => plan([], budget: budget), throwsArgumentError),
    );
  }
  test('slot timing does not turn a drink into a main meal', () {
    expect(
      MealPlannerService.fitsSlot(
        meal(overrides: {'mealType': 'drink'}),
        'lunch',
      ),
      isFalse,
    );
    expect(
      MealPlannerService.fitsSlot(
        meal(
          overrides: {
            'mealTimes': ['breakfast'],
          },
        ),
        'lunch',
      ),
      isFalse,
    );
    expect(
      MealPlannerService.fitsSlot(meal(overrides: {'mealTimes': []}), 'lunch'),
      isTrue,
    );
  });
  test('fixed choices, result limit, and missing choices', () {
    final meals = [
      meal(id: 'a', price: 20),
      meal(id: 'b', price: 30),
      meal(id: 'c', price: 40),
    ];
    expect(plan(meals, fixed: 'c', limit: 1).single.first.id, 'c');
    expect(plan(meals, fixed: 'missing'), isEmpty);
    expect(() => plan(meals, limit: 0), throwsArgumentError);
  });
  test('variety and fewer stops take precedence over cheapest cost', () {
    final meals = [
      meal(id: 'a', price: 10),
      meal(
        id: 'b',
        price: 20,
        overrides: {
          'business': {'_id': 'other'},
        },
      ),
      meal(
        id: 'c',
        price: 30,
        overrides: {
          'category': {'name': 'Soup'},
        },
      ),
    ];
    expect(plan(meals).first.totalCentavos, 3000);
    expect(
      plan(meals, priority: PlanPriority.fewerStops).first.sameSeller,
      isTrue,
    );
    expect(
      plan(meals, priority: PlanPriority.moreVariety).first.differentCategories,
      isTrue,
    );
  });
  test('optimized planner matches exhaustive pair enumeration', () {
    final meals = List.generate(
      12,
      (i) => meal(
        id: 'm${i.toString().padLeft(2, '0')}',
        price: (i * 7 % 41 + 10).toDouble(),
      ),
    );
    final expected =
        <MealPlan>[
          for (final a in meals)
            for (final b in meals)
              if (a.id != b.id && a.price + b.price <= 65) MealPlan(a, b, 6500),
        ]..sort((a, b) {
          final cost = a.totalCentavos.compareTo(b.totalCentavos);
          if (cost != 0) return cost;
          final id = a.first.id.compareTo(b.first.id);
          return id != 0 ? id : a.second.id.compareTo(b.second.id);
        });
    String key(MealPlan p) => '${p.first.id}/${p.second.id}';
    expect(
      plan(meals, budget: 65, limit: 7).map(key),
      expected.take(7).map(key),
    );
  });
}
