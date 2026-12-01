// "Filter by event date:" card (Figma), opened next to the bookings list's
// "Filter by date" button:
//
//   Event Date   [ December 1, 2026        ]   <- one day
//   Start Date [12/03/2026 #]  End Date [12/05/2026 #]   <- or a range
//                              ( Cancel )  [  Ok  ]
//
// Picking an Event Date sets Start and End to that day; picking Start or
// End sets a range. Ok with nothing picked clears the date filter.
//
// OWNER: Member 3.

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// The chosen event dates: one day (from == to), a range, or none.
typedef EventDateRange = ({DateTime? from, DateTime? to});

/// Opens the card next to the widget with [anchor] (or centered when there
/// is no room). Returns the new range, or null when cancelled.
Future<EventDateRange?> showEventDateFilter(
  BuildContext context, {
  required GlobalKey anchor,
  DateTime? from,
  DateTime? to,
}) {
  final box = anchor.currentContext?.findRenderObject() as RenderBox?;
  final origin = box?.localToGlobal(Offset.zero);
  final screen = MediaQuery.sizeOf(context);
  const width = 330.0;
  // Right of the button when it fits, else under it, kept on screen.
  double? left;
  double? top;
  if (box != null && origin != null) {
    final right = origin.dx + box.size.width + 16;
    if (right + width <= screen.width - 8) {
      left = right;
      top = origin.dy;
    } else {
      left = (origin.dx).clamp(8.0, screen.width - width - 8);
      top = origin.dy + box.size.height + 8;
    }
  }
  final card = _EventDateCard(from: from, to: to);
  return showDialog<EventDateRange>(
    context: context,
    barrierColor: Colors.black12,
    builder: (_) => left == null
        ? Center(
            child: SizedBox(width: width, child: card),
          )
        : Stack(
            children: [
              Positioned(left: left, top: top, width: width, child: card),
            ],
          ),
  );
}

/// The "Filter by event date" card shown by [showEventDateFilter].
class _EventDateCard extends StatefulWidget {
  const _EventDateCard({this.from, this.to});

  final DateTime? from;
  final DateTime? to;

  @override
  State<_EventDateCard> createState() => _EventDateCardState();
}

/// State for [_EventDateCard]: the chosen start and end dates.
class _EventDateCardState extends State<_EventDateCard> {
  late DateTime? _start = widget.from;
  late DateTime? _end = widget.to;

  static final DateFormat _long = DateFormat('MMMM d, y');
  static final DateFormat _short = DateFormat('MM/dd/yyyy');

  /// One day when start and end are the same.
  DateTime? get _event => _start != null && _start == _end ? _start : null;

  /// Opens a date picker starting at [initial]; [help] is its title.
  Future<DateTime?> _pick(DateTime? initial, String help) {
    final now = DateTime.now();
    return showDatePicker(
      context: context,
      initialDate: initial ?? DateUtils.dateOnly(now),
      firstDate: DateTime(now.year - 2),
      lastDate: DateTime(now.year + 2, 12, 31),
      helpText: help,
    );
  }

  /// Picks one event date (start and end become the same day).
  Future<void> _pickEvent() async {
    final d = await _pick(_event ?? _start, 'Event date');
    if (d != null) setState(() => _start = _end = d);
  }

  /// Picks the start date; moves the end up if it is earlier.
  Future<void> _pickStart() async {
    final d = await _pick(_start, 'Start date');
    if (d == null) return;
    setState(() {
      _start = d;
      if (_end != null && _end!.isBefore(d)) _end = d;
    });
  }

  /// Picks the end date; moves the start back if it is later.
  Future<void> _pickEnd() async {
    final d = await _pick(_end ?? _start, 'End date');
    if (d == null) return;
    setState(() {
      _end = d;
      if (_start != null && _start!.isAfter(d)) _start = d;
    });
  }

  /// A missing end is the start (and the other way round).
  void _ok() =>
      Navigator.of(context)
          .pop<EventDateRange>((from: _start ?? _end, to: _end ?? _start));

  @override
  Widget build(BuildContext context) {
    const label = TextStyle(color: Color(0xFF3A3536), fontSize: 13);
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Colors.black87),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: const Text(
                'Filter by event date:',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(height: 14),
            const Text('Event Date', style: label),
            const SizedBox(height: 6),
            _field(
              text: _event == null ? 'Choose a day' : _long.format(_event!),
              filled: _event != null,
              big: true,
              semantics: 'Event date',
              onTap: _pickEvent,
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Start Date', style: TextStyle(fontSize: 11)),
                      const SizedBox(height: 4),
                      _field(
                        text: _start == null
                            ? 'mm/dd/yyyy'
                            : _short.format(_start!),
                        filled: _start != null,
                        semantics: 'Start date',
                        onTap: _pickStart,
                        icon: true,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('End Date', style: TextStyle(fontSize: 11)),
                      const SizedBox(height: 4),
                      _field(
                        text: _end == null
                            ? 'mm/dd/yyyy'
                            : _short.format(_end!),
                        filled: _end != null,
                        semantics: 'End date',
                        onTap: _pickEnd,
                        icon: true,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.black,
                    side: const BorderSide(color: Colors.black),
                    minimumSize: const Size(96, 40),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(6),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: 12),
                FilledButton(
                  onPressed: _ok,
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.black,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(100, 40),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(6),
                    ),
                    textStyle: const TextStyle(fontSize: 15),
                  ),
                  child: const Text('Ok'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// A grey date box that opens the date picker.
  Widget _field({
    required String text,
    required bool filled,
    required String semantics,
    required VoidCallback onTap,
    bool big = false,
    bool icon = false,
  }) {
    return Semantics(
      button: true,
      label: '$semantics: $text',
      excludeSemantics: true,
      child: Material(
        color: const Color(0xFFF3F2F2),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(6),
          side: const BorderSide(color: Color(0xFFCFCACA)),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(6),
          child: Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            alignment: Alignment.centerLeft,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: big ? 16 : 14,
                      color: filled
                          ? const Color(0xFF3A3536)
                          : const Color(0xFF9A9495),
                    ),
                  ),
                ),
                if (icon)
                  const Icon(
                    Icons.calendar_month_outlined,
                    size: 20,
                    color: Color(0xFF5E5A5B),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
