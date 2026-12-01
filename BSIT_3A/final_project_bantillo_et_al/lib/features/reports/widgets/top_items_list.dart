// Ranked list of the most-rented items: rank, name, type and size, the
// number of rentals, and a bar showing it relative to the top item.
//
// OWNER: Member 3.

import 'package:flutter/material.dart';

import 'package:orange150_rental/core/theme/app_colors.dart';
import 'package:orange150_rental/features/reports/models/report_data.dart';

/// The ranking.
class TopItemsList extends StatelessWidget {
  /// Creates the list. [items] must be sorted highest first.
  const TopItemsList({super.key, required this.items});

  /// Items, highest first.
  final List<TopItem> items;

  @override
  Widget build(BuildContext context) {
    // Figma: rank pills in two columns (one column when narrow), filled
    // down the first column first.
    return LayoutBuilder(
      builder: (context, box) {
        final columns = box.maxWidth >= 560 ? 2 : 1;
        final perColumn = (items.length / columns).ceil();
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var c = 0; c < columns; c++) ...[
              if (c > 0) const SizedBox(width: 32),
              Expanded(
                child: Column(
                  children: [
                    for (
                      var i = c * perColumn;
                      i < items.length && i < (c + 1) * perColumn;
                      i++
                    )
                      _pill(i),
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  /// "(1) Red Beaded Ballgown      3 rentals" in a pink pill.
  Widget _pill(int i) {
    final item = items[i];
    return Semantics(
      label:
          'Rank ${i + 1}: ${item.name}, ${item.rentals} '
          '${item.rentals == 1 ? 'rental' : 'rentals'}',
      excludeSemantics: true,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(10, 8, 16, 8),
        decoration: BoxDecoration(
          color: const Color(0xFFF7E8E8),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFE2B5B9)),
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: 12,
              backgroundColor: AppColors.maroon,
              child: Text(
                '${i + 1}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                item.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Color(0xFF4A4446), fontSize: 18),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${item.rentals} ${item.rentals == 1 ? 'rental' : 'rentals'}',
              style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
