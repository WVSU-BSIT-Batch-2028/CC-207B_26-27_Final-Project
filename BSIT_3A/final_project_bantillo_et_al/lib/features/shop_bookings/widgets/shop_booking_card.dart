// One booking in the staff bookings list. Display only; the screen decides
// what tapping does.
//
// Shop-side redesign (Phase 2): laid out like the customer's order card
// (My Bookings), so both sides read the same way (H4):
//
//   REF O150-0012
//   ------------------------------------------------
//   [photo]  Ana Cruz                    (• Reserved)
//            Ivory Ball Gown · gown
//            Dec 9, 2026 - Dec 11, 2026
//            Paid ₱875.00 · Balance ₱875.00
//            Penalty due ₱300.00      <- red, only when a return penalty
//                                        is still owed (0019)
//
// Figma "Bookings": blush card with a soft pink border and a round photo.
// The selected card (side panel on wide screens) gets a thicker maroon
// border, not only a color change (H1, accessibility).
//
// OWNER: Member 3.

import 'package:flutter/material.dart';

import 'package:orange150_rental/core/theme/app_colors.dart';
import 'package:orange150_rental/core/utils/formatters.dart';
import 'package:orange150_rental/core/widgets/status_chip.dart';
import 'package:orange150_rental/features/shop_bookings/models/booking_rules.dart';
import 'package:orange150_rental/features/shop_bookings/models/shop_booking.dart';
import 'package:orange150_rental/shared/models/booking_status.dart';

/// A card summarizing one booking.
class ShopBookingCard extends StatelessWidget {
  /// Creates the card. [selected] highlights it in the wide layout.
  const ShopBookingCard({
    super.key,
    required this.booking,
    required this.onTap,
    this.selected = false,
  });

  /// The booking to show.
  final ShopBooking booking;

  /// Called when the card is tapped.
  final VoidCallback onTap;

  /// True when this booking is open in the side panel.
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final row = booking.booking;
    final theme = Theme.of(context);
    final photo = booking.items.isEmpty ? null : booking.items.first.photoUrl;
    final status = BookingRules.effectiveStatus(row);
    // "Ivory Ball Gown · gown": the item, then its type (Figma).
    final itemLine = [
      if (booking.items.isNotEmpty) booking.itemNames,
      if (booking.items.isNotEmpty)
        booking.items.first.type.label.toLowerCase(),
    ].join(' · ');

    return Card(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      elevation: 0,
      color: const Color(0xFFFBF6F7),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: selected
            ? const BorderSide(color: AppColors.maroon, width: 3)
            : const BorderSide(color: Color(0xFFD9B8C4)),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Semantics(
          selected: selected,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header: the reference, in capitals.
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
                child: Text(
                  'REF ${row.referenceNo}'.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 16,
                    letterSpacing: 0.2,
                  ),
                ),
              ),
              const Divider(height: 1, color: Color(0xFFEBDDE1)),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipOval(
                      child: SizedBox.square(
                        dimension: 64,
                        child: photo == null
                            ? _noPhoto(theme)
                            : Image.network(
                                photo,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => _noPhoto(theme),
                              ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            booking.customerName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.inkDark,
                              fontSize: 18,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          if (itemLine.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              itemLine,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppColors.inkDark,
                                fontSize: 12,
                              ),
                            ),
                          ],
                          const SizedBox(height: 4),
                          Text(
                            Formatters.dateRange(
                              row.pickupDate,
                              row.returnDate,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text.rich(
                            TextSpan(
                              style: const TextStyle(
                                color: AppColors.maroon,
                                fontSize: 12,
                              ),
                              children: [
                                const TextSpan(text: 'Paid  '),
                                TextSpan(
                                  text: Formatters.peso(row.amountPaid),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const TextSpan(text: ' · Balance '),
                                TextSpan(
                                  text: Formatters.peso(row.balance),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          // Return penalties (0019): a small red label when
                          // a penalty is still owed (icon + text, H1).
                          if (row.hasPenaltyDue) ...[
                            const SizedBox(height: 4),
                            _flag(
                              theme,
                              Icons.report_outlined,
                              'Penalty due ${Formatters.peso(row.penaltyDue)}',
                              AppColors.deepRed,
                            ),
                          ],
                          // 0022: the customer sent a payment screenshot
                          // that staff have not recorded yet.
                          if (row.hasPaymentProof &&
                              row.status == BookingStatus.pending) ...[
                            const SizedBox(height: 4),
                            _flag(
                              theme,
                              Icons.receipt_long_outlined,
                              'Payment screenshot sent',
                              AppColors.success,
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    _StatusPill(status: status),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// A small icon + text line under the amounts.
  Widget _flag(ThemeData theme, IconData icon, String text, Color color) {
    return Row(
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            text,
            style: theme.textTheme.bodySmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  /// Shown when the item has no photo or it fails to load.
  Widget _noPhoto(ThemeData theme) => ColoredBox(
    color: const Color(0xFFD9D9D9),
    child: Icon(Icons.checkroom, color: theme.colorScheme.onSurfaceVariant),
  );
}

/// Figma: a soft rounded pill with a dot, e.g. "• Pending".
class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status});

  final BookingStatus status;

  @override
  Widget build(BuildContext context) {
    final color = StatusChip.colorFor(status);
    return Semantics(
      label: 'Status: ${status.label}',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
            Text(
              status.label,
              style: TextStyle(
                color: color,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
