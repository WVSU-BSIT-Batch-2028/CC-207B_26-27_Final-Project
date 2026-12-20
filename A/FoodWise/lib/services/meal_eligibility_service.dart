import 'ai_service.dart';
import 'dietary_preference_service.dart';
import 'meal_service.dart';

class MealEligibilityReport {
  const MealEligibilityReport(this.meals, this.exclusions);
  final List<FoodWiseMeal> meals;
  final List<MealExclusion> exclusions;
}

/// One eligibility path for random selection and combined-budget planning.
/// Ranking also enforces these constraints for the assistant.
class MealEligibilityService {
  static List<FoodWiseMeal> eligibleMeals(
    List<FoodWiseMeal> meals,
    DietaryPreferences preferences,
  ) {
    return FoodWiseMealService.rank(
      meals: meals,
      interpretation: const FoodWiseAiResult(
        request: '',
        detectedLabels: [],
        aiSuggestions: [],
        restrictionsToConfirm: [],
      ),
      savedLabels: preferences.labels,
      savedAlwaysExcludeLabels: preferences.alwaysExcludeLabels,
    ).map((match) => match.meal).toList();
  }

  static Future<List<FoodWiseMeal>> loadEligibleMeals() async {
    return (await loadReport()).meals;
  }

  static Future<MealEligibilityReport> loadReport() async {
    final preferences = await DietaryPreferenceService.load().timeout(
      const Duration(seconds: 20),
    );
    final meals = await FoodWiseMealService.fetchAvailableMeals();
    final exclusions = <MealExclusion>[];
    final eligible = FoodWiseMealService.rank(
      meals: meals,
      interpretation: const FoodWiseAiResult(
        request: '',
        detectedLabels: [],
        aiSuggestions: [],
        restrictionsToConfirm: [],
      ),
      savedLabels: preferences.labels,
      savedAlwaysExcludeLabels: preferences.alwaysExcludeLabels,
      exclusions: exclusions,
    );
    return MealEligibilityReport(
      eligible.map((match) => match.meal).toList(),
      exclusions,
    );
  }
}
