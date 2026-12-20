// One product in the Browse grid (Figma design): a tall photo with an
// availability badge in the top-left corner, then the name (2 lines max),
// "Type · Size", and the price in red with "/ 3 days" (Figma Home page).
// The whole card is one tap target that opens Item details.
//
// Badge text comes from the availability logic (catalog_rules.dart):
//   "FEW DATES LEFT" (deep red), "AVAILABLE ON YOUR DATE" (green), or
//   "AVAILABLE" when there is no special tag (Browse only lists rentable
//   items).
//
// Layout safety: the photo takes the height the text does not need, so the
// card never overflows; the grid cell is sized so the photo keeps the
// design's 0.71 shape (see productGridDelegate).
//
// Favorites (customer redesign 2, Phase 1): a heart on a white circle in
// the photo's top-right corner. It sits OUTSIDE the card's tap area and
// screen-reader node, so tapping it never opens the item and it is read as
// its own toggle button (H6, H7). The badge stops before it.
//
// OWNER: Member 1.

import 'package:flutter/material.dart';

import 'package:orange150_rental/core/theme/app_colors.dart';
import 'package:orange150_rental/core/utils/formatters.dart';
import 'package:orange150_rental/features/catalog/models/catalog_rules.dart';
import 'package:orange150_rental/features/catalog/widgets/favorite_button.dart';
import 'package:orange150_rental/shared/models/item.dart';

// Figma card text colors.
const Color _ink = Color(0xFF191718);
const Color _muted = Color(0xFF6F696B);
const Color _price = Color(0xFF751C2D);

/// A grid card for one item.
class ProductCard extends StatelessWidget {
  /// Creates the card.
  const ProductCard({
    super.key,
    required this.item,
    required this.onTap,
    this.tag,
    this.showFavorite = true,
    this.undoOnRemove = false,
  });

  /// The item shown.
  final Item item;

  /// Opens the item details.
  final VoidCallback onTap;

  /// Optional "Available on your date" / "Few dates left" tag.
  final AvailabilityTag? tag;

  /// Shows the favorites heart (on by default).
  final bool showFavorite;

  /// Undo also after removing (the Favorites screen).
  final bool undoOnRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final card = Semantics(
      button: true,
      label:
          '${item.name}, ${item.type.label}, size ${item.size}, '
          '${Formatters.peso(item.price)} per rental. View details.',
      excludeSemantics: true,
      child: Material(
        color: theme.colorScheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: Color(0xFFE8E3E4), width: 0.8),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Photo with the availability badge.
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (item.photoUrls.isNotEmpty)
                      Image.network(
                        item.photoUrls.first,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => _placeholder(theme),
                      )
                    else
                      _placeholder(theme),
                    // left + right limit the badge to the card width, so
                    // a long label wraps instead of being cut off.
                    Positioned(
                      top: 10,
                      left: 10,
                      // Leaves room for the heart on the right.
                      right: showFavorite ? 52 : 10,
                      child: Align(
                        alignment: Alignment.topLeft,
                        child: _Badge(tag: tag),
                      ),
                    ),
                  ],
                ),
              ),

              // Details.
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 10, 10, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _ink,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${item.type.label} · ${item.size}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: _muted, fontSize: 10),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            Formatters.peso(item.price),
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: _price,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Text(
                          '/ 3 days',
                          style: TextStyle(color: _muted, fontSize: 10),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (!showFavorite) return card;
    // The heart on top of the photo, as a separate button.
    return Stack(
      children: [
        Positioned.fill(child: card),
        Positioned(
          top: 2,
          right: 2,
          child: FavoriteButton(
            itemId: item.id,
            itemName: item.name,
            undoOnRemove: undoOnRemove,
          ),
        ),
      ],
    );
  }

  /// Shown when the item has no photo or it fails to load.
  Widget _placeholder(ThemeData theme) => ColoredBox(
    color: theme.colorScheme.surfaceContainerHighest,
    child: Center(
      child: Icon(
        Icons.image_outlined,
        size: 40,
        color: theme.colorScheme.onSurfaceVariant,
      ),
    ),
  );
}

/// White badge on the photo. The urgent "Few dates left" uses deep red
/// text; the others near-black / green. All pass WCAG AA on white.
class _Badge extends StatelessWidget {
  const _Badge({this.tag});

  final AvailabilityTag? tag;

  @override
  Widget build(BuildContext context) {
    final (text, color) = switch (tag) {
      AvailabilityTag.fewDatesLeft => ('FEW DATES LEFT', AppColors.deepRed),
      AvailabilityTag.availableOnYourDate => (
        'AVAILABLE ON YOUR DATE',
        AppColors.success,
      ),
      null => ('AVAILABLE', _ink),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        text,
        maxLines: 2,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
        ),
      ),
    );
  }
}
