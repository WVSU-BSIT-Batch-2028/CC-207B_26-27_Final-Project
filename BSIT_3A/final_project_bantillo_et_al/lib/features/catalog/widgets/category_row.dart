// Text tabs under the Browse search bar (Figma "browse"): All, Gowns,
// Dress, Suit, Kids, Adults on the red header. One tab is chosen at a
// time; the chosen tab is white with a short white underline, the others
// light grey (shown by the line too, not color alone).
//
// OWNER: Member 1.

import 'package:flutter/material.dart';

import 'package:orange150_rental/features/catalog/models/catalog_rules.dart';

/// The category tabs.
class CategoryRow extends StatelessWidget {
  /// Creates the tabs with [selected] chosen (null = All).
  const CategoryRow({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  /// The chosen tab, or null for All.
  final BrowseCategory? selected;

  /// Called with the tapped tab (null for All).
  final ValueChanged<BrowseCategory?> onSelected;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        children: [
          _CategoryTab(
            label: 'All',
            selected: selected == null,
            onTap: () => onSelected(null),
          ),
          for (final category in BrowseCategory.values)
            _CategoryTab(
              label: category.label,
              selected: selected == category,
              onTap: () => onSelected(category),
            ),
        ],
      ),
    );
  }
}

// One text tab with an underline when selected. The tap area is at
/// least 48 px tall.
class _CategoryTab extends StatelessWidget {
  const _CategoryTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: '$label${selected ? ', selected' : ''}',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    // #BDBABA on the red header is about 6:1 (WCAG AA).
                    color: selected ? Colors.white : const Color(0xFFBDBABA),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 5),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  width: selected ? 20 : 0,
                  height: 2,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
