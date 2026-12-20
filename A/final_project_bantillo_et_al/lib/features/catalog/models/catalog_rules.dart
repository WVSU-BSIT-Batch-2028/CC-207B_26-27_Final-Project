// Browse rules in plain Dart (no widgets, no Supabase) so they can be unit
// tested (customer redesign, Phase 1):
//   * BrowseCategory  the icon row: Gowns, Long Gowns, Suits, Bearer, Kids,
//                     Adult; each one sets the type or age-group filter
//   * PriceRange      the price chips in the filter sheet
//   * AvailabilityTag the small tag on product cards
//
// OWNER: Member 1.

import 'package:orange150_rental/features/catalog/models/item_filter.dart';
import 'package:orange150_rental/shared/models/item.dart';

/// One shortcut in the category row.
enum BrowseCategory {
  /// "Gowns" = gowns and long gowns.
  gowns('Gowns', types: {ItemType.gown, ItemType.longGown}),

  /// "Dress" = dresses (type added in migration 0020).
  dress('Dress', types: {ItemType.dress}),

  /// "Suit" = suits and bearer outfits.
  suit('Suit', types: {ItemType.suit, ItemType.bearer}),

  /// Age group kids.
  kids('Kids', ageGroup: AgeGroup.kids),

  /// Age group adult.
  adults('Adults', ageGroup: AgeGroup.adult);

  const BrowseCategory(this.label, {this.types, this.ageGroup});

  /// Tab text.
  final String label;

  /// The types this tab shows (type tabs only).
  final Set<ItemType>? types;

  /// The age group this tab shows (age tabs only).
  final AgeGroup? ageGroup;

  /// The Browse filter for this tab. Tabs are single-choice (Figma Home
  /// page), so the filter holds only this tab's criterion.
  ItemFilter get filter => ItemFilter(types: types, ageGroup: ageGroup);
}

/// Which sizes the size filters show for the chosen age group.
abstract final class SizeRules {
  /// Kids' sizes for Kids, adult sizes for Adults, all sizes (no repeats)
  /// when no age group is chosen.
  static List<String> sizesFor(
    Map<AgeGroup, List<String>> byAge,
    AgeGroup? ageGroup,
  ) {
    if (ageGroup != null) return byAge[ageGroup] ?? const [];
    return {for (final list in byAge.values) ...list}.toList()..sort();
  }

  /// [filter] with [ageGroup] set (null = all ages); a chosen size that
  /// the new age group does not have is cleared.
  static ItemFilter withAgeGroup(
    ItemFilter filter,
    AgeGroup? ageGroup,
    Map<AgeGroup, List<String>> byAge,
  ) {
    var next = ageGroup == null
        ? filter.copyWith(clearAgeGroup: true)
        : filter.copyWith(ageGroup: ageGroup);
    final size = next.size;
    if (size != null && !sizesFor(byAge, ageGroup).contains(size)) {
      next = next.copyWith(clearSize: true);
    }
    return next;
  }
}

/// Price chips in the filter sheet.
enum PriceRange {
  /// Below 1,500.
  under1500('Under ₱1,500', null, 1499.99),

  /// 1,500 to 3,000.
  from1500To3000('₱1,500 – ₱3,000', 1500, 3000),

  /// 3,000 to 5,000.
  from3000To5000('₱3,000 – ₱5,000', 3000, 5000),

  /// Above 5,000.
  over5000('Over ₱5,000', 5000.01, null);

  const PriceRange(this.label, this.min, this.max);

  /// Chip text.
  final String label;

  /// Lowest price in the range (null = no lower limit).
  final double? min;

  /// Highest price in the range (null = no upper limit).
  final double? max;

  /// The range matching [filter]'s prices, or null for "Any price".
  static PriceRange? of(ItemFilter filter) {
    for (final range in values) {
      if (range.min == filter.minPrice && range.max == filter.maxPrice) {
        return range;
      }
    }
    return null;
  }
}

/// The small tag on a product card.
enum AvailabilityTag {
  /// The customer filtered by event date and this item is free then.
  availableOnYourDate('Available on your date'),

  /// Most of the next [AvailabilityRules.lookAheadDays] days are booked.
  fewDatesLeft('Few dates left');

  const AvailabilityTag(this.label);

  /// Tag text.
  final String label;
}

/// When to show which tag.
abstract final class AvailabilityRules {
  /// How far ahead "Few dates left" looks.
  static const int lookAheadDays = 30;

  /// "Few dates left" when at least this many of those days are booked
  /// (half of the month).
  static const int fewDatesThreshold = 15;

  /// The tag for an item, or null for no tag. Results of a date search
  /// are all free on that date, so they get "Available on your date".
  static AvailabilityTag? tagFor({
    required bool searchedByDate,
    required int busyDays,
  }) {
    if (searchedByDate) return AvailabilityTag.availableOnYourDate;
    if (busyDays >= fewDatesThreshold) return AvailabilityTag.fewDatesLeft;
    return null;
  }
}
