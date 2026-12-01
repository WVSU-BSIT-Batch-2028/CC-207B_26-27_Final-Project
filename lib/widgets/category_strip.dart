import 'package:flutter/material.dart';
import '../models/food_category.dart';

class FoodWiseCategoryStrip extends StatelessWidget {
  final List<FoodCategory> categories;
  final String? selectedCategory;
  final ValueChanged<String?> onSelected;

  const FoodWiseCategoryStrip({
    super.key,
    required this.categories,
    required this.selectedCategory,
    required this.onSelected,
  });

  static const Color orange = Color(0xFFFF7200);
  static const Color paleOrange = Color(0xFFFFE8D6);
  static const Color background = Color(0xFFFFF8F2);
  static const Color charcoal = Color(0xFF30251F);

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 180,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: categories.length + 1,
        separatorBuilder: (_, _) =>
            const SizedBox(width: 12),
        itemBuilder: (context, index) {
          if (index == 0) {
            return _buildCategory(
              name: 'All meals',
              selected: selectedCategory == null,
              onTap: () => onSelected(null),
              isAll: true,
            );
          }

          final category = categories[index - 1];

          return _buildCategory(
            name: category.name,
            imageUrl: category.imageUrl,
            alt: category.alt,
            selected: selectedCategory == category.name,
            onTap: () => onSelected(category.name),
          );
        },
      ),
    );
  }

  Widget _buildCategory({
    required String name,
    String? imageUrl,
    String? alt,
    required bool selected,
    required VoidCallback onTap,
    bool isAll = false,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 144,
        padding: const EdgeInsets.symmetric(
          horizontal: 10,
          vertical: 12,
        ),
        decoration: BoxDecoration(
          color: selected ? paleOrange : Colors.white,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 96,
              height: 96,
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: background,
                border: Border.all(
                  color: selected
                      ? orange
                      : const Color(0xFFF0DDD0),
                  width: selected ? 2.5 : 1.2,
                ),
              ),
              child: ClipOval(
                child: isAll
                    ? const Icon(
                        Icons.restaurant_menu_rounded,
                        color: orange,
                        size: 38,
                      )
                    : imageUrl != null &&
                            imageUrl.isNotEmpty
                        ? Image.network(
                            imageUrl,
                            fit: BoxFit.cover,
                            width: 92,
                            height: 92,
                            semanticLabel: alt ?? name,
                            errorBuilder: (_, _, _) =>
                                const Icon(
                                  Icons.restaurant_rounded,
                                  color: orange,
                                  size: 34,
                                ),
                          )
                        : const Icon(
                            Icons.restaurant_rounded,
                            color: orange,
                            size: 34,
                          ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              name,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: charcoal,
                fontSize: 14,
                fontWeight: selected
                    ? FontWeight.w700
                    : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}