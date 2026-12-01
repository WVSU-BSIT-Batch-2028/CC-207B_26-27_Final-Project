import 'package:flutter/material.dart';

import 'foodwise_icons.dart';

import '../foodwise_theme.dart';
import '../models/food.dart';
import '../screens/food_detail_screen.dart';
import '../services/student_food_controller.dart';
import 'food_browse_widgets.dart';

/// Provider groups use catalog identity details, never invented review metrics.
class ProviderMeals extends StatelessWidget {
  const ProviderMeals({
    super.key,
    required this.foods,
    required this.controller,
  });
  final List<Food> foods;
  final StudentFoodController controller;
  @override
  Widget build(BuildContext context) {
    final groups = <String, List<Food>>{};
    for (final food in foods) {
      final key = '${food.businessName}\u0000${food.businessAddress}';
      (groups[key] ??= []).add(food);
    }
    return Column(
      children: [
        for (final meals in groups.values)
          _ProviderSection(meals: meals, controller: controller),
      ],
    );
  }
}

class _ProviderSection extends StatelessWidget {
  const _ProviderSection({required this.meals, required this.controller});
  final List<Food> meals;
  final StudentFoodController controller;
  void _open(BuildContext context) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => Scaffold(
        appBar: AppBar(title: Text(meals.first.businessName)),
        body: FoodWisePage(
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                '${meals.length} meals matching your browse filters',
                style: FoodWiseTypography.body,
              ),
              const SizedBox(height: 16),
              FoodGrid(foods: meals, controller: controller),
            ],
          ),
        ),
      ),
    ),
  );
  @override
  Widget build(BuildContext context) {
    final minimum = meals.map((f) => f.price).reduce((a, b) => a < b ? a : b);
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: FoodWiseColors.border),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InkWell(
                onTap: () => _open(context),
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: FoodWiseColors.paleOrange,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Icon(
                          FoodWiseIcons.provider,
                          color: FoodWiseColors.deepOrange,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              meals.first.businessName,
                              style: FoodWiseTypography.sectionTitle,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${meals.length} matching meals · From ₱${minimum.toStringAsFixed(0)}',
                              style: FoodWiseTypography.caption,
                            ),
                            if (meals.first.businessAddress.trim().isNotEmpty)
                              Text(
                                meals.first.businessAddress,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: FoodWiseTypography.caption,
                              ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              LayoutBuilder(
                builder: (context, constraints) {
                  final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
                  return SizedBox(
                    height: 210 + (scale > 1 ? (scale - 1) * 100 : 0),
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: meals.take(5).length,
                      separatorBuilder: (_, _) => const SizedBox(width: 12),
                      itemBuilder: (context, index) {
                        final meal = meals[index];
                        return SizedBox(
                          width: constraints.maxWidth < 180
                              ? constraints.maxWidth
                              : 180,
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => FoodDetailScreen(
                                    food: meal,
                                    controller: controller,
                                  ),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(14),
                                    child: SizedBox(
                                      height: 112,
                                      width: double.infinity,
                                      child: FoodImage(
                                        url: meal.imageUrl,
                                        fallbackIcon: FoodWiseIcons.category(
                                          meal.categoryName,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    '₱${meal.price.toStringAsFixed(2)}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      color: FoodWiseColors.deepOrange,
                                    ),
                                  ),
                                  Text(
                                    meal.name,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: FoodWiseTypography.body,
                                  ),
                                  if (!meal.isAvailable)
                                    const Text(
                                      'Currently unavailable',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: FoodWiseColors.error,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  );
                },
              ),
              TextButton(
                onPressed: () => _open(context),
                child: Text('View ${meals.length} meals'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
