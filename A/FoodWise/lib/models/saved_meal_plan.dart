import '../services/meal_planner_service.dart';

class SavedMeal {
  const SavedMeal({
    required this.id,
    required this.name,
    required this.business,
    required this.priceCentavos,
    required this.slot,
  });
  final String id, name, business, slot;
  final int priceCentavos;
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'business': business,
    'priceCentavos': priceCentavos,
    'slot': slot,
  };
  factory SavedMeal.fromJson(Map<String, dynamic> json) {
    final price = json['priceCentavos'];
    if (price is! int ||
        price < 0 ||
        json['id'] is! String ||
        json['name'] is! String ||
        json['business'] is! String ||
        !{'breakfast', 'lunch', 'dinner', 'snack'}.contains(json['slot'])) {
      throw const FormatException('Invalid saved meal');
    }
    if ((json['id'] as String).trim().isEmpty ||
        (json['name'] as String).trim().isEmpty) {
      throw const FormatException('Saved meal identity is missing');
    }
    return SavedMeal(
      id: json['id'],
      name: json['name'],
      business: json['business'],
      priceCentavos: price,
      slot: json['slot'],
    );
  }
}

class SavedMealPlan {
  const SavedMealPlan({
    required this.day,
    required this.savedAt,
    required this.budgetCentavos,
    required this.meals,
  });
  final String day;
  final DateTime savedAt;
  final int budgetCentavos;
  final List<SavedMeal> meals;
  int get totalCentavos =>
      meals.fold(0, (sum, meal) => sum + meal.priceCentavos);
  int get remainingCentavos => budgetCentavos - totalCentavos;
  static String dayKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  factory SavedMealPlan.capture(
    MealPlan plan,
    DateTime date,
    String firstSlot,
    String secondSlot,
  ) => SavedMealPlan(
    day: dayKey(date),
    savedAt: DateTime.now().toUtc(),
    budgetCentavos: plan.budgetCentavos,
    meals: [
      for (final (meal, slot) in [
        (plan.first, firstSlot),
        (plan.second, secondSlot),
      ])
        SavedMeal(
          id: meal.id,
          name: meal.name,
          business: meal.business,
          priceCentavos: MealPlannerService.centavos(meal.price),
          slot: slot,
        ),
    ],
  );
  Map<String, dynamic> toJson() => {
    'version': 1,
    'day': day,
    'savedAt': savedAt.toIso8601String(),
    'budgetCentavos': budgetCentavos,
    'meals': meals.map((m) => m.toJson()).toList(),
  };
  factory SavedMealPlan.fromJson(Map<String, dynamic> json) {
    final date = DateTime.tryParse(json['day']?.toString() ?? '');
    final savedAt = DateTime.tryParse(json['savedAt']?.toString() ?? '');
    final budget = json['budgetCentavos'];
    if (json['version'] != 1 ||
        date == null ||
        dayKey(date) != json['day'] ||
        savedAt == null ||
        budget is! int ||
        budget < 1 ||
        budget > 10000000 ||
        json['meals'] is! List) {
      throw const FormatException('Invalid saved plan');
    }
    final meals = (json['meals'] as List)
        .map((m) => SavedMeal.fromJson(Map<String, dynamic>.from(m as Map)))
        .toList();
    final plan = SavedMealPlan(
      day: json['day'],
      savedAt: savedAt,
      budgetCentavos: budget,
      meals: List.unmodifiable(meals),
    );
    if (meals.length != 2 ||
        meals[0].id == meals[1].id ||
        plan.totalCentavos > budget) {
      throw const FormatException('Invalid saved combination');
    }
    return plan;
  }
}
