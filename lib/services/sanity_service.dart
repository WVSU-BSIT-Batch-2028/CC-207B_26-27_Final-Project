import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/food.dart';

class SanityService {
  static const String projectId = String.fromEnvironment(
    'SANITY_PROJECT_ID',
    defaultValue: 'qc02mkxm',
  );

  static const String dataset = String.fromEnvironment(
    'SANITY_DATASET',
    defaultValue: 'production',
  );

  static const String apiVersion = String.fromEnvironment(
    'SANITY_API_VERSION',
    defaultValue: '2025-02-19',
  );

  static const int _pageSize = 100;
  static const int _maxPages = 100;

  static const Duration _timeout = Duration(seconds: 20);

  static Future<List<Map<String, dynamic>>> fetchFoodItemRecords({
    String language = 'en',
    bool availableOnly = false,
  }) async {
    if (projectId.isEmpty || dataset.isEmpty) {
      throw StateError('Missing Sanity project configuration.');
    }

    if (language.trim().isEmpty) {
      throw ArgumentError('A language code is required.');
    }

    final records = <Map<String, dynamic>>[];
    final seen = <String>{};

    for (var page = 0; page < _maxPages; page++) {
      final start = page * _pageSize;
      final end = start + _pageSize;

      final availabilityFilter = availableOnly ? '&& isAvailable == true' : '';

      final query =
          '''
*[
  _type == "foodItem" &&
  language == \$language
  $availabilityFilter
]
| order(_id asc) [$start...$end] {
  _id,
  name,
  description,
  price,
  isAvailable,
  ingredients,
  containsAllergens,
  mayContainAllergens,
  allergenInfoProvided,
  allergenNotes,
  caloriesKcal,
  nutritionSource,
  mealTimes,
  mealType,
  portionDescription,
  riceIncluded,
  lastVerifiedAt,

  "imageUrl": image.asset->url,

  "business": business->{
    _id,
    name,
    address,
    contactInfo
  },

  "category": category->{
    _id,
    name,
    "imageUrl": image.asset->url
  }
}
''';

      final uri = Uri.https(
        '$projectId.apicdn.sanity.io',
        '/v$apiVersion/data/query/$dataset',
        {'query': query, r'$language': jsonEncode(language.trim())},
      );

      final response = await http
          .get(uri, headers: const {'Accept': 'application/json'})
          .timeout(_timeout);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception(
          'Sanity request failed: HTTP ${response.statusCode}. '
          'Check your project ID, dataset, and API configuration.',
        );
      }

      final decoded = jsonDecode(response.body);

      if (decoded is! Map || decoded['result'] is! List) {
        throw const FormatException('Unexpected Sanity API response format.');
      }

      final result = decoded['result'] as List;

      for (final value in result) {
        if (value is! Map) continue;

        final record = Map<String, dynamic>.from(value);
        final id = record['_id']?.toString() ?? '';

        if (id.isNotEmpty && seen.add(id)) {
          records.add(record);
        }
      }

      if (result.length < _pageSize) {
        return records;
      }

      if (page == _maxPages - 1) {
        throw StateError(
          'FoodWise has exceeded the supported Sanity pagination limit.',
        );
      }
    }

    return records;
  }

  static Future<List<Food>> fetchFoodItems({String language = 'en'}) async {
    final records = await fetchFoodItemRecords(language: language);

    return records.map(Food.fromSanityJson).toList();
  }
}
