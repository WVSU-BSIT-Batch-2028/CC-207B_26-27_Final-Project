// Unit tests for the Browse rules (customer redesign, Phase 1): category
// toggles, price ranges, availability tags and the filter badge count.
// Run with: flutter test test/features/catalog

import 'package:flutter_test/flutter_test.dart';

import 'package:orange150_rental/features/catalog/models/catalog_rules.dart';
import 'package:orange150_rental/features/catalog/models/item_filter.dart';
import 'package:orange150_rental/features/catalog/models/keyword_tags.dart';
import 'package:orange150_rental/shared/models/item.dart';

void main() {
  group('BrowseCategory', () {
    test('each tab filters on its own criterion only', () {
      expect(BrowseCategory.gowns.filter.types, {
        ItemType.gown,
        ItemType.longGown,
      });
      expect(BrowseCategory.dress.filter.types, {ItemType.dress});
      expect(BrowseCategory.suit.filter.types, {
        ItemType.suit,
        ItemType.bearer,
      });
      expect(BrowseCategory.kids.filter.ageGroup, AgeGroup.kids);
      expect(BrowseCategory.kids.filter.types, isNull);
    });
  });

  group('ItemFilter.matches', () {
    const bearer = Item(
      id: 'b',
      name: 'Ring Bearer Set',
      type: ItemType.bearer,
      ageGroup: AgeGroup.kids,
      size: '6',
      price: 900,
    );
    test('Suit tab includes bearer outfits', () {
      expect(BrowseCategory.suit.filter.matches(bearer), isTrue);
      expect(BrowseCategory.dress.filter.matches(bearer), isFalse);
    });
    test('a type filter covers its group (Suit = suit + bearer)', () {
      expect(const ItemFilter(type: ItemType.suit).matches(bearer), isTrue);
      expect(const ItemFilter(type: ItemType.gown).matches(bearer), isFalse);
      expect(ItemType.longGown.tab, ItemType.gown);
      expect(ItemType.tabs.map((t) => t.tabLabel), ['Gowns', 'Dress', 'Suit']);
    });

    test('query, size and price', () {
      expect(const ItemFilter(query: 'bearer').matches(bearer), isTrue);
      expect(const ItemFilter(query: 'gown').matches(bearer), isFalse);
      expect(const ItemFilter(size: '6').matches(bearer), isTrue);
      expect(const ItemFilter(maxPrice: 800).matches(bearer), isFalse);
    });
  });

  test('once a filter is on, the search text is ignored', () {
    const searching = ItemFilter(query: 'ballgown');
    // No filters: the text is searched.
    expect(searching.forSearch('ballgown').query, 'ballgown');
    // A filter on: the text no longer matters.
    final filtered = searching
        .copyWith(ageGroup: AgeGroup.kids)
        .forSearch('ballgown');
    expect(filtered.query, '');
    expect(filtered.ageGroup, AgeGroup.kids);
    // Clearing every filter searches the text again.
    expect(filtered.reset().forSearch('ballgown').query, 'ballgown');
  });

  group('keyword filters (name and description)', () {
    const gown = Item(
      id: 'g',
      name: 'Red Gold adult Longtrain Gown',
      type: ItemType.gown,
      ageGroup: AgeGroup.adult,
      size: 'M',
      price: 8000,
      description: 'Redgold satin gown, off shoulder design',
    );
    KeywordTag tag(List<KeywordTag> list, String label) =>
        list.firstWhere((t) => t.label == label);

    test('words match at the start of a word, any case', () {
      expect(tag(KeywordTags.colors, 'Red').matches(gown), isTrue);
      expect(tag(KeywordTags.colors, 'Gold').matches(gown), isTrue);
      expect(tag(KeywordTags.colors, 'Blue').matches(gown), isFalse);
      expect(tag(KeywordTags.materials, 'Satin').matches(gown), isTrue);
      expect(tag(KeywordTags.sleeves, 'Off-shoulder').matches(gown), isTrue);
      expect(tag(KeywordTags.sleeves, 'Tube').matches(gown), isFalse);
      // "red" inside "tailored" is not the color red.
      const suit = Item(
        id: 's',
        name: 'Tailored Black Suit',
        type: ItemType.suit,
        ageGroup: AgeGroup.adult,
        size: 'L',
        price: 2000,
      );
      expect(tag(KeywordTags.colors, 'Red').matches(suit), isFalse);
    });

    test('the Type dropdown matches styles like Ballgown and Long train', () {
      expect(tag(KeywordTags.styles, 'Long train').matches(gown), isTrue);
      expect(tag(KeywordTags.styles, 'Ballgown').matches(gown), isFalse);
      const ballgown = Item(
        id: 'b',
        name: 'Teal Tulle Ruffled Ballgown',
        type: ItemType.gown,
        ageGroup: AgeGroup.adult,
        size: 'M',
        price: 5000,
      );
      expect(tag(KeywordTags.styles, 'Ballgown').matches(ballgown), isTrue);
      expect(tag(KeywordTags.materials, 'Ruffled').matches(ballgown), isTrue);
      expect(tag(KeywordTags.colors, 'Teal').matches(ballgown), isTrue);
    });

    test('dropdowns only offer what the searched items have', () {
      const suit = Item(
        id: 's',
        name: "Kids' Royal Blue Caped Prince Suit",
        type: ItemType.suit,
        ageGroup: AgeGroup.kids,
        size: '4-6',
        price: 2000,
      );
      // Searching "gown": gown styles only, no Prince suit.
      final gownTypes = KeywordTags.presentIn(KeywordTags.styles, [gown]);
      expect(gownTypes.map((t) => t.label), contains('Long train'));
      expect(gownTypes.map((t) => t.label), isNot(contains('Prince suit')));
      // Searching "suit": suit styles.
      final suitTypes = KeywordTags.presentIn(KeywordTags.styles, [suit]);
      expect(suitTypes.map((t) => t.label), contains('Prince suit'));
      expect(suitTypes.map((t) => t.label), isNot(contains('Long train')));
      // The current choice always stays in the list.
      final kept = KeywordTags.presentIn(KeywordTags.styles, [
        suit,
      ], selected: tag(KeywordTags.styles, 'Ballgown'));
      expect(kept.map((t) => t.label), contains('Ballgown'));
    });

    test('dropdown picks keep the search; funnel categories replace it', () {
      final red = ItemFilter(color: tag(KeywordTags.colors, 'Red'));
      expect(red.forSearch('gown').query, 'gown');
      expect(
        red.copyWith(ageGroup: AgeGroup.adult).forSearch('gown').query,
        '',
      );
      final base = red.copyWith(size: 'M').withoutDropdowns();
      expect(base.color, isNull);
      expect(base.size, isNull);
    });

    test('dropdowns and funnel filters combine: all must fit', () {
      final f = ItemFilter(
        color: tag(KeywordTags.colors, 'Red'),
        sleeve: tag(KeywordTags.sleeves, 'Off-shoulder'),
        ageGroup: AgeGroup.adult,
      );
      expect(f.matches(gown), isTrue);
      expect(f.copyWith(ageGroup: AgeGroup.kids).matches(gown), isFalse);
      expect(
        f.copyWith(material: tag(KeywordTags.materials, 'Lace')).matches(gown),
        isFalse,
      );
    });
  });

  group('SizeRules', () {
    const byAge = {
      AgeGroup.kids: ['4-6', '6-8'],
      AgeGroup.adult: ['M', 'S'],
    };

    test('sizes follow the age group; all ages shows every size', () {
      expect(SizeRules.sizesFor(byAge, AgeGroup.kids), ['4-6', '6-8']);
      expect(SizeRules.sizesFor(byAge, AgeGroup.adult), ['M', 'S']);
      expect(SizeRules.sizesFor(byAge, null), ['4-6', '6-8', 'M', 'S']);
    });

    test('switching age group clears a size that no longer fits', () {
      const adultM = ItemFilter(ageGroup: AgeGroup.adult, size: 'M');
      final kids = SizeRules.withAgeGroup(adultM, AgeGroup.kids, byAge);
      expect(kids.ageGroup, AgeGroup.kids);
      expect(kids.size, isNull);
      // All ages keeps it (M is still offered).
      expect(SizeRules.withAgeGroup(adultM, null, byAge).size, 'M');
    });
  });

  group('PriceRange', () {
    test('of() finds the chip matching the filter prices', () {
      final filter = const ItemFilter().copyWith(
        minPrice: 1500,
        maxPrice: 3000,
      );
      expect(PriceRange.of(filter), PriceRange.from1500To3000);
      expect(PriceRange.of(const ItemFilter()), isNull);
    });

    test('open-ended ranges', () {
      final over = const ItemFilter().copyWith(minPrice: 5000.01);
      expect(PriceRange.of(over), PriceRange.over5000);
    });
  });

  group('AvailabilityRules.tagFor', () {
    test('date search results are available on that date', () {
      expect(
        AvailabilityRules.tagFor(searchedByDate: true, busyDays: 0),
        AvailabilityTag.availableOnYourDate,
      );
    });

    test('few dates left from 15 busy days in the next 30', () {
      expect(
        AvailabilityRules.tagFor(searchedByDate: false, busyDays: 15),
        AvailabilityTag.fewDatesLeft,
      );
      expect(
        AvailabilityRules.tagFor(searchedByDate: false, busyDays: 14),
        isNull,
      );
    });
  });

  test('activeCount and reset', () {
    final filter = const ItemFilter(
      query: 'ivory',
    ).copyWith(type: ItemType.gown, size: 'M', minPrice: 1500, maxPrice: 3000);
    expect(filter.activeCount, 3); // type, size, price (search not counted)
    final reset = filter.reset();
    expect(reset.activeCount, 0);
    expect(reset.query, 'ivory');
  });
}
