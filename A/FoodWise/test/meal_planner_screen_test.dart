import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foodwise/screens/meal_planner_screen.dart';

import 'helpers/fixtures.dart';

void main() {
  Future<void> mount(WidgetTester tester, MealPlannerScreen screen) async {
    await tester.binding.setSurfaceSize(const Size(1000, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(home: screen));
  }

  testWidgets('generates a combination and changing budget clears it', (
    tester,
  ) async {
    await mount(
      tester,
      MealPlannerScreen(
        loadMeals: () async => [
          meal(name: 'Lunch bowl'),
          meal(
            id: 'b',
            name: 'Snack bowl',
            overrides: {
              'mealTimes': ['snack'],
              'mealType': 'snack',
            },
          ),
        ],
      ),
    );
    await tester.tap(find.text('Find my combination'));
    await tester.pumpAndSettle();
    expect(find.text('Lunch bowl'), findsOneWidget);
    expect(find.text('Snack bowl'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, '25');
    await tester.pump();
    expect(find.text('Lunch bowl'), findsNothing);
    await tester.tap(find.text('Find my combination'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No matching pair.'), findsOneWidget);
  });
  testWidgets('invalid budget does not load meals', (tester) async {
    var calls = 0;
    await mount(
      tester,
      MealPlannerScreen(
        loadMeals: () async {
          calls++;
          return [];
        },
      ),
    );
    await tester.enterText(find.byType(TextFormField).first, '-1');
    await tester.tap(find.text('Find my combination'));
    await tester.pump();
    expect(calls, 0);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });
  testWidgets('empty catalog explains why no pair is possible', (tester) async {
    await mount(tester, MealPlannerScreen(loadMeals: () async => []));
    await tester.tap(find.text('Find my combination'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Fewer than two distinct listings'),
      findsOneWidget,
    );
  });
}
