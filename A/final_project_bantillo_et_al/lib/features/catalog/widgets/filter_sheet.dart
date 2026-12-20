// Filter bottom sheet (Figma "Filter for gowns"): "Filter by:", grey chip
// groups for Type (All / Gowns / Dress / Suit), Age Group, Size (the
// sizes items have) and Price range, an Event date field, and "Clear" /
// "Apply" (black) pinned at the bottom. Nothing changes on Browse until Apply is pressed; closing the
// sheet keeps the old filters.
//
// Usage:
//   final result = await showFilterSheet(context, current: filter,
//       sizesByAge: sizes);
// The Size chips follow the chosen age group (kids' or adult sizes).
//   if (result != null) setState(() => filter = result);
//
// OWNER: Member 1.

import 'package:flutter/material.dart';

import 'package:orange150_rental/core/utils/formatters.dart';
import 'package:orange150_rental/features/catalog/models/catalog_rules.dart';
import 'package:orange150_rental/features/catalog/models/item_filter.dart';
import 'package:orange150_rental/shared/models/item.dart';

/// Opens the sheet and returns the new filter, or null if closed.
Future<ItemFilter?> showFilterSheet(
  BuildContext context, {
  required ItemFilter current,
  required Map<AgeGroup, List<String>> sizesByAge,
}) {
  return showModalBottomSheet<ItemFilter>(
    context: context,
    backgroundColor: Colors.white,
    isScrollControlled: true, // lets the sheet grow to 90% of the screen
    useSafeArea: true,
    // Figma "Filter for gowns": 16 px rounded top, no drag handle.
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (_) => _FilterSheet(initial: current, sizesByAge: sizesByAge),
  );
}

/// The same filter as a card under the top-right corner (staff Inventory,
/// Figma). Returns the new filter, or null if closed.
Future<ItemFilter?> showFilterPopover(
  BuildContext context, {
  required ItemFilter current,
  required Map<AgeGroup, List<String>> sizesByAge,
}) {
  return showDialog<ItemFilter>(
    context: context,
    barrierColor: Colors.black12,
    builder: (_) => SafeArea(
      child: Align(
        alignment: Alignment.topRight,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 150, 24, 24),
          child: Material(
            color: Colors.white,
            elevation: 8,
            borderRadius: BorderRadius.circular(12),
            clipBehavior: Clip.antiAlias,
            child: SizedBox(
              width: 400,
              child: _FilterSheet(initial: current, sizesByAge: sizesByAge),
            ),
          ),
        ),
      ),
    ),
  );
}

/// The filter sheet body: edits a copy of [initial] and pops it on Apply.
class _FilterSheet extends StatefulWidget {
  const _FilterSheet({required this.initial, required this.sizesByAge});

  final ItemFilter initial;
  final Map<AgeGroup, List<String>> sizesByAge;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

/// State for [_FilterSheet]: the draft filter being edited.
class _FilterSheetState extends State<_FilterSheet> {
  /// The draft filter; only returned when Apply is pressed.
  late ItemFilter _draft = widget.initial;

