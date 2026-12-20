import 'meal_service.dart';

enum PlanPriority { lowestCost, moreVariety, fewerStops }

/// All arithmetic uses centavos to avoid floating-point budget errors.
class MealPlan {
  const MealPlan(this.first, this.second, this.budgetCentavos);
  final FoodWiseMeal first;
  final FoodWiseMeal second;
  final int budgetCentavos;
  int get totalCentavos =>
      MealPlannerService.centavos(first.price) +
      MealPlannerService.centavos(second.price);
  int get remainingCentavos => budgetCentavos - totalCentavos;
  bool get sameSeller =>
      first.businessId?.trim().isNotEmpty == true &&
      first.businessId == second.businessId;
  bool get differentCategories {
    final a = first.category.trim().toLowerCase();
    final b = second.category.trim().toLowerCase();
    const unknown = {'', 'not specified', 'uncategorized', 'unknown'};
    return !unknown.contains(a) && !unknown.contains(b) && a != b;
  }
}

class MealPlannerService {
  static int centavos(double pesos) => (pesos * 100).round();

  /// Meal-time eligibility must come from explicit seller metadata/category,
  /// never from a model inventing the type of a listing.
  static bool fitsSlot(FoodWiseMeal meal, String slot) {
    // A time tag describes timing, not whether a listing is a main meal.
    if ((slot == 'lunch' || slot == 'dinner') && meal.mealType != 'main') {
      return false;
    }
    if (meal.mealTimes.isNotEmpty) return meal.mealTimes.contains(slot);
    const terms = {
      'breakfast': ['breakfast', 'almusal'],
      'lunch': ['lunch', 'tanghalian'],
      'dinner': ['dinner', 'hapunan'],
      'snack': ['snack', 'snacks', 'merienda', 'meryenda'],
    };
    return (terms[slot] ?? []).any(
      (word) => RegExp(
        r'\b' + RegExp.escape(word) + r'\b',
        caseSensitive: false,
      ).hasMatch(meal.category),
    );
  }

  /// Enumerates feasible pairs and keeps the best [limit] for the priority. Ties use
  /// stable IDs. The same listing cannot fill both slots. No constraints relax.
  static List<MealPlan> plan({
    required List<FoodWiseMeal> eligibleMeals,
    required double budget,
    required String firstSlot,
    required String secondSlot,
    String? firstCategory,
    String? secondCategory,
    bool requireSellerMealTimes = true,
    String? fixedFirstId,
    String? fixedSecondId,
    int limit = 20,
    PlanPriority priority = PlanPriority.lowestCost,
  }) {
    if (!budget.isFinite || budget <= 0 || budget > 100000 || limit < 1) {
      throw ArgumentError('Enter a budget between ₱0.01 and ₱100,000.');
    }
    final cents = centavos(budget);
    if (cents < 1) throw ArgumentError('Budget must be at least one centavo.');
    if ((budget * 100 - cents).abs() > 0.000001) {
      throw ArgumentError('Use at most two decimal places.');
    }
    final unique = {for (final meal in eligibleMeals) meal.id: meal}.values
        .where(
          (m) =>
              m.price.isFinite &&
              m.price >= 0 &&
              (m.price * 100 - centavos(m.price)).abs() < 0.000001,
        )
        .toList();
    bool slot(FoodWiseMeal m, String name, String? category) => category != null
        ? m.category == category
        : !requireSellerMealTimes || fitsSlot(m, name);
    int byPrice(FoodWiseMeal a, FoodWiseMeal b) {
      final price = centavos(a.price).compareTo(centavos(b.price));
      return price != 0 ? price : a.id.compareTo(b.id);
    }

    final first =
        unique
            .where(
              (m) =>
                  slot(m, firstSlot, firstCategory) &&
                  (fixedFirstId == null || m.id == fixedFirstId),
            )
            .toList()
          ..sort(byPrice);
    final second =
        unique
            .where(
              (m) =>
                  slot(m, secondSlot, secondCategory) &&
                  (fixedSecondId == null || m.id == fixedSecondId),
            )
            .toList()
          ..sort(byPrice);
    final result = <MealPlan>[];
    int compare(MealPlan a, MealPlan b) {
      final preference = switch (priority) {
        PlanPriority.lowestCost => 0,
        PlanPriority.moreVariety =>
          (b.differentCategories ? 1 : 0) - (a.differentCategories ? 1 : 0),
        PlanPriority.fewerStops =>
          (b.sameSeller ? 1 : 0) - (a.sameSeller ? 1 : 0),
      };
      if (preference != 0) return preference;
      final price = a.totalCentavos.compareTo(b.totalCentavos);
      if (price != 0) return price;
      final id = a.first.id.compareTo(b.first.id);
      return id != 0 ? id : a.second.id.compareTo(b.second.id);
    }

    if (second.isEmpty) return result;
    for (final a in first) {
      final minimumTotal = centavos(a.price) + centavos(second.first.price);
      if (minimumTotal > cents ||
          (priority == PlanPriority.lowestCost &&
              result.length == limit &&
              minimumTotal > result.last.totalCentavos)) {
        break;
      }
      for (final b in second) {
        if (a.id == b.id) continue;
        final pair = MealPlan(a, b, cents);
        if (pair.totalCentavos > cents) break;
        // Later second-slot entries cannot improve this ordered candidate.
        if (result.length == limit && compare(pair, result.last) >= 0) {
          if (priority == PlanPriority.lowestCost) break;
          continue;
        }
        result.add(pair);
        result.sort(compare);
        if (result.length > limit) result.removeLast();
      }
    }
    return result;
  }
}
