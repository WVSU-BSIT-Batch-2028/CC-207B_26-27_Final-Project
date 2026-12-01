import 'food.dart';

enum MealSort { name, priceLow, priceHigh }

/// Discovery filters are separate from the saved dietary recommendation policy.
class DiscoveryFilter {
  const DiscoveryFilter({
    this.maxPrice,
    this.category,
    this.availableOnly = false,
    this.savedOnly = false,
    this.sort = MealSort.name,
  });
  final double? maxPrice;
  final String? category;
  final bool availableOnly;
  final bool savedOnly;
  final MealSort sort;

  int get count =>
      (maxPrice == null ? 0 : 1) +
      (category == null ? 0 : 1) +
      (availableOnly ? 1 : 0) +
      (savedOnly ? 1 : 0);

  List<Food> apply(
    List<Food> foods, {
    String query = '',
    Set<String> savedIds = const {},
  }) {
    final words = query
        .trim()
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty);
    final result = foods.where((f) {
      final text = '${f.name} ${f.categoryName} ${f.businessName}'
          .toLowerCase();
      return words.every(text.contains) &&
          (category == null || f.categoryName == category) &&
          (maxPrice == null || f.price <= maxPrice!) &&
          (!availableOnly || f.isAvailable) &&
          (!savedOnly || savedIds.contains(f.documentId));
    }).toList();
    result.sort((a, b) {
      final order = switch (sort) {
        MealSort.name => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        MealSort.priceLow => a.price.compareTo(b.price),
        MealSort.priceHigh => b.price.compareTo(a.price),
      };
      return order != 0 ? order : a.documentId.compareTo(b.documentId);
    });
    return result;
  }
}
