import 'package:flutter_test/flutter_test.dart';
import 'package:foodwise/models/food.dart';
import 'package:foodwise/models/food_category.dart';
import 'package:foodwise/models/discovery_filter.dart';
import 'package:foodwise/models/saved_meal_plan.dart';

import 'helpers/fixtures.dart';

void main() {
  group('Food records', () {
    test('stable identity, defaults and numeric prices', () {
      final a = Food.fromSanityJson({'_id': ' a ', 'price': 25});
      expect(a.documentId, 'a');
      expect(a.id, food().id);
      expect(a.name, 'Unnamed Food');
      expect(a.price, 25.0);
      expect(a.isAvailable, isFalse);
      expect(a.categoryName, 'Uncategorized');
    });
    for (final price in [null, '50', -1, double.nan, double.infinity]) {
      test(
        'rejects invalid price $price',
        () => expect(
          () => Food.fromSanityJson({...record(), 'price': price}),
          throwsFormatException,
        ),
      );
    }
    test(
      'rejects missing identity',
      () => expect(
        () => Food.fromSanityJson({...record(), '_id': ' '}),
        throwsFormatException,
      ),
    );
    test('rejects unsafe image schemes and sizes category thumbnails', () {
      final value = Food.fromSanityJson({
        ...record(),
        'imageUrl': 'file:///secret',
        'category': {'imageUrl': 'https://cdn.sanity.io/test?w=900'},
      });
      expect(value.imageUrl, isNull);
      expect(Uri.parse(value.categoryImageUrl!).queryParameters, {
        'w': '192',
        'auto': 'format',
      });
    });
    test('category trims empty optional values', () {
      final c = FoodCategory.fromJson({
        'name': ' Lunch ',
        'alt': ' ',
        'description': ' ',
      });
      expect(c.name, 'Lunch');
      expect(c.alt, isNull);
      expect(c.description, isNull);
    });
  });
  group('Discovery', () {
    final foods = [
      food(id: 'b', name: 'Soup', price: 80),
      food(id: 'a', name: 'Rice', price: 50),
      food(id: 'c', name: 'Cake', price: 30, available: false),
    ];
    test(
      'combines query, budget, availability, category and saved filters',
      () {
        const filter = DiscoveryFilter(
          maxPrice: 50,
          availableOnly: true,
          savedOnly: true,
          category: 'Lunch',
        );
        expect(filter.count, 4);
        expect(
          filter
              .apply(foods, query: ' RICE kitchen ', savedIds: {'a'})
              .map((f) => f.documentId),
          ['a'],
        );
        expect(filter.apply(foods, savedIds: {}), isEmpty);
      },
    );
    test('sorts without mutating source', () {
      expect(
        const DiscoveryFilter(sort: MealSort.priceHigh)
            .apply(foods)
            .map((f) => f.documentId),
        ['b', 'a', 'c'],
      );
      expect(
        const DiscoveryFilter(sort: MealSort.priceLow)
            .apply(foods)
            .first
            .documentId,
        'c',
      );
      expect(const DiscoveryFilter().apply(foods).first.name, 'Cake');
      expect(foods.first.documentId, 'b');
    });
    test(
      'ties use stable document IDs',
      () => expect(
        const DiscoveryFilter(sort: MealSort.priceLow)
            .apply([food(id: 'b'), food(id: 'a')])
            .map((f) => f.documentId),
        ['a', 'b'],
      ),
    );
  });
  group('Saved snapshots', () {
    test('round trip retains totals and dates', () {
      final p = SavedMealPlan.fromJson(savedPlan().toJson());
      expect(p.toJson(), savedPlan().toJson());
      expect(p.totalCentavos, 9000);
      expect(p.remainingCentavos, 1000);
      expect(SavedMealPlan.dayKey(DateTime(2026, 2, 3)), '2026-02-03');
      expect(() => p.meals.clear(), throwsUnsupportedError);
    });
    for (final patch in <Map<String, dynamic>>[
      {'version': 2},
      {'day': '2026-02-30'},
      {'budgetCentavos': 8999},
      {'meals': []},
      {'budgetCentavos': 0},
    ]) {
      test(
        'rejects invalid snapshot $patch',
        () => expect(
          () => SavedMealPlan.fromJson({...savedPlan().toJson(), ...patch}),
          throwsFormatException,
        ),
      );
    }
    test('rejects duplicate meals and invalid slots', () {
      final json = savedPlan().toJson();
      final meals = json['meals'] as List;
      expect(
        () => SavedMealPlan.fromJson({
          ...json,
          'meals': [meals.first, meals.first],
        }),
        throwsFormatException,
      );
      expect(
        () => SavedMeal.fromJson({
          ...meals.first as Map<String, dynamic>,
          'slot': 'midnight',
        }),
        throwsFormatException,
      );
    });
  });
}
