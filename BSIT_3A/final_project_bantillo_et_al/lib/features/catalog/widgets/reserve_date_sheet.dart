// "Reserve Now" bottom sheet (customer redesign, Phase 1), like the
// variation picker of a shopping app: pick the EVENT date on an
// availability calendar (unavailable dates blocked), see the 3-day rental
// window (pick-up, event, return), then press Continue to Checkout. Figma
// "Book Now" step 1: "Reserve your outfit date", the Date / Checkout /
// Review band, and an event date field that opens the availability
// calendar in a pop-up (booked dates stay blocked).
//
// Usage:
//   final date = await showReserveDateSheet(context, ...);
//   if (date != null) // open checkout for that date
//
// OWNER: Member 1.

import 'package:flutter/material.dart';

import 'package:orange150_rental/core/utils/formatters.dart';
import 'package:orange150_rental/core/widgets/sticky_action_bar.dart';
import 'package:orange150_rental/features/catalog/widgets/availability_calendar.dart';
import 'package:orange150_rental/shared/models/item.dart';

/// Opens the sheet; returns the chosen event date, or null if closed.
Future<DateTime?> showReserveDateSheet(
  BuildContext context, {
  required Item item,
  required Set<DateTime> blockedDays,
  required DateTime earliest,
  required DateTime latest,
  DateTime? initial,
}) {
  return showModalBottomSheet<DateTime>(
    context: context,
    backgroundColor: Colors.white,
    isScrollControlled: true,
    useSafeArea: true,
    // Figma: 18 px rounded top, header with a close X instead of a handle.
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (_) => _ReserveDateSheet(
      item: item,
      blockedDays: blockedDays,
      earliest: earliest,
      latest: latest,
      initial: initial,
    ),
  );
}

/// The reserve sheet body: pick an event date for [item], then continue.
class _ReserveDateSheet extends StatefulWidget {
  const _ReserveDateSheet({
    required this.item,
    required this.blockedDays,
    required this.earliest,
    required this.latest,
    this.initial,
  });

  final Item item;
  final Set<DateTime> blockedDays;
  final DateTime earliest;
  final DateTime latest;
  final DateTime? initial;

  @override
  State<_ReserveDateSheet> createState() => _ReserveDateSheetState();
}

/// State for [_ReserveDateSheet]: the chosen event date.
class _ReserveDateSheetState extends State<_ReserveDateSheet> {
  late DateTime? _event = widget.initial;

