import '../models/ai_result.dart';

/// Explicit, deterministic request parsing. Independent of Flutter and ML so
/// negation/exclusion behavior can be regression-tested without native plugins.
class FoodWiseRequestParser {
  FoodWiseAiResult parse(String request) {
    final excluded = _extractExcludedFoods(request);
    final labels = _extractExplicit(request, excludedFoods: excluded.toSet());
    return FoodWiseAiResult(
      request: request,
      detectedLabels: labels,
      aiSuggestions: const [],
      restrictionsToConfirm: labels
          .where(
            (l) => l.startsWith('allergy_') || l.startsWith('restriction_'),
          )
          .toList(),
      excludedFoods: excluded,
      requestedFoods: _extractRequestedFoods(
        request,
        excludedFoods: excluded.toSet(),
        detectedLabels: labels,
      ),
    );
  }

  static const Map<String, String> _words = {
    'chicken': r'chicken|manok',
    'fish': r'fish|isda',
    'vegetables': r'vegetables?|veggies|gulay',
    'rice': r'rice|kanin',
    'noodles': r'noodles?|pancit|ramen|pasta|mami',
    'egg': r'eggs?|itlog',
    'fruit': r'fruits?|prutas',
    'spicy': r'spicy|chilli|chili|maanghang|hot sauce',
    'dairy': r'dairy|milk|gatas|cheese|keso|butter|cream',
    'peanuts': r'peanuts?|mani|groundnuts?',
    'seafood': r'seafood|shellfish|shrimp|prawns?|hipon|lamang dagat|fish|isda',
    'gluten': r'gluten|wheat|trigo',
  };

  /// Expanded terms for direct food exclusions. Seafood is deliberately
  /// separate from fish so "no fish" does not automatically reject shellfish.
  static const Map<String, String> _excludedFoodWords = {
    'chicken': r'chicken|manok',
    'fish': r'fish|isda|bangus|tilapia|salmon|tuna|sardines?|anchovies?|mackerel|cod',
    'vegetables': r'vegetables?|veggies|gulay|salad|carrots?|tomatoes?|potatoes?|cabbage|lettuce|broccoli|spinach|pechay|kangkong|eggplant|talong|okra|squash|kalabasa|sitaw|ampalaya',
    'rice': r'rice|kanin|sinangag|silog|tapsilog|longsilog|hotsilog|fried rice|garlic rice',
    'noodles': r'noodles?|pancit|ramen|pasta|mami|spaghetti|sotanghon|bihon|misua|udon|soba|macaroni',
    'egg': r'eggs?|itlog|mayonnaise|mayo|albumin|egg white|egg yolk|egg powder',
    'fruit': r'fruits?|prutas|banana|mango|apple|orange|pineapple|papaya|watermelon|melon|grapes?|strawberr(y|ies)|avocado',
    'spicy': r'spicy|chilli|chili|maanghang|hot sauce|sriracha|cayenne|jalapeno|siling labuyo|siling haba',
    'dairy': r'dairy|milk|gatas|cheese|keso|butter|cream|yogurt|yoghurt|whey|casein|lactose|buttermilk|ghee',
    'peanuts': r'peanuts?|mani|groundnuts?|peanut butter|peanut sauce',
    'seafood': r'seafood|shellfish|shrimp|prawns?|hipon|crab|lobster|oyster|mussel|clam|scallop|squid|octopus|lamang dagat|lamang-dagat',
    'gluten': r'gluten|wheat|trigo|barley|rye|triticale|malt|seitan|semolina|durum|bulgur|couscous',
  };

  static const Map<String, String> _meals = {
    'meal_breakfast': r'breakfast|almusal|umaga|this morning',
    'meal_lunch': r'lunch|tanghalian|midday|noon',
    'meal_dinner': r'dinner|supper|hapunan|tonight|gabi',
    'meal_snack': r'snack|merienda|meryenda',
  };

  static const String _negate =
      r'(?:no|not|without|avoid|exclude|skip|leave out|do not want|dont want|do not eat|dont eat|do not like|dont like|walang|ayoko ng|ayaw ko ng|hindi ako kumakain ng|hindi|wag|pakiwasan|bawal)';

