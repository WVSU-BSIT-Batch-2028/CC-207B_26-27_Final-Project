// Search/filter options for the Browse screen. Private to the catalog
// feature (other features should not import it).
//
// Customer redesign: adds a price RANGE (min + max) chosen with chips in
// the filter bottom sheet, and copyWith / activeCount for the sheet and
// the filter badge.
//
// OWNER: Member 1.

import 'package:orange150_rental/features/catalog/models/keyword_tags.dart';
import 'package:orange150_rental/shared/models/item.dart';

/// Criteria passed to CatalogService.searchItems.
class ItemFilter {
  /// Creates a filter. Every field is optional; empty means "any".
  const ItemFilter({
    this.query = '',
    this.type,
    this.types,
    this.ageGroup,
    this.size,
    this.minPrice,
    this.maxPrice,
    this.eventDate,
    this.style,
    this.color,
    this.material,
    this.sleeve,
  });

  /// Style ("Type" dropdown under the search bar, e.g. Ballgown), matched
  /// from the item's name and description like [color].
  final KeywordTag? style;

  /// Color, material and sleeve type: matched from the item's name and
  /// description (keyword_tags.dart), since items have no such columns.
  final KeywordTag? color;

  /// See [color].
  final KeywordTag? material;

  /// See [color].
  final KeywordTag? sleeve;

  /// Free-text search on name/description.
  final String query;

  /// Gown, long gown, suit or bearer.
  final ItemType? type;

  /// Any of these types (a Browse tab, e.g. Suit = suit or bearer).
  final Set<ItemType>? types;

  /// Kids or adult.
  final AgeGroup? ageGroup;

  /// Size label.
  final String? size;

  /// Lower price limit in pesos (inclusive).
  final double? minPrice;

  /// Upper price limit in pesos (inclusive).
  final double? maxPrice;

  /// Only show items free on this event date.
  final DateTime? eventDate;

  /// How many filters (not counting the search text) are switched on.
  /// Shown as a badge on the filter icon.
  int get activeCount => [
    type,
    ageGroup,
    size,
    minPrice ?? maxPrice,
    eventDate,
    style,
    color,
    material,
    sleeve,
  ].where((value) => value != null).length;

  /// Copy with some fields changed. Because null means "keep", use the
  /// clear* flags to remove a filter.
  ItemFilter copyWith({
    String? query,
    ItemType? type,
    bool clearType = false,
    Set<ItemType>? types,
    bool clearTypes = false,
    AgeGroup? ageGroup,
    bool clearAgeGroup = false,
    String? size,
    bool clearSize = false,
    double? minPrice,
    double? maxPrice,
    bool clearPrice = false,
    DateTime? eventDate,
    bool clearEventDate = false,
    KeywordTag? style,
    bool clearStyle = false,
    KeywordTag? color,
    bool clearColor = false,
    KeywordTag? material,
    bool clearMaterial = false,
    KeywordTag? sleeve,
    bool clearSleeve = false,
  }) {
    return ItemFilter(
      query: query ?? this.query,
      type: clearType ? null : (type ?? this.type),
      types: clearTypes ? null : (types ?? this.types),
      ageGroup: clearAgeGroup ? null : (ageGroup ?? this.ageGroup),
      size: clearSize ? null : (size ?? this.size),
      minPrice: clearPrice ? null : (minPrice ?? this.minPrice),
      maxPrice: clearPrice ? null : (maxPrice ?? this.maxPrice),
      eventDate: clearEventDate ? null : (eventDate ?? this.eventDate),
      style: clearStyle ? null : (style ?? this.style),
      color: clearColor ? null : (color ?? this.color),
      material: clearMaterial ? null : (material ?? this.material),
      sleeve: clearSleeve ? null : (sleeve ?? this.sleeve),
    );
  }

  /// The same search text with every filter removed (the sheet's Reset).
  ItemFilter reset() => ItemFilter(query: query);

  /// How many FUNNEL-sheet categories are on: type, age group, price and
  /// event date. (Size and the keyword dropdowns only narrow the results.)
  int get funnelCount => [
    type,
    ageGroup,
    minPrice ?? maxPrice,
    eventDate,
  ].where((value) => value != null).length;

  /// The search bar only searches: once a funnel category is on, the typed
  /// [searchText] is ignored and the funnel decides the results. The
  /// dropdowns under the search bar (size, type, color, material, sleeve)
  /// narrow either one. With no funnel category on, the text is used.
  ItemFilter forSearch(String searchText) =>
      copyWith(query: funnelCount > 0 ? '' : searchText);

  /// This filter without the dropdowns under the search bar: the "base"
  /// items whose types, colors, sizes... the dropdowns offer.
  ItemFilter withoutDropdowns() => copyWith(
    clearSize: true,
    clearStyle: true,
    clearColor: true,
    clearMaterial: true,
    clearSleeve: true,
  );

  /// True when [item] passes every set criterion except [eventDate]
  /// (checked by the database). Used by CatalogService.searchItems.
  bool matches(Item item) {
    final q = query.trim().toLowerCase();
    if (q.isNotEmpty &&
        !item.name.toLowerCase().contains(q) &&
        !item.description.toLowerCase().contains(q) &&
        !item.type.label.toLowerCase().contains(q)) {
      return false;
    }
    // A type filter means its whole group (Gowns = gown + long gown...).
    if (type != null && item.type.tab != type!.tab) return false;
    if (types != null && !types!.contains(item.type)) return false;
    if (ageGroup != null && item.ageGroup != ageGroup) return false;
    final s = size?.trim().toLowerCase() ?? '';
    if (s.isNotEmpty && item.size.toLowerCase() != s) return false;
    if (minPrice != null && item.price < minPrice!) return false;
    if (maxPrice != null && item.price > maxPrice!) return false;
    if (style != null && !style!.matches(item)) return false;
    if (color != null && !color!.matches(item)) return false;
    if (material != null && !material!.matches(item)) return false;
    if (sleeve != null && !sleeve!.matches(item)) return false;
    return true;
  }
}
