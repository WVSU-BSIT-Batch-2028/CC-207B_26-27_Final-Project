import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:clinch_owner/ui/audit_filter.dart';

void main() {
  final entries = <Map<String, dynamic>>[
    {
      'action': 'sale.create',
      'actor': 'Eliza Owner',
      'detail': 'TX-100 coffee sale',
      'createdAt': '2026-12-01T04:30:00Z',
    },
    {
      'action': 'booking.create',
      'actor': 'Front Desk',
      'detail': 'CL-200',
      'createdAt': '2026-11-30T15:00:00Z',
    },
    {
      'action': 'sale.create',
      'actor': 'System',
      'detail': 'TX-101',
      'createdAt': 'invalid-date',
    },
  ];

  test('searches action, actor, and details without case sensitivity', () {
    final result = filterAuditEntries(entries: entries, search: 'COFFEE');

    expect(result, hasLength(1));
    expect(result.single['action'], 'sale.create');
  });

  test('shows a plain-language activity label', () {
    expect(auditActionLabel(entries.first), 'Sale recorded');
  });

  test('combines action and inclusive PHT date range filters', () {
    final result = filterAuditEntries(
      entries: entries,
      action: 'sale.create',
      dateRange: DateTimeRange(
        start: DateTime(2026, 12, 1),
        end: DateTime(2026, 12, 1),
      ),
    );

    expect(result, hasLength(1));
    expect(result.single['detail'], 'TX-100 coffee sale');
  });

  test('excludes invalid timestamps when filtering by date', () {
    final result = filterAuditEntries(
      entries: entries,
      dateRange: DateTimeRange(
        start: DateTime(2026, 12, 1),
        end: DateTime(2026, 12, 1),
      ),
    );

    expect(
        result.any((entry) => entry['createdAt'] == 'invalid-date'), isFalse);
  });
}