  /// Event date picker (today onwards).
  Future<void> _pickDate() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: _draft.eventDate ?? today,
      firstDate: today,
      lastDate: DateTime(today.year + 2, today.month, today.day),
      helpText: 'Show items free on this event date',
    );
    if (picked != null) {
      setState(() => _draft = _draft.copyWith(eventDate: picked));
    }
  }

  @override
  Widget build(BuildContext context) {
    final price = PriceRange.of(_draft);
    // Kids' sizes for Kids, adult sizes for Adults, all for All.
    final sizes = SizeRules.sizesFor(widget.sizesByAge, _draft.ageGroup);

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.9,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(30, 20, 30, 0),
            child: Text(
              'Filter by:',
              style: TextStyle(
                color: _ink,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(30, 8, 30, 8),
              children: [
                _group<ItemType>(
                  title: 'Type',
                  options: ItemType.tabs,
                  labelOf: (t) => t.tabLabel,
                  selected: _draft.type,
                  withAll: true,
                  onChanged: (t) => setState(
                    () => _draft = t == null
                        ? _draft.copyWith(clearType: true)
                        : _draft.copyWith(type: t),
                  ),
                ),
                _group<AgeGroup>(
                  title: 'Age Group',
                  options: AgeGroup.values,
                  labelOf: (a) => a == AgeGroup.adult ? 'Adults' : a.label,
                  selected: _draft.ageGroup,
                  withAll: true,
                  // Also clears a size the new age group does not have.
                  onChanged: (a) => setState(
                    () => _draft = SizeRules.withAgeGroup(
                      _draft,
                      a,
                      widget.sizesByAge,
                    ),
                  ),
                ),
                if (sizes.isNotEmpty)
                  _group<String>(
                    title: 'Size',
                    options: sizes,
                    labelOf: (s) => s,
                    selected: _draft.size,
                    onChanged: (s) => setState(
                      () => _draft = s == null
                          ? _draft.copyWith(clearSize: true)
                          : _draft.copyWith(size: s),
                    ),
                  ),
                _group<PriceRange>(
                  title: 'Price range',
                  options: PriceRange.values,
                  labelOf: (p) => p.label,
                  selected: price,
                  onChanged: (p) => setState(
                    () => _draft = p == null
                        ? _draft.copyWith(clearPrice: true)
                        // Set both ends (clear first so a null end stays null).
                        : _draft
                              .copyWith(clearPrice: true)
                              .copyWith(minPrice: p.min, maxPrice: p.max),
                  ),
                ),
                const Text('Event date', style: _groupTitle),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Flexible(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 200),
                        child: SizedBox(
                          width: double.infinity,
                          child: OutlinedButton(
                            onPressed: _pickDate,
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 44),
                              alignment: Alignment.centerLeft,
                              foregroundColor: _draft.eventDate == null
                                  ? const Color(0xFF6B6162)
                                  : _ink,
                              side: const BorderSide(color: Color(0xFF191718)),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(6),
                              ),
                              textStyle: const TextStyle(fontSize: 13),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    _draft.eventDate == null
                                        ? 'Event date'
                                        : Formatters.date(_draft.eventDate!),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const Icon(
                                  Icons.calendar_today_outlined,
                                  size: 18,
                                  color: _ink,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (_draft.eventDate != null)
                      IconButton(
                        tooltip: 'Remove event date',
                        onPressed: () => setState(
                          () => _draft = _draft.copyWith(clearEventDate: true),
                        ),
                        icon: const Icon(Icons.close),
                      ),
                  ],
                ),
              ],
            ),
          ),
          // Clear (outlined) and Apply (black), pinned at the bottom.
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(30, 12, 30, 16),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      // Clears this sheet's options only; the dropdowns under
                      // the search bar keep their choice.
                      onPressed: () => setState(
                        () => _draft = _draft.reset().copyWith(
                          style: _draft.style,
                          color: _draft.color,
                          material: _draft.material,
                          sleeve: _draft.sleeve,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 44),
                        foregroundColor: Colors.black,
                        side: const BorderSide(color: Colors.black),
                        shape: _buttonShape,
                        textStyle: _buttonText,
                      ),
                      child: const Text('Clear'),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => Navigator.of(context).pop(_draft),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 44),
                        backgroundColor: Colors.black,
                        foregroundColor: Colors.white,
                        shape: _buttonShape,
                        textStyle: _buttonText,
                      ),
                      child: const Text('Apply'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// A titled group of grey chips; the chosen chip is black. Tapping the
  /// chosen chip again clears it. [withAll] adds an "All" chip first.
  Widget _group<T>({
    required String title,
    required List<T> options,
    required String Function(T) labelOf,
    required T? selected,
    required ValueChanged<T?> onChanged,
    bool withAll = false,
  }) {
    Widget chip(String label, bool chosen, VoidCallback onTap) => Semantics(
      button: true,
      selected: chosen,
      child: Material(
        color: chosen ? Colors.black : const Color(0xFFE7E7E7),
        borderRadius: BorderRadius.circular(5),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(5),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 32, minWidth: 46),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Center(
                widthFactor: 1,
                child: Text(
                  label,
                  style: TextStyle(
                    color: chosen ? Colors.white : Colors.black,
                    fontSize: 12,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: _groupTitle),
          const SizedBox(height: 8),
          Wrap(
            spacing: 9,
            runSpacing: 8,
            children: [
              if (withAll) chip('All', selected == null, () => onChanged(null)),
              for (final option in options)
                chip(
                  labelOf(option),
                  selected == option,
                  () => onChanged(selected == option ? null : option),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// Figma "Filter for gowns" styles.
const Color _ink = Color(0xFF173432);
const TextStyle _groupTitle = TextStyle(
  color: _ink,
  fontSize: 18,
  fontWeight: FontWeight.w600,
);
final RoundedRectangleBorder _buttonShape = RoundedRectangleBorder(
  borderRadius: BorderRadius.circular(5),
);
const TextStyle _buttonText = TextStyle(
  fontSize: 13,
  fontWeight: FontWeight.w700,
);
