// Search field, status chips (plus "Penalty due", 0019) and event-date
// filter shown above the staff bookings list. It only reports changes through callbacks; the list
// screen owns the filter and reloads the data.
//
// OWNER: Member 3.

import 'dart:async';

import 'package:flutter/material.dart';

import 'package:orange150_rental/core/theme/app_colors.dart';
import 'package:orange150_rental/core/utils/formatters.dart';
import 'package:orange150_rental/features/shop_bookings/models/shop_booking_filter.dart';
import 'package:orange150_rental/features/shop_bookings/widgets/event_date_filter.dart';
import 'package:orange150_rental/shared/models/booking_status.dart';

/// Filter controls for the bookings list.
class BookingFilterBar extends StatefulWidget {
  /// Creates the bar showing [filter]; [onChanged] gets every new filter.
  const BookingFilterBar({
    super.key,
    required this.filter,
    required this.onChanged,
  });

  /// The current filter.
  final ShopBookingFilter filter;

  /// Called with the new filter when the user changes something.
  final ValueChanged<ShopBookingFilter> onChanged;

  @override
  State<BookingFilterBar> createState() => _BookingFilterBarState();
}

/// State for [BookingFilterBar]: the search text and its debounce.
class _BookingFilterBarState extends State<BookingFilterBar> {
  late final TextEditingController _search = TextEditingController(
    text: widget.filter.query,
  );

  /// Waits a moment after typing so we do not query on every key press.
  Timer? _debounce;

  @override
  void didUpdateWidget(BookingFilterBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Keep the text box in sync when the filter comes from a new URL.
    if (widget.filter.query != _search.text.trim() &&
        widget.filter.query != oldWidget.filter.query) {
      _search.text = widget.filter.query;
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  /// Sends the search text 400 ms after the user stops typing.
  void _onSearchChanged(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      widget.onChanged(widget.filter.copyWith(query: text.trim()));
    });
  }

  /// Sends the search text right away (Enter key).
  void _submitSearch(String text) {
    _debounce?.cancel();
    widget.onChanged(widget.filter.copyWith(query: text.trim()));
  }

  /// Clears the search box.
  void _clearSearch() {
    _search.clear();
    _submitSearch('');
  }

  /// The "Filter by date" button, so the card opens beside it.
  final GlobalKey _dateButton = GlobalKey();

  /// Opens the "Filter by event date:" card (Figma): one event date or a
  /// start / end range. Ok with nothing chosen clears the date filter.
  Future<void> _pickDates() async {
    final filter = widget.filter;
    final range = await showEventDateFilter(
      context,
      anchor: _dateButton,
      from: filter.from,
      to: filter.to,
    );
    if (range == null || !mounted) return;
    final from = range.from;
    final to = range.to;
    widget.onChanged(
      from == null || to == null
          ? filter.copyWith(clearDates: true)
          : filter.copyWith(from: from, to: to),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filter = widget.filter;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: TextField(
            controller: _search,
            textInputAction: TextInputAction.search,
            onChanged: _onSearchChanged,
            onSubmitted: _submitSearch,
            decoration: InputDecoration(
              labelText: 'Search reference no. or customer name',
              floatingLabelBehavior: FloatingLabelBehavior.never,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              prefixIcon: const Icon(Icons.search),
              suffixIcon: ValueListenableBuilder<TextEditingValue>(
                valueListenable: _search,
                builder: (context, value, _) => value.text.isEmpty
                    ? const SizedBox.shrink()
                    : IconButton(
                        tooltip: 'Clear search',
                        icon: const Icon(Icons.clear),
                        onPressed: _clearSearch,
                      ),
              ),
            ),
          ),
        ),

        // Status chips, scrollable sideways on narrow phones.
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              // The chips pick ONE of: All, a status, or "Penalty due"
              // (0019), so a status chip also turns the penalty filter off.
              _chip(
                label: 'All',
                selected: filter.status == null && !filter.penaltyDue,
                onSelected: () => widget.onChanged(
                  filter.copyWith(clearStatus: true, penaltyDue: false),
                ),
              ),
              // 0019: returned bookings that still owe a return penalty.
              _chip(
                label: 'Penalty due',
                selected: filter.penaltyDue,
                onSelected: () => widget.onChanged(
                  filter.copyWith(clearStatus: true, penaltyDue: true),
                ),
              ),
              for (final status in BookingStatus.values)
                _chip(
                  label: status.label,
                  selected: filter.status == status && !filter.penaltyDue,
                  onSelected: () => widget.onChanged(
                    filter.copyWith(status: status, penaltyDue: false),
                  ),
                ),
            ],
          ),
        ),

        // Event date filter.
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              Flexible(
                child: OutlinedButton.icon(
                  key: _dateButton,
                  onPressed: _pickDates,
                  // Figma "Filter by date": a pink-bordered pill.
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.maroon,
                    side: const BorderSide(color: Color(0xFFE2B9C1)),
                    shape: const StadiumBorder(),
                  ),
                  icon: const Icon(Icons.date_range, size: 18),
                  label: Text(
                    filter.hasDateRange
                        ? Formatters.dateRange(filter.from!, filter.to!)
                        : 'Filter by date',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              if (filter.hasDateRange)
                IconButton(
                  tooltip: 'Clear date filter',
                  icon: const Icon(Icons.close),
                  onPressed: () =>
                      widget.onChanged(filter.copyWith(clearDates: true)),
                ),
            ],
          ),
        ),
      ],
    );
  }

  /// One status tab (Figma: text with a maroon underline when chosen, so
  /// the choice is not shown by color alone).
  Widget _chip({
    required String label,
    required bool selected,
    required VoidCallback onSelected,
  }) {
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onSelected,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: selected ? AppColors.maroon : AppColors.inkDark,
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                  ),
                ),
                const SizedBox(height: 4),
                Container(
                  width: 18,
                  height: 2,
                  color: selected ? AppColors.maroon : Colors.transparent,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
