import 'package:flutter/material.dart';
import 'package:websupark/screens/head_security/head_widgets.dart';

/// The four order choices requested for every table.
/// Ascending/Descending suit numbers and dates; A to Z / Z to A suit text.
/// For any column they simply mean "low -> high" or "high -> low".
enum SortOrder { ascending, descending, aToZ, zToA }

extension SortOrderLabel on SortOrder {
  String get label => switch (this) {
    SortOrder.ascending => 'Ascending',
    SortOrder.descending => 'Descending',
    SortOrder.aToZ => 'From A to Z',
    SortOrder.zToA => 'From Z to A',
  };

  bool get isDescending =>
      this == SortOrder.descending || this == SortOrder.zToA;
}

/// One thing a table can be sorted by, e.g. ("Pass number", (v) => v.passNumber).
class SortField<T> {
  const SortField(this.label, this.value);
  final String label;
  final Object? Function(T item) value;
}

/// Compares two cell values of the same kind (text, number, date, duration).
/// Empty values (null) are always treated as "biggest".
int compareValues(Object? a, Object? b) {
  if (a == null && b == null) return 0;
  if (a == null) return 1;
  if (b == null) return -1;
  if (a is String && b is String) {
    return a.toLowerCase().compareTo(b.toLowerCase());
  }
  if (a is num && b is num) return a.compareTo(b);
  if (a is DateTime && b is DateTime) return a.compareTo(b);
  if (a is Duration && b is Duration) return a.compareTo(b);
  if (a is bool && b is bool) return (a ? 1 : 0).compareTo(b ? 1 : 0);
  return a.toString().compareTo(b.toString());
}

/// Returns a sorted COPY. With no field chosen, the list is returned as is.
List<T> sortItems<T>(List<T> items, SortField<T>? field, SortOrder order) {
  if (field == null) return items;
  final sorted = [...items];
  sorted.sort((a, b) {
    final result = compareValues(field.value(a), field.value(b));
    return order.isDescending ? -result : result;
  });
  return sorted;
}

String _plain(String s) => s.toLowerCase().replaceAll(RegExp(r'\s+'), '');

/// True when the typed text appears in any of the given fields.
/// Spaces are ignored, so "abc1234" finds "ABC 1234".
bool matchesQuery(String query, Iterable<String?> fields) {
  final q = _plain(query);
  if (q.isEmpty) return true;
  return fields.any((f) => f != null && _plain(f).contains(q));
}

/// Keeps only the matches and puts the best matches first
/// (a field that STARTS with the typed text comes before one that merely
/// contains it). Used while no explicit sort is chosen.
List<T> searchItems<T>(
  List<T> items,
  String query,
  Iterable<String?> Function(T item) fields,
) {
  final q = _plain(query);
  if (q.isEmpty) return items;
  final matches = items.where((i) => matchesQuery(query, fields(i))).toList();
  int score(T i) =>
      fields(i).any((f) => f != null && _plain(f).startsWith(q)) ? 0 : 1;
  matches.sort((a, b) => score(a).compareTo(score(b)));
  return matches;
}

/// "Sort by: [column]" + "[order]" dropdowns, placed beside the search bar.
/// [labels] are the sortable column names; the page does the real sorting.
class SortControls extends StatelessWidget {
  const SortControls({
    super.key,
    required this.labels,
    required this.fieldIndex,
    required this.order,
    required this.onFieldChanged,
    required this.onOrderChanged,
  });

  final List<String> labels;
  final int? fieldIndex; // null = default order
  final SortOrder order;
  final ValueChanged<int?> onFieldChanged;
  final ValueChanged<SortOrder> onOrderChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        HeadDropdown<int?>(
          value: fieldIndex,
          width: 210,
          items: [
            const DropdownMenuItem<int?>(
              value: null,
              child: Text('Sort by: Default'),
            ),
            for (var i = 0; i < labels.length; i++)
              DropdownMenuItem<int?>(
                value: i,
                child: Text(
                  'Sort by: ${labels[i]}',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: onFieldChanged,
        ),
        HeadDropdown<SortOrder>(
          value: order,
          width: 160,
          items: [
            for (final o in SortOrder.values)
              DropdownMenuItem<SortOrder>(value: o, child: Text(o.label)),
          ],
          onChanged: (o) => onOrderChanged(o ?? SortOrder.ascending),
        ),
      ],
    );
  }
}