  static const String _restriction =
      r'doctor|medical|strict|must|require|restriction|dietary restriction|kailangan|bawal sa diet';

  String _normalizeForRules(String text) {
    var result = text.toLowerCase().replaceAll('ÃƒÂ¢Ã¢â€šÂ¬Ã¢â€žÂ¢', "'");
    result = result
        .replaceAll("don't", 'dont')
        .replaceAll("won't", 'wont')
        .replaceAll("can't", 'cant');
    result = result.replaceAll(RegExp(r'[.;!?]'), ' but ');
    result = result.replaceAll(RegExp(r'[^\w\s]'), ' ');
    return result.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  bool _has(String text, String pattern) =>
      RegExp(r'\b(?:' + pattern + r')\b').hasMatch(text);

  bool _explicitAvoid(String text, String pattern) {
    final expression = RegExp(
      r'\b' +
          _negate +
          r'\b' +
          r'(?:\s+(?:any|the|my|all|a|an|some|added|containing|include|add|put|use|eat|want|have|food|ingredients?)){0,3}' +
          r'\s+(?:' +
          pattern +
          r')\b',
    );
    final freePattern = RegExp(r'\b(?:' + pattern + r')\s+free\b');
    return expression.hasMatch(text) || freePattern.hasMatch(text);
  }

  bool _reportedAllergy(String text, String pattern) {
    final clauses = text.split(
      RegExp(
        r'\b(?:but|pero|however|and\s+(?:want|prefer|like|need)|at\s+gusto|gusto\s+ko|i\s+want|i\s+prefer)\b',
      ),
    );
    final allergyPattern = RegExp(
      r'\b(?:allerg(?:y|ies|ic)|allergic|allergically)\b',
    );
    final itemPattern = RegExp(r'\b(?:' + pattern + r')\b');
    for (final clause in clauses) {
      if (RegExp(
        r'\b(?:(?:not|no)\s+allerg|hindi(?:\s+ako)?\s+allerg|walang\s+allerg)',
      ).hasMatch(clause)) {
        continue;
      }
      for (final clue in allergyPattern.allMatches(clause)) {
        for (final item in itemPattern.allMatches(clause)) {
          final distance = clue.end <= item.start
              ? item.start - clue.end
              : (item.end <= clue.start ? clue.start - item.end : 0);
          if (distance <= 32) return true;
        }
      }
    }
    return false;
  }

  /// Extracts direct food exclusions independently from positive food likes.
  /// Examples: "I don't want chicken", "no chicken or fish", and
  /// "without eggs". A contrast/positive clause starts a new scope so
  /// "no chicken, but I like fish" does not reject fish.
  List<String> _extractExcludedFoods(String text) {
    var normalized = text.toLowerCase().replaceAll('ÃƒÂ¢Ã¢â€šÂ¬Ã¢â€žÂ¢', "'");
    normalized = normalized
        .replaceAll("don't", 'dont')
        .replaceAll("won't", 'wont')
        .replaceAll("can't", 'cant');

    // Keep coordinated exclusions together, but split clear new clauses.
    normalized = normalized.replaceAll(RegExp(r'[.;!?]'), ' | ');
    normalized = normalized.replaceAll(
      RegExp(
        r',\s*(?=(?:i\s+(?:want|like|prefer|need|would\s+like)|gusto\s+ko|mas\s+gusto|prefer|want|like)\b)',
      ),
      ' | ',
    );
    normalized = normalized.replaceAll(RegExp(r'[^\w\s|]'), ' ');
    normalized = normalized.replaceAll(RegExp(r'\s+'), ' ').trim();

    final clauses = normalized.split(
      RegExp(r'\b(?:but|however|except|instead|although|though|pero)\b|\|'),
    );
    final negationPattern = RegExp(
      r'\b(?:no|not|without|avoid|exclude|skip|leave\s+out|do\s+not\s+want|dont\s+want|do\s+not\s+eat|dont\s+eat|do\s+not\s+like|dont\s+like|walang|ayoko\s+ng|ayaw\s+ko\s+ng|hindi\s+ako\s+kumakain\s+ng|hindi|wag|pakiwasan|bawal)\b',
    );
    final positiveBoundary = RegExp(
      r'\b(?:i\s+(?:want|like|prefer|need|would\s+like)|gusto\s+ko(?:\s+ng)?|mas\s+gusto\s+ko(?:\s+ng)?|okay\s+with|fine\s+with)\b',
    );
    final excluded = <String>{};

    for (final clause in clauses) {
      for (final negation in negationPattern.allMatches(clause)) {
        var tail = clause.substring(negation.end);

        // "Not allergic to peanuts" is an allergy denial, not a food exclusion.
        if ({'not', 'no', 'hindi', 'walang'}.contains(negation.group(0)) &&
            RegExp(r'^\s+(?:ako\s+)?allerg').hasMatch(tail)) {
          continue;
        }

        final positiveStart = positiveBoundary.firstMatch(tail);
        if (positiveStart != null) {
          tail = tail.substring(0, positiveStart.start);
        }
        for (final entry in _excludedFoodWords.entries) {
          if (_has(tail, entry.value)) {
            excluded.add(entry.key);
          }
        }
      }

      // Also recognize phrases such as "chicken-free" after punctuation
      // normalization has converted the hyphen to a space.
      for (final entry in _excludedFoodWords.entries) {
        if (RegExp(r'\b(?:' + entry.value + r')\s+free\b').hasMatch(clause)) {
          excluded.add(entry.key);
        }
      }
    }

    return excluded.toList()..sort();
  }

  /// Finds positive food requests separately from exclusions.
  ///
  /// This is intentionally conservative for foods that are also common
  /// allergens: an allergy statement or an allergy denial is not treated as
  /// a request to eat that food.
  List<String> _extractRequestedFoods(
    String text, {
    required Set<String> excludedFoods,
    required List<String> detectedLabels,
  }) {
    const preferenceLabels = <String, String>{
      'pref_chicken': 'chicken',
      'pref_fish': 'fish',
      'pref_vegetables': 'vegetables',
      'pref_rice': 'rice',
      'pref_noodles': 'noodles',
      'pref_egg': 'egg',
      'pref_fruit': 'fruit',
    };

    final requested = <String>{
      for (final entry in preferenceLabels.entries)
        if (detectedLabels.contains(entry.key)) entry.value,
    };

    final normalized = _normalizeForRules(text);
    const flexibleFoods = <String, String>{
      'spicy': r'spicy|chilli|chili|maanghang|hot sauce|sriracha',
      'dairy': r'dairy|milk|gatas|cheese|keso|butter|cream|yogurt|yoghurt',
      'peanuts': r'peanuts?|mani|groundnuts?|peanut butter|peanut sauce',
      'seafood': r'seafood|shellfish|shrimp|prawns?|hipon|crab|lobster|oyster|mussel|clam|scallop|squid|octopus|lamang dagat',
      'gluten': r'gluten|wheat|trigo|barley|rye|malt|seitan|bread|flour',
    };
    final positiveIntent = RegExp(
      r'\b(?:i\s+(?:want|like|prefer|crave|need)|i\s+am\s+craving|'
      r'looking\s+for|gusto\s+ko(?:\s+ng)?|mas\s+gusto\s+ko(?:\s+ng)?|'
      r'craving|with|containing|include|add)\b',
    );
    final allergyDenial = RegExp(r'\b(?:not|no)\s+allerg\w*\b');

    for (final entry in flexibleFoods.entries) {
      if (excludedFoods.contains(entry.key) ||
          _reportedAllergy(normalized, entry.value)) {
        continue;
      }

      final foodMatches = RegExp(r'\b(?:' + entry.value + r')\b')
          .allMatches(normalized);
      for (final foodMatch in foodMatches) {
        final start = (foodMatch.start - 64)
            .clamp(0, normalized.length)
            .toInt();
        final prefix = normalized.substring(start, foodMatch.start);
        final nearby = normalized.substring(
          foodMatch.start,
          (foodMatch.end + 28).clamp(0, normalized.length).toInt(),
        );

        // "I'm not allergic to peanuts" is not an instruction to include
        // peanuts. A later explicit "I want peanuts" can still be recognized.
        final deniedAllergyNearby =
            allergyDenial.hasMatch(prefix) && !positiveIntent.hasMatch(prefix);
        if (deniedAllergyNearby) continue;

        if (positiveIntent.hasMatch(prefix) ||
            foodMatch.start <= 12 ||
            positiveIntent.hasMatch(nearby)) {
          requested.add(entry.key);
          break;
        }
      }
    }

    return requested.toList()..sort();
  }

  bool _allergyOnlyMention(String text, String foodPattern) {
    final clauses = text.split(RegExp(r'\b(?:but|pero|however)\b'));
    final relevant = clauses.where((clause) => _has(clause, foodPattern));
    return relevant.isNotEmpty &&
        relevant.every(
          (clause) =>
              _has(clause, r'allerg\w*') &&
              !_has(clause, r'want|prefer|like|craving|gusto'),
        );
  }

  List<String> _extractExplicit(
    String text, {
    Set<String> excludedFoods = const <String>{},
  }) {
    final normalized = _normalizeForRules(text);
    final found = <String>{};

    for (final entry in _meals.entries) {
      if (_has(normalized, entry.value)) found.add(entry.key);
    }
    if (_has(normalized, r'vegan|plant based')) {
      found.add('diet_vegan');
    } else if (_has(normalized, r'vegetarian|meat free')) {
      found.add('diet_vegetarian');
    }
    if (_has(
      normalized,
      r'affordable|cheap|inexpensive|budget|murang|mura|tipid|sulit',
    )) {
      found.add('budget_friendly');
    }
    if (_has(
      normalized,
      r'filling|satisfying|satisfied|hearty|nakakabusog|busog|substantial',
    )) {
      found.add('filling');
    }

    const avoid = {
      'spicy': 'avoid_spicy',
      'dairy': 'avoid_dairy',
      'peanuts': 'avoid_peanuts',
      'seafood': 'avoid_seafood',
      'egg': 'avoid_egg',
      'gluten': 'avoid_gluten',
    };
    for (final entry in avoid.entries) {
      final pattern = entry.key == 'seafood'
          ? _excludedFoodWords['seafood']!
          : _words[entry.key]!;
      if (_explicitAvoid(normalized, pattern)) {
        found.add(entry.value);
      }
    }

    const allergies = {
      'peanuts': 'allergy_peanuts',
      'dairy': 'allergy_dairy',
      'seafood': 'allergy_seafood',
      'egg': 'allergy_egg',
      'gluten': 'allergy_gluten',
    };
    for (final entry in allergies.entries) {
      if (_reportedAllergy(normalized, _words[entry.key]!)) {
        found.add(entry.value);
      }
    }
    if (_has(normalized, _words['gluten']!) && _has(normalized, _restriction)) {
      found.add('restriction_gluten');
      found.remove('avoid_gluten');
    }

    const preferences = {
      'chicken': 'pref_chicken',
      'fish': 'pref_fish',
      'vegetables': 'pref_vegetables',
      'rice': 'pref_rice',
      'noodles': 'pref_noodles',
      'egg': 'pref_egg',
      'fruit': 'pref_fruit',
    };
    for (final entry in preferences.entries) {
      if (!excludedFoods.contains(entry.key) &&
          _has(normalized, _words[entry.key]!) &&
          !_allergyOnlyMention(normalized, _words[entry.key]!)) {
        found.add(entry.value);
      }
    }

    if (found.contains('avoid_egg') || found.contains('allergy_egg')) {
      found.remove('pref_egg');
    }
    if (found.contains('avoid_seafood') || found.contains('allergy_seafood')) {
      found.remove('pref_fish');
    }
    if (found.contains('diet_vegan')) {
      found.removeAll({'pref_chicken', 'pref_fish', 'pref_egg'});
    }
    if (found.contains('diet_vegetarian')) {
      found.removeAll({'pref_chicken', 'pref_fish'});
    }
    return found.toList()..sort();
  }
}
