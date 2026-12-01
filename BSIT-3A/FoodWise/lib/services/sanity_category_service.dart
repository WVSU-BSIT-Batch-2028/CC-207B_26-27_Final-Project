import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/food_category.dart';
import 'sanity_service.dart';

class SanityCategoryService {
  // Sanity project ID and dataset supplied for FoodWise.
  // These are public project identifiers, not API secrets.
  static const String projectId = SanityService.projectId;
  static const String dataset = SanityService.dataset;
  static const String apiVersion = SanityService.apiVersion;

  static const String _query = r"""
*[_type == "category" && !(_id in path("drafts.**"))] | order(name asc) {
  _id,
  name,
  description,
  "imageUrl": image.asset->url,
  "alt": image.alt
}
""";

  static Future<List<FoodCategory>> fetchCategories() async {
    final uri = Uri.https(
      '$projectId.api.sanity.io',
      '/v$apiVersion/data/query/$dataset',
      {'query': _query},
    );

    final response = await http
        .get(
          uri,
          headers: const {'Accept': 'application/json'},
        )
        .timeout(const Duration(seconds: 15));

    if (response.statusCode != 200) {
      throw Exception(
        'Sanity category request failed (${response.statusCode}). '
        'Check that the dataset is publicly readable and the schema query matches.',
      );
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map || decoded['result'] is! List) {
      throw const FormatException('Unexpected Sanity query response.');
    }

    final records = decoded['result'] as List;
    return records
        .whereType<Map>()
        .map(
          (record) => FoodCategory.fromJson(
            Map<String, dynamic>.from(record),
          ),
        )
        .where((category) => category.name.isNotEmpty)
        .toList(growable: false);
  }
}
