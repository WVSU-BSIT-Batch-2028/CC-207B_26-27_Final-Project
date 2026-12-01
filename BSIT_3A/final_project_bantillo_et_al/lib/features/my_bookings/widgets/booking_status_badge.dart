// Status pill on My Bookings (Figma: a soft tinted pill, e.g. "Reserved"
// in maroon on light pink). Always shows the text label (accessibility).
// Colors come from the shared StatusChip mapping, so a booking keeps the
// same color for customers and staff. Pass booking.displayStatus() so an
// unpaid request past its deadline shows as Expired.
//
// OWNER: Member 2.

import 'package:flutter/material.dart';

import 'package:orange150_rental/core/widgets/status_chip.dart';
import 'package:orange150_rental/shared/models/booking_status.dart';

/// The status pill used on My Bookings.
class BookingStatusBadge extends StatelessWidget {
  /// Creates the badge for [status].
  const BookingStatusBadge({super.key, required this.status});

  /// Usually booking.displayStatus().
  final BookingStatus status;

  @override
  Widget build(BuildContext context) {
    final color = StatusChip.colorFor(status);
    return Semantics(
      label: 'Status: ${status.label}',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          status.label,
          style: TextStyle(
            color: color,
            fontSize: 11,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.5,
          ),
        ),
      ),
    );
  }
}