  /// Opens the availability calendar in a pop-up; booked dates stay
  /// blocked, so a picked date is always free.
  Future<void> _pickDate() async {
    final picked = await showDialog<DateTime>(
      context: context,
      builder: (dialogContext) => Dialog(
        insetPadding: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 16, 12, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  'Choose your event date',
                  style: TextStyle(
                    color: _titleColor,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              AvailabilityCalendar(
                blockedDays: widget.blockedDays,
                earliest: widget.earliest,
                latest: widget.latest,
                selected: _event,
                onSelect: (date) => Navigator.of(dialogContext).pop(date),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('Cancel'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (picked != null && mounted) setState(() => _event = picked);
  }

  @override
  Widget build(BuildContext context) {
    final event = _event;
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.92,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Figma header: "Reserve your outfit date" and a close X.
          Container(
            padding: const EdgeInsets.fromLTRB(22, 12, 8, 12),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: Color(0xFFEDE7DF))),
            ),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Reserve your outfit date',
                    style: TextStyle(
                      color: _titleColor,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          const _Steps(),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.all(20),
              children: [
                const Text(
                  'When is your event?',
                  style: TextStyle(
                    color: _titleColor,
                    fontSize: 25,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Rental is 3 days: pick-up the day before, the event, and '
                  'return the day after. Booked dates are struck through.',
                  style: TextStyle(color: _mutedColor, fontSize: 13),
                ),
                const SizedBox(height: 20),
                const Text(
                  'Choose your event date',
                  style: TextStyle(
                    color: Color(0xFF4D4445),
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 7),
                // Rounded field with a calendar icon; opens the calendar.
                Semantics(
                  button: true,
                  label: event == null
                      ? 'Choose your event date'
                      : 'Event date ${Formatters.date(event)}. Change',
                  excludeSemantics: true,
                  child: InkWell(
                    onTap: _pickDate,
                    borderRadius: BorderRadius.circular(18),
                    child: Container(
                      height: 48,
                      padding: const EdgeInsets.only(left: 19, right: 14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        border: Border.all(color: const Color(0xFFF0D1D7)),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              event == null
                                  ? 'Event date'
                                  : Formatters.date(event),
                              style: TextStyle(
                                color: event == null
                                    ? _mutedColor
                                    : _titleColor,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          const Icon(
                            Icons.event_outlined,
                            size: 22,
                            color: _mutedColor,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (event != null) ...[
                  const SizedBox(height: 14),
                  // Only free dates can be picked, so a chosen date is free.
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 15,
                      vertical: 13,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEDF8F1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.check, size: 20, color: Color(0xFF226043)),
                        SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Available for your event',
                                style: TextStyle(
                                  color: Color(0xFF226043),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                'No overlapping reservations found.',
                                style: TextStyle(
                                  color: Color(0xFF226043),
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                // The 3-day window: pick-up, event (dark), return.
                Row(
                  children: [
                    _windowDay(
                      1,
                      'Pick-up',
                      event?.subtract(const Duration(days: 1)),
                      'Day 1',
                    ),
                    const SizedBox(width: 5),
                    _windowDay(2, 'Event', event, 'Your special day'),
                    const SizedBox(width: 5),
                    _windowDay(
                      3,
                      'Return',
                      event?.add(const Duration(days: 1)),
                      'Day 3',
                    ),
                  ],
                ),
              ],
            ),
          ),
          StickyActionBar(
            message: event == null
                ? 'Choose your event date to continue.'
                : null,
            action: FilledButton(
              onPressed: event == null
                  ? null
                  : () => Navigator.of(context).pop(event),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF751C2D),
                minimumSize: const Size.fromHeight(48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(11),
                ),
                textStyle: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: const Text('Continue to Checkout'),
            ),
          ),
        ],
      ),
    );
  }

  /// One tile of the 3-day window; the event day is black.
  Widget _windowDay(int number, String label, DateTime? date, String note) {
    final dark = number == 2;
    final soft = dark ? const Color(0xFFD9EFED) : const Color(0xFF6F6466);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 13),
        decoration: BoxDecoration(
          color: dark ? Colors.black : const Color(0xFFF7F3ED),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Container(
              width: 25,
              height: 25,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: Color(0xFFF39A5A),
                shape: BoxShape.circle,
              ),
              child: Text(
                '$number',
                style: const TextStyle(
                  color: Color(0xFF492507),
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              label.toUpperCase(),
              style: TextStyle(color: soft, fontSize: 10, letterSpacing: 0.9),
            ),
            const SizedBox(height: 4),
            Text(
              date == null ? '—' : Formatters.date(date),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: dark ? Colors.white : const Color(0xFF263130),
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              note,
              textAlign: TextAlign.center,
              style: TextStyle(color: soft, fontSize: 10),
            ),
          ],
        ),
      ),
    );
  }
}

// Figma reservation sheet colors.
const Color _titleColor = Color(0xFF173432);
const Color _mutedColor = Color(0xFF746B6C);

/// The Date / Checkout / Review steps band (step 1 here). A small copy of
/// the reservation feature's indicator: features never import each other.
class _Steps extends StatelessWidget {
  const _Steps();

  @override
  Widget build(BuildContext context) {
    const labels = ['Date', 'Checkout', 'Review'];
    return Semantics(
      label: 'Step 1 of 3: Date',
      excludeSemantics: true,
      child: Container(
        color: const Color(0xFFFAF8F3),
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          children: [
            for (var i = 0; i < labels.length; i++)
              Expanded(
                child: Column(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: i == 0 ? const Color(0xFF810002) : Colors.white,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: i == 0
                              ? const Color(0xFF810002)
                              : const Color(0xFFD8D0C7),
                        ),
                      ),
                      child: Text(
                        '${i + 1}',
                        style: TextStyle(
                          color: i == 0
                              ? Colors.white
                              : const Color(0xFF6F6466),
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      labels[i],
                      style: TextStyle(
                        color: i == 0
                            ? const Color(0xFF810002)
                            : const Color(0xFF6F6466),
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
