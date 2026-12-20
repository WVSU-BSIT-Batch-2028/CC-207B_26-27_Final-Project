// One booking in the My Bookings tabs (Figma My Bookings): REFERENCE and
// the number with a soft status pill, then the item photo, name, rental
// dates, a "50% paid" pill with the balance, the payment deadline when
// pending, and a chevron (the whole card opens the details). Only the
// Cancelled tab keeps a button ("Book again").
// Return penalties (0019): "Penalty due ₱X" in red while a return penalty
// is unpaid (returned bookings, i.e. the Completed tab).
//
// OWNER: Member 2.

import 'package:flutter/material.dart';

import 'package:orange150_rental/core/theme/app_colors.dart';
import 'package:orange150_rental/features/my_bookings/models/my_booking.dart';
import 'package:orange150_rental/features/my_bookings/widgets/booking_formatters.dart';
import 'package:orange150_rental/features/my_bookings/widgets/booking_status_badge.dart';
import 'package:orange150_rental/shared/models/customer_booking_tab.dart';
import 'package:orange150_rental/shared/models/booking_status.dart';

/// One booking in My Bookings: photo, item, dates, status and an optional action.
class BookingCard extends StatelessWidget {
  const BookingCard({
    super.key,
    required this.myBooking,
    required this.onTap,
    this.onAction,
  });

  final MyBooking myBooking;

  /// Opens the booking details (whole card).
  final VoidCallback onTap;

  /// The context button. Defaults to [onTap] when null.
  final VoidCallback? onAction;

  /// Context button text for each tab.
  static String actionLabel(CustomerBookingTab tab) => switch (tab) {
    CustomerBookingTab.toPay => 'View payment details',
    CustomerBookingTab.toPickUp => 'View pick-up details',
    CustomerBookingTab.rented => 'View return date',
    CustomerBookingTab.completed => 'View booking',
    CustomerBookingTab.cancelled => 'Book again',
  };

  @override
  Widget build(BuildContext context) {
    final b = myBooking.booking;
    final tab = CustomerBookingTab.of(b);
    final photo =
        myBooking.items.isEmpty || myBooking.items.first.photoUrls.isEmpty
        ? null
        : myBooking.items.first.photoUrls.first;
    final percent = b.totalAmount <= 0
        ? 100
        : (b.amountPaid / b.totalAmount * 100).round().clamp(0, 100);
    final beforePickup =
        b.status == BookingStatus.pending || b.status == BookingStatus.reserved;

    // Figma My Bookings: full-width white cards separated by the grey page.
    return Card(
      margin: const EdgeInsets.only(top: 8),
      elevation: 0,
      color: Colors.white,
      shape: const RoundedRectangleBorder(),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'REFERENCE',
                          style: TextStyle(
                            color: Color(0xFF6F696B),
                            fontSize: 10,
                            letterSpacing: 0.8,
                          ),
                        ),
                        Text(
                          b.referenceNo,
                          style: const TextStyle(
                            color: Color(0xFF191718),
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  BookingStatusBadge(status: b.displayStatus()),
                ],
              ),
              const Divider(height: 24, color: Color(0xFFE9E3E5)),
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: SizedBox.square(
                      dimension: 72,
                      child: photo == null
                          ? const ColoredBox(
                              color: Color(0xFFEEEEEE),
                              child: Icon(Icons.checkroom),
                            )
                          : Image.network(
                              photo,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) =>
                                  const Icon(Icons.checkroom),
                            ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          myBooking.itemNames,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFF191718),
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${formatDate(b.pickupDate)} - '
                          '${formatDate(b.returnDate)}',
                          style: const TextStyle(
                            color: Color(0xFF6F696B),
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 8),
                        // "50% paid" pill and what is left to pay.
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFE8F3EC),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                percent == 0
                                    ? 'Not paid'
                                    : percent >= 100
                                    ? 'Fully paid'
                                    : '$percent% paid',
                                style: const TextStyle(
                                  color: Color(0xFF2E6B4A),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            if (b.balance > 0)
                              Expanded(
                                child: Text(
                                  '${formatPeso(b.balance)} balance '
                                  '${beforePickup ? 'at pickup' : 'due'}',
                                  style: const TextStyle(
                                    color: Color(0xFF6F696B),
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        // 0019: an unpaid return penalty (Completed tab),
                        // in red with an icon.
                        if (b.hasPenaltyDue) ...[
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              const Icon(
                                Icons.error_outline,
                                size: 16,
                                color: AppColors.deepRed,
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  'Penalty due ${formatPeso(b.penaltyDue)}',
                                  style: const TextStyle(
                                    color: AppColors.deepRed,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                        if (payByText(b) != null) ...[
                          const SizedBox(height: 6),
                          Text(
                            payByText(b)!,
                            style: const TextStyle(
                              color: AppColors.deepRed,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right, color: Color(0xFF191718)),
                ],
              ),
              // Only the Cancelled tab keeps its own button ("Book
              // again"); elsewhere the whole card opens the details.
              if (tab == CustomerBookingTab.cancelled) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: OutlinedButton(
                    onPressed: onAction ?? onTap,
                    child: Text(actionLabel(tab)),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
