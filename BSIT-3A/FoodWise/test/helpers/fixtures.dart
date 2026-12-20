import 'package:foodwise/models/food.dart';
import 'package:foodwise/models/ai_result.dart';
import 'package:foodwise/models/saved_meal_plan.dart';
import 'package:foodwise/services/meal_service.dart';

Map<String, dynamic> record({
  String id = 'a',
  String name = 'Rice bowl',
  double price = 50,
}) => {
  '_id': id,
  'name': name,
  'price': price,
  'isAvailable': true,
  'ingredients': 'rice, carrots',
  'containsAllergens': <String>[],
  'mayContainAllergens': <String>[],
  'allergenInfoProvided': true,
  'business': {'_id': 'seller', 'name': 'Campus kitchen'},
  'category': {'name': 'Lunch'},
  'mealType': 'main',
  'mealTimes': ['lunch', 'dinner'],
};
Food food({
  String id = 'a',
  String name = 'Rice bowl',
  double price = 50,
  bool available = true,
}) => Food.fromSanityJson({
  ...record(id: id, name: name, price: price),
  'isAvailable': available,
});
FoodWiseMeal meal({
  String id = 'a',
  String name = 'Rice bowl',
  double price = 50,
  Map<String, dynamic> overrides = const {},
}) => FoodWiseMeal.fromSanity({
  ...record(id: id, name: name, price: price),
  ...overrides,
})!;
FoodWiseAiResult request({
  List<String> labels = const [],
  List<String> excluded = const [],
  List<String> requested = const [],
}) => FoodWiseAiResult(
  request: '',
  detectedLabels: labels,
  aiSuggestions: const [],
  restrictionsToConfirm: const [],
  excludedFoods: excluded,
  requestedFoods: requested,
);
SavedMealPlan savedPlan({String day = '2026-12-01', int budget = 10000}) =>
    SavedMealPlan(
      day: day,
      savedAt: DateTime.utc(2026, 12, 1),
      budgetCentavos: budget,
      meals: const [
        SavedMeal(
          id: 'a',
          name: 'Rice',
          business: 'Kitchen',
          priceCentavos: 4000,
          slot: 'lunch',
        ),
        SavedMeal(
          id: 'b',
          name: 'Soup',
          business: 'Kitchen',
          priceCentavos: 5000,
          slot: 'dinner',
        ),
      ],
    );
