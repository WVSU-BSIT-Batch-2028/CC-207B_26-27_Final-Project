/// A tentative neural-network interpretation. Never automatically enforce it.
class FoodWiseAiSuggestion {
  const FoodWiseAiSuggestion({required this.label, required this.score});

  final String label;
  final double score;
}

class FoodWiseAiResult {
  const FoodWiseAiResult({
    required this.request,
    required this.detectedLabels,
    required this.aiSuggestions,
    required this.restrictionsToConfirm,
    this.excludedFoods = const <String>[],
    this.requestedFoods = const <String>[],
    this.modelError,
  });

  final String request;
  final List<String> detectedLabels;
  final List<FoodWiseAiSuggestion> aiSuggestions;
  final List<String> restrictionsToConfirm;

  /// Foods explicitly rejected in the current request. These are hard
  /// exclusions and must override likes or optional model suggestions.
  final List<String> excludedFoods;

  /// Foods positively requested in the current search. Used only to relax
  /// flexible saved preferences and eating patterns for this search.
  final List<String> requestedFoods;

  /// When set, explicit parsing still worked but the ML model was unavailable.
  final String? modelError;
}
