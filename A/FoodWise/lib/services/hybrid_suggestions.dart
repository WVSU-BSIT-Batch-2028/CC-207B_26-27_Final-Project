import '../models/ai_result.dart';

/// Shared production suggestion policy, also used by offline evaluation.
class HybridSuggestions {
  static const Set<String> _softLabels = {
    'meal_breakfast',
    'meal_lunch',
    'meal_dinner',
    'meal_snack',
    'pref_chicken',
    'pref_fish',
    'pref_vegetables',
    'pref_rice',
    'pref_noodles',
    'pref_egg',
    'pref_fruit',
    'diet_vegetarian',
    'diet_vegan',
    'budget_friendly',
    'filling',
  };

  /// Preference labels that can be suggested by the model. A matching direct
  /// exclusion always takes priority over these positive labels.
  static const Map<String, String> _preferenceFoods = {
    'pref_chicken': 'chicken',
    'pref_fish': 'fish',
    'pref_vegetables': 'vegetables',
    'pref_rice': 'rice',
    'pref_noodles': 'noodles',
    'pref_egg': 'egg',
    'pref_fruit': 'fruit',
  };

  static List<FoodWiseAiSuggestion> select({
    required FoodWiseAiResult parsed,
    required List<String> labels,
    required List<double> scores,
    required double threshold,
    double vocabularyCoverage = 1,
  }) {
    if (labels.length != scores.length || scores.any((s) => !s.isFinite)) {
      throw const FormatException('Invalid model output');
    }
    if (vocabularyCoverage < 0.5) return [];
    final suggestions = <FoodWiseAiSuggestion>[];
    for (var i = 0; i < labels.length; i++) {
      final label = labels[i];
      if (scores[i] < threshold ||
          !_softLabels.contains(label) ||
          parsed.detectedLabels.contains(label)) {
        continue;
      }
      if (_skipUnsupportedSuggestion(
        label,
        parsed.detectedLabels,
        excludedFoods: parsed.excludedFoods.toSet(),
      )) {
        continue;
      }
      suggestions.add(FoodWiseAiSuggestion(label: label, score: scores[i]));
    }
    suggestions.sort((a, b) => b.score.compareTo(a.score));
    return suggestions.take(3).toList();
  }

  static bool _skipUnsupportedSuggestion(
    String label,
    List<String> explicit, {
    Set<String> excludedFoods = const <String>{},
  }) {
    final suggestedFood = _preferenceFoods[label];
    if (suggestedFood != null && excludedFoods.contains(suggestedFood)) {
      return true;
    }

    // These are dependable only when the user actually requests them.
    // Prevents the observed false 'budget_friendly' guess for breakfast.
    if (label == 'budget_friendly' || label == 'filling') return true;

    final known = explicit.toSet();
    if (label.startsWith('meal_') &&
        known.any((item) => item.startsWith('meal_'))) {
      return true;
    }
    if (label.startsWith('pref_') &&
        known.any((item) => item.startsWith('pref_'))) {
      return true;
    }
    if (label.startsWith('diet_') &&
        known.any((item) => item.startsWith('diet_'))) {
      return true;
    }

    if (label == 'pref_egg' &&
        (known.contains('avoid_egg') ||
            known.contains('allergy_egg') ||
            known.contains('diet_vegan'))) {
      return true;
    }
    if (label == 'pref_fish' &&
        (known.contains('avoid_seafood') ||
            known.contains('allergy_seafood') ||
            known.contains('diet_vegan') ||
            known.contains('diet_vegetarian'))) {
      return true;
    }
    if (label == 'pref_chicken' &&
        (known.contains('diet_vegan') || known.contains('diet_vegetarian'))) {
      return true;
    }
    if (label == 'diet_vegan' &&
        known.any({'pref_egg', 'pref_fish', 'pref_chicken'}.contains)) {
      return true;
    }
    if (label == 'diet_vegetarian' &&
        known.any({'pref_fish', 'pref_chicken'}.contains)) {
      return true;
    }
    return false;
  }
}
