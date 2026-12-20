import 'package:flutter_test/flutter_test.dart';
import 'package:foodwise/services/request_parser.dart';
import 'package:foodwise/services/hybrid_suggestions.dart';
import 'package:foodwise/services/meal_service.dart';
import 'package:foodwise/services/dietary_preference_service.dart';
import 'package:foodwise/services/meal_eligibility_service.dart';

import 'helpers/fixtures.dart';

void main() {
  group('Request interpretation', () {
    for (final entry in {
      'chicken': 'pref_chicken',
      'rice': 'pref_rice',
      'noodles': 'pref_noodles',
      'gulay': 'pref_vegetables',
      'itlog': 'pref_egg',
    }.entries) {
      test(
        'recognizes ${entry.key}',
        () => expect(
          FoodWiseRequestParser().parse('I want ${entry.key}').detectedLabels,
          contains(entry.value),
        ),
      );
    }
    test('explicit exclusions beat preferences', () {
      final parsed = FoodWiseRequestParser().parse('No chicken, I want rice');
      expect(parsed.excludedFoods, contains('chicken'));
      expect(parsed.detectedLabels, isNot(contains('pref_chicken')));
      expect(parsed.requestedFoods, contains('rice'));
    });
    test(
      'allergy reports require confirmation and denial is not a food request',
      () {
        final parser = FoodWiseRequestParser();
        expect(
          parser.parse('I am allergic to peanuts').restrictionsToConfirm,
          contains('allergy_peanuts'),
        );
        final denied = parser.parse('I am not allergic to peanuts');
        expect(denied.detectedLabels, isNot(contains('allergy_peanuts')));
        expect(denied.requestedFoods, isNot(contains('peanuts')));
      },
    );
    test(
      'empty request is empty',
      () => expect(FoodWiseRequestParser().parse('  ').detectedLabels, isEmpty),
    );
    for (final entry in {
      'under 75': 75.0,
      'PHP 1,000.50': 1000.50,
      '50 pesos': 50.0,
      'hanggang 100': 100.0,
    }.entries) {
      test(
        'extracts budget ${entry.key}',
        () => expect(FoodWiseMealService.extractBudget(entry.key), entry.value),
      );
    }
    test(
      'does not invent a budget',
      () => expect(FoodWiseMealService.extractBudget('chicken lunch'), isNull),
    );
  });
  group('Hybrid suggestions', () {
    test('never invents safety restrictions or overrides exclusions', () {
      expect(
        HybridSuggestions.select(
          parsed: request(excluded: ['chicken']),
          labels: [
            'allergy_peanuts',
            'pref_chicken',
            'budget_friendly',
            'filling',
          ],
          scores: [1, 1, 1, 1],
          threshold: .75,
        ),
        isEmpty,
      );
    });
    test('threshold, ordering, top three and vocabulary coverage', () {
      final labels = [
        'meal_lunch',
        'pref_rice',
        'diet_vegan',
        'meal_snack',
        'pref_fruit',
      ];
      final scores = [.8, .9, .95, .85, .2];
      expect(
        HybridSuggestions.select(
          parsed: request(),
          labels: labels,
          scores: scores,
          threshold: .75,
        ).map((s) => s.label),
        ['diet_vegan', 'pref_rice', 'meal_snack'],
      );
      expect(
        HybridSuggestions.select(
          parsed: request(),
          labels: labels,
          scores: scores,
          threshold: .75,
          vocabularyCoverage: .49,
        ),
        isEmpty,
      );
    });
    test('rejects malformed output', () {
      expect(
        () => HybridSuggestions.select(
          parsed: request(),
          labels: ['pref_rice'],
          scores: [],
          threshold: .75,
        ),
        throwsFormatException,
      );
      expect(
        () => HybridSuggestions.select(
          parsed: request(),
          labels: ['pref_rice'],
          scores: [double.nan],
          threshold: .75,
        ),
        throwsFormatException,
      );
    });
  });
  group('Meal eligibility and ranking', () {
    test('unavailable and invalid records are ignored', () {
      for (final patch in [
        {'isAvailable': false},
        {'_id': ''},
        {'price': -1},
        {'name': ''},
      ]) {
        expect(FoodWiseMeal.fromSanity({...record(), ...patch}), isNull);
      }
    });
    test('malformed allergen data is not complete information', () {
      expect(
        meal(overrides: {'containsAllergens': 'broken'})
            .hasCompleteIngredientInfo,
        isFalse,
      );
      expect(
        meal(
          overrides: {
            'containsAllergens': ['mystery'],
          },
        ).hasCompleteIngredientInfo,
        isFalse,
      );
    });
    test(
      'allergies exclude contains, cross-contact and missing information',
      () {
        final meals = [
          meal(id: 'safe'),
          meal(
            id: 'contains',
            overrides: {
              'containsAllergens': ['peanuts'],
            },
          ),
          meal(
            id: 'contact',
            overrides: {
              'mayContainAllergens': ['peanuts'],
            },
          ),
          meal(id: 'unknown', overrides: {'ingredients': ''}),
        ];
        final exclusions = <MealExclusion>[];
        final ranked = FoodWiseMealService.rank(
          meals: meals,
          interpretation: request(),
          savedLabels: {'allergy_peanuts'},
          exclusions: exclusions,
        );
        expect(ranked.map((m) => m.meal.id), ['safe']);
        expect(exclusions.length, 3);
        expect(ranked.single.needsIngredientVerification, isTrue);
      },
    );
    test(
      'explicit request relaxes flexible avoidance but never strict exclusion',
      () {
        final milk = meal(
          overrides: {
            'ingredients': 'milk, rice',
            'containsAllergens': ['milk'],
          },
        );
        final interpretation = request(requested: ['dairy']);
        expect(
          FoodWiseMealService.rank(
            meals: [milk],
            interpretation: interpretation,
            savedLabels: {'avoid_dairy'},
          ),
          hasLength(1),
        );
        expect(
          FoodWiseMealService.rank(
            meals: [milk],
            interpretation: interpretation,
            savedLabels: {'avoid_dairy'},
            savedAlwaysExcludeLabels: {'avoid_dairy'},
          ),
          isEmpty,
        );
        expect(
          FoodWiseMealService.rank(
            meals: [milk],
            interpretation: interpretation,
            savedLabels: {'allergy_dairy'},
          ),
          isEmpty,
        );
      },
    );
    test('requested foods must all match and budget is inclusive', () {
      final meals = [
        meal(id: 'rice'),
        meal(id: 'chicken', name: 'Chicken rice', price: 60),
        meal(id: 'costly', name: 'Chicken rice', price: 61),
      ];
      expect(
        FoodWiseMealService.rank(
          meals: meals,
          interpretation: request(requested: ['chicken', 'rice']),
          budget: 60,
        ).map((m) => m.meal.id),
        ['chicken'],
      );
    });
    test('saved likes reorder without excluding other meals', () {
      final ranked = FoodWiseMealService.rank(
        meals: [
          meal(id: 'rice'),
          meal(id: 'chicken', name: 'Chicken', price: 80),
        ],
        interpretation: request(),
        savedLabels: {'pref_chicken'},
      );
      expect(ranked.map((m) => m.meal.id), ['chicken', 'rice']);
    });
    test('vegan allows plant milk and rejects animal ingredients', () {
      final meals = [
        meal(id: 'plant', overrides: {'ingredients': 'oat milk, rice'}),
        meal(id: 'animal', overrides: {'ingredients': 'chicken broth, rice'}),
      ];
      expect(
        MealEligibilityService.eligibleMeals(
          meals,
          const DietaryPreferences(labels: {'diet_vegan'}),
        ).map((m) => m.id),
        ['plant'],
      );
    });
    test('preference groups keep strict and flexible policies separate', () {
      const p = DietaryPreferences(
        labels: {
          'pref_rice',
          'allergy_egg',
          'diet_vegan',
          'avoid_dairy',
          'avoid_spicy',
        },
        alwaysExcludeLabels: {'avoid_dairy'},
      );
      expect(p.safetyRestrictions, {'allergy_egg'});
      expect(p.flexibleAvoidances, {'avoid_spicy'});
      expect(p.likedFoods, {'pref_rice'});
      expect(p.dietaryPatterns, {'diet_vegan'});
    });
  });
}
