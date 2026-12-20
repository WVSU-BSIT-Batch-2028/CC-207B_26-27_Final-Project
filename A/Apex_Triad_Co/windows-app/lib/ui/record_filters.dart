import 'package:flutter/material.dart';

import '../core/outbox.dart';

List<Json> filterReservations({
  required List<Json> bookings,
  String search = '',
  String status = 'all',
  String payment = 'all',
}) {
  final query = search.trim().toLowerCase();
  return bookings.where((booking) {
    if (status != 'all' && booking['status'] != status) return false;
    final paid = booking['paid'] == true;
    if (payment == 'paid' && !paid) return false;
    if (payment == 'unpaid' && paid) return false;
    if (query.isEmpty) return true;

    final searchable =
        '${booking['customerName'] ?? ''} ${booking['reference'] ?? ''} ${booking['resourceId'] ?? ''}'
            .toLowerCase();
    return searchable.contains(query);
  }).toList();
}

List<Json> filterTransactions({
  required List<Json> sales,
  String search = '',
  DateTimeRange? dateRange,
}) {
  final query = search.trim().toLowerCase();
  final start = dateRange == null ? null : _dateOnly(dateRange.start);
  final end = dateRange == null ? null : _dateOnly(dateRange.end);

  return sales.where((sale) {
    final createdAt = DateTime.tryParse('${sale['createdAt'] ?? ''}');
    if (start != null || end != null) {
      if (createdAt == null) return false;
      final saleDate = _phtDateOnly(createdAt);
      if (start != null && saleDate.isBefore(start)) return false;
      if (end != null && saleDate.isAfter(end)) return false;
    }

    if (query.isEmpty) return true;
    final searchable =
        '${sale['reference'] ?? ''} ${sale['id'] ?? ''} ${sale['method'] ?? ''}'
            .toLowerCase();
    return searchable.contains(query);
  }).toList();
}

String formatPhtDateTime(String value) {
  final parsed = DateTime.tryParse(value);
  if (parsed == null) return value.isEmpty ? 'Unknown date' : value;

  final date = parsed.toUtc().add(const Duration(hours: 8));
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec'
  ];
  final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
  final minute = date.minute.toString().padLeft(2, '0');
  final meridiem = date.hour < 12 ? 'AM' : 'PM';
  return '${months[date.month - 1]} ${date.day}, ${date.year}, '
      '$hour:$minute $meridiem';
}

DateTime _dateOnly(DateTime value) =>
    DateTime(value.year, value.month, value.day);

DateTime _phtDateOnly(DateTime value) {
  final pht = value.toUtc().add(const Duration(hours: 8));
  return DateTime(pht.year, pht.month, pht.day);
}
