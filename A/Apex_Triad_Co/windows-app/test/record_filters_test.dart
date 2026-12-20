import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:clinch_owner/ui/record_filters.dart';

void main() {
  test('combines reservation status, payment, and text filters', () {
    final bookings = <Map<String, dynamic>>[
      {
        'customerName': 'Eliza May',
        'reference': 'CL-100',
        'resourceId': 'A01',
        'status': 'confirmed',
        'paid': false,
      },
      {
        'customerName': 'Eliza May',
        'reference': 'CL-101',
        'resourceId': 'A02',
        'status': 'confirmed',
        'paid': true,
      },
      {
        'customerName': 'Sam Lee',
        'reference': 'CL-102',
        'resourceId': 'A01',
        'status': 'checked_in',
        'paid': false,
      },
    ];

    final result = filterReservations(
      bookings: bookings,
      search: 'ELIZA',
      status: 'confirmed',
      payment: 'unpaid',
    );

    expect(result, hasLength(1));
    expect(result.single['reference'], 'CL-100');
  });

  test('filters transactions by inclusive PHT date and receipt search', () {
    final sales = <Map<String, dynamic>>[
      {
        'id': 'sale-1',
        'reference': 'TX-100',
        'method': 'cash',
        'createdAt': '2026-11-30T16:30:00Z',
      },
      {
        'id': 'sale-2',
        'reference': 'TX-101',
        'method': 'cash',
        'createdAt': '2026-11-30T16:00:00Z',
      },
      {
        'id': 'sale-3',
        'reference': 'TX-102',
        'method': 'cash',
        'createdAt': '2026-11-30T14:59:00Z',
      },
    ];

    final result = filterTransactions(
      sales: sales,
      search: 'tx-10',
      dateRange: DateTimeRange(
        start: DateTime(2026, 12, 1),
        end: DateTime(2026, 12, 1),
      ),
    );

    expect(result.map((sale) => sale['reference']), ['TX-100', 'TX-101']);
    expect(formatPhtDateTime(sales.first['createdAt'] as String),
        'Dec 1, 2026, 12:30 AM');
  });

  test('excludes invalid timestamps when filtering transactions by date', () {
    final result = filterTransactions(
      sales: [
        {'reference': 'TX-100', 'createdAt': 'invalid-date'},
      ],
      dateRange: DateTimeRange(
        start: DateTime(2026, 12, 1),
        end: DateTime(2026, 12, 1),
      ),
    );

    expect(result, isEmpty);
  });
}
