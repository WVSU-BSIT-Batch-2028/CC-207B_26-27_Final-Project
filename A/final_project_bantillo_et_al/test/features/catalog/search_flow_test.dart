// Figma search flow: recent searches and typing suggestions.
// Run with: flutter test test/features/catalog

import 'package:flutter_test/flutter_test.dart';

import 'package:orange150_rental/features/catalog/screens/search_screen.dart';
import 'package:orange150_rental/features/catalog/services/recent_searches.dart';
import 'package:orange150_rental/shared/models/item.dart';

void main() {
  group('RecentSearches.withAdded', () {
    test('newest first, no case-insensitive duplicates', () {
      final list = RecentSearches.withAdded(['Suit', 'Red gown'], 'red GOWN');
      expect(list, ['red GOWN', 'Suit']);
    });

    test('keeps at most max and ignores blank text', () {
      var list = <String>[];
      for (var i = 0; i < 12; i++) {
        list = RecentSearches.withAdded(list, 'q$i');
      }
      expect(list.length, RecentSearches.max);
      expect(list.first, 'q11');
      expect(RecentSearches.withAdded(list, '  '), same(list));
    });
  });

  group('SearchScreen.suggestionsFor', () {
    const items = [
      Item(
        id: '1',
        name: 'Red Ballgown',
        type: ItemType.gown,
        ageGroup: AgeGroup.adult,
        size: 'M',
        price: 2400,
      ),
      Item(
        id: '2',
        name: 'Red Ballgown',
        type: ItemType.gown,
        ageGroup: AgeGroup.adult,
        size: 'S',
        price: 2400,
      ),
      Item(
        id: '3',
        name: 'Black Suit',
        type: ItemType.suit,
        ageGroup: AgeGroup.adult,
        size: '40',
        price: 1800,
      ),
    ];

    test('distinct item names and type labels containing the text', () {
      expect(SearchScreen.suggestionsFor('ball', items), ['Red Ballgown']);
      expect(SearchScreen.suggestionsFor('suit', items), [
        'Black Suit',
        'Suit',
      ]);
      expect(SearchScreen.suggestionsFor(' ', items), isEmpty);
    });
  });
}
