import 'package:flutter/material.dart';

/// Shared category symbols. Keep constants so Flutter can tree-shake icons.
abstract final class FoodWiseIcons {
  static const spin = Icons.shuffle_rounded;
  static const filter = Icons.tune_rounded;
  static const sort = Icons.swap_vert_rounded;
  static const provider = Icons.storefront_rounded;

  static IconData category(String label) {
    final text = label.trim().toLowerCase();
    if (text.contains('fruit') || text.contains('prutas')) {
      return Icons.apple_rounded;
    }
    if (text.contains('vegetable') ||
        text.contains('vegan') ||
        text.contains('vegetarian') ||
        text.contains('gulay')) {
      return Icons.eco_rounded;
    }
    if (text.contains('noodle') ||
        text.contains('pasta') ||
        text.contains('pancit')) {
      return Icons.ramen_dining_rounded;
    }
    if (text.contains('rice') || text.contains('kanin')) {
      return Icons.rice_bowl_rounded;
    }
    if (text.contains('breakfast') || text.contains('almusal')) {
      return Icons.egg_alt_rounded;
    }
    if (text.contains('coffee') ||
        text.contains('tea') ||
        text.contains('cafe')) {
      return Icons.local_cafe_rounded;
    }
    if (text.contains('drink') || text.contains('beverage')) {
      return Icons.local_drink_rounded;
    }
    if (text.contains('dessert') || text.contains('cake')) {
      return Icons.cake_rounded;
    }
    if (text.contains('snack') ||
        text.contains('merienda') ||
        text.contains('bread')) {
      return Icons.bakery_dining_rounded;
    }
    return Icons.restaurant_menu_rounded;
  }
}
