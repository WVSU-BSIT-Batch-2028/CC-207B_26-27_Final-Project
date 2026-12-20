import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:foodwise/services/sanity_service.dart';
import 'package:foodwise/services/sanity_category_service.dart';
import 'package:foodwise/services/meal_service.dart';

import 'helpers/fixtures.dart';

void main() {
  test('catalog paginates, deduplicates IDs and encodes language', () async {
    var calls = 0;
    final result = await http.runWithClient(
      () => SanityService.fetchFoodItemRecords(
        language: ' fil ',
        availableOnly: true,
      ),
      () => MockClient((request) async {
        expect(request.url.queryParameters[r'$language'], '"fil"');
        expect(
          request.url.queryParameters['query'],
          contains('isAvailable == true'),
        );
        final page = calls++;
        expect(
          request.url.queryParameters['query'],
          contains(page == 0 ? '[0...100]' : '[100...200]'),
        );
        return http.Response(
          jsonEncode({
            'result': page == 0
                ? List.generate(100, (i) => record(id: '$i'))
                : [record(id: '99'), record(id: '100')],
          }),
          200,
        );
      }),
    );
    expect(calls, 2);
    expect(result, hasLength(101));
  });
  test(
    'rejects blank language before networking',
    () => expect(
      SanityService.fetchFoodItemRecords(language: ' '),
      throwsArgumentError,
    ),
  );
  for (final response in [
    http.Response('unavailable', 503),
    http.Response('{}', 200),
    http.Response('not json', 200),
  ]) {
    test(
      'catalog rejects HTTP or malformed response ${response.statusCode}/${response.body}',
      () async {
        await http.runWithClient(
          () => expectLater(
            SanityService.fetchFoodItemRecords(),
            throwsA(isA<Exception>()),
          ),
          () => MockClient((_) async => response),
        );
      },
    );
  }
  test('available meal loader drops unusable records', () async {
    final result = await http.runWithClient(
      () => FoodWiseMealService.fetchAvailableMeals(),
      () => MockClient(
        (_) async => http.Response(
          jsonEncode({
            'result': [
              record(),
              {...record(id: 'b'), 'isAvailable': false},
              {...record(id: 'c'), 'price': -1},
            ],
          }),
          200,
        ),
      ),
    );
    expect(result.map((m) => m.id), ['a']);
  });
  test('categories skip non-records and blank names', () async {
    final result = await http.runWithClient(
      () => SanityCategoryService.fetchCategories(),
      () => MockClient(
        (_) async => http.Response(
          jsonEncode({
            'result': [
              null,
              {'_id': 'blank', 'name': ' '},
              {'_id': 'lunch', 'name': ' Lunch '},
            ],
          }),
          200,
        ),
      ),
    );
    expect(result.single.name, 'Lunch');
  });
  test('category errors propagate for retry UI', () async {
    await http.runWithClient(
      () => expectLater(
        SanityCategoryService.fetchCategories(),
        throwsA(isA<Exception>()),
      ),
      () => MockClient((_) async => http.Response('denied', 403)),
    );
  });
}
