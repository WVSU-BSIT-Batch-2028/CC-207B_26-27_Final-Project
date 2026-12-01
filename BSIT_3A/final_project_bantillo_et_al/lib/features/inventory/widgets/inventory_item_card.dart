// One item in the staff Inventory grid, Figma "Inventory": a cream photo
// area (the photo, or a hanger in a soft circle) with an edit pencil, then
// "TYPE · AGE GROUP", the name, the price with a size tag, a soft condition
// pill (dot + text, never color alone), the description and inclusions.
// The whole card is one tap target that opens the item form.
//
// Also here: the grid layout (2 columns on phones, 3 from 700 px, 4 from
// 1000 px, the same breakpoints as Browse) and its skeleton. Copied from
// the catalog layout on purpose: features never import each other.
//
// OWNER: Member 1.

import 'package:flutter/material.dart';

import 'package:orange150_rental/core/theme/app_colors.dart';
import 'package:orange150_rental/core/utils/formatters.dart';
import 'package:orange150_rental/core/widgets/skeleton_box.dart';
import 'package:orange150_rental/shared/models/item.dart';

/// Height of the cream photo area.
const double inventoryPhotoHeight = 192;

/// Fixed card height (photo + details), as in the design.
const double inventoryCardHeight = 480;

/// The grid layout for a grid [width] wide (without side padding).
SliverGridDelegate inventoryGridDelegate(double width) {
  final columns = width >= 1000
      ? 4
      : width >= 700
      ? 3
      : 2;
  return SliverGridDelegateWithFixedCrossAxisCount(
    crossAxisCount: columns,
    crossAxisSpacing: 16,
    mainAxisSpacing: 16,
    mainAxisExtent: inventoryCardHeight,
  );
}

/// Soft pill colors per condition: (background, dot, text). Text passes
/// WCAG AA on its background.
(Color, Color, Color) inventoryConditionColors(ItemCondition condition) =>
    switch (condition) {
      ItemCondition.available => (
        const Color(0xFFE8F0EB),
        const Color(0xFF537B69),
        const Color(0xFF3C6853),
      ),
      ItemCondition.cleaningRepair => (
        AppColors.pendingPill,
        AppColors.pendingDot,
        AppColors.pendingText,
      ),
      ItemCondition.retired => (
        const Color(0xFFEEEEEE),
        AppColors.neutralGrey,
        AppColors.neutralGrey,
      ),
    };

/// A grid card for one inventory item.
class InventoryItemCard extends StatelessWidget {
  /// Creates the card.
  const InventoryItemCard({super.key, required this.item, required this.onTap});

  /// The item.
  final Item item;

  /// Opens the item form (edit).
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final size = item.size.isEmpty ? 'No size' : item.size;
    final (pillBg, pillDot, pillText) = inventoryConditionColors(
      item.condition,
    );
    return Semantics(
      button: true,
      label:
          '${item.name}, ${item.type.label}, ${item.ageGroup.label}, size '
          '$size, ${Formatters.peso(item.price)}, ${item.condition.label}. '
          'Edit item.',
      excludeSemantics: true,
      child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: AppColors.cardBorder, width: 0.8),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: inventoryPhotoHeight,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (item.photoUrls.isNotEmpty)
                      Image.network(
                        item.photoUrls.first,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => _placeholder(),
                      )
                    else
                      _placeholder(),
                    // Edit pencil (part of the card's tap area).
                    Positioned(
                      top: 12,
                      right: 12,
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.9),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(
                          Icons.edit_outlined,
                          size: 16,
                          color: AppColors.inkDark,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                // Never overflows: long text is clipped at the card edge.
                child: SingleChildScrollView(
                  physics: const NeverScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${item.type.label} · ${item.ageGroup.label}'
                            .toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 12,
                          letterSpacing: 1.2,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        item.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.inkDark,
                          fontSize: 16,
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            Formatters.peso(item.price),
                            style: const TextStyle(
                              color: AppColors.inkDark,
                              fontSize: 18,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              border: Border.all(
                                color: AppColors.outlineSoft,
                                width: 0.8,
                              ),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              'Size $size',
                              style: const TextStyle(
                                color: AppColors.textMuted,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: pillBg,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: pillDot,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                item.condition.label,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: pillText, fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (item.description.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Text(
                          item.description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 14,
                            height: 1.6,
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      const Divider(height: 1, color: AppColors.rowDivider),
                      const SizedBox(height: 10),
                      const Text(
                        'Inclusions',
                        style: TextStyle(
                          color: AppColors.textOnSoft,
                          fontSize: 14,
                        ),
                      ),
                      Text(
                        item.inclusions.isEmpty
                            ? 'None'
                            : item.inclusions.join(', '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Shown when the item has no photo or it fails to load.
  Widget _placeholder() => ColoredBox(
    color: AppColors.panelHeader,
    child: Center(
      child: Container(
        width: 80,
        height: 80,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.4),
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white.withValues(alpha: 0.8)),
        ),
        child: const Icon(Icons.checkroom, size: 40, color: AppColors.maroon),
      ),
    ),
  );
}

// Grey placeholder cards in the same grid while the inventory loads.
/// Grey placeholder cards shown while the inventory grid loads.
class InventoryGridSkeleton extends StatelessWidget {
  /// Creates [count] placeholder cards.
  const InventoryGridSkeleton({super.key, this.count = 6});

  /// How many cards.
  final int count;

  @override
  Widget build(BuildContext context) {
    const card = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: SkeletonBox(radius: 12)),
        SizedBox(height: 10),
        SkeletonBox(height: 14),
        SizedBox(height: 6),
        SkeletonBox(height: 12, width: 90),
        SizedBox(height: 8),
        SkeletonBox(height: 14, width: 70),
        SizedBox(height: 24),
      ],
    );
    return SliverLayoutBuilder(
      builder: (context, constraints) => SliverGrid.builder(
        gridDelegate: inventoryGridDelegate(constraints.crossAxisExtent),
        itemCount: count,
        itemBuilder: (context, index) => index == 0
            ? Semantics(
                label: 'Loading inventory',
                liveRegion: true,
                child: card,
              )
            : card,
      ),
    );
  }
}
