import 'dart:convert';

import 'package:flutter/material.dart';

import '../core/outbox.dart';

const _actionLabels = <String, String>{
  'application.create': 'Application received',
  'booking.create': 'Reservation created',
  'booking.status': 'Reservation updated',
  'customer.register': 'Customer registered',
  'demo.seed': 'Demo data loaded',
  'employee.create': 'Employee added',
  'employee.status': 'Employee access changed',
  'job.create': 'Job opening posted',
  'job.status': 'Job opening status changed',
  'job.update': 'Job opening updated',
  'product.create': 'Product added',
  'product.update': 'Product updated',
  'purchase_receipt.create': 'Supplier receipt saved',
  'sale.create': 'Sale recorded',
  'sale.sync': 'Sale synced',
  'session.login': 'Signed in',
  'terminal.reconcile': 'Receipt issue resolved',
  'terminal.reconciled': 'Receipt reconciled',
  'terminal.review': 'Receipt sent for review',
};

String auditActionCode(Json entry) =>
    "${entry['action'] ?? entry['type'] ?? 'Activity'}";

String auditActionLabel(Json entry) {
  final code = auditActionCode(entry);
  return _actionLabels[code] ??
      code.replaceAll(RegExp(r'[._]+'), ' ').replaceFirstMapped(
          RegExp(r'^[a-z]'), (match) => match.group(0)!.toUpperCase());
}

String auditActorLabel(Json entry) =>
    "${entry['actorName'] ?? entry['actor'] ?? entry['actorId'] ?? entry['userId'] ?? 'System'}";

String auditDetailsLabel(Json entry) {
  final value = entry['details'] ?? entry['detail'] ?? entry['entityId'];
  if (value == null) return '—';
  return value is String ? value : jsonEncode(value);
}

List<Json> filterAuditEntries({
  required List<Json> entries,
  String search = '',
  String action = 'all',
  DateTimeRange? dateRange,
}) {
  final query = search.trim().toLowerCase();
  final start = dateRange == null ? null : _dateOnly(dateRange.start);
  final end = dateRange == null ? null : _dateOnly(dateRange.end);

  return entries.where((entry) {
    final entryAction = auditActionCode(entry);
    if (action != 'all' && entryAction != action) return false;

    final createdAt = DateTime.tryParse('${entry['createdAt'] ?? ''}');
    if (start != null || end != null) {
      if (createdAt == null) return false;
      final activityDate = _phtDateOnly(createdAt);
      if (start != null && activityDate.isBefore(start)) return false;
      if (end != null && activityDate.isAfter(end)) return false;
    }

    if (query.isEmpty) return true;
    final searchable =
        '$entryAction ${auditActionLabel(entry)} ${auditActorLabel(entry)} ${auditDetailsLabel(entry)}'
            .toLowerCase();
    return searchable.contains(query);
  }).toList();
}

DateTime _dateOnly(DateTime value) =>
    DateTime(value.year, value.month, value.day);

DateTime _phtDateOnly(DateTime value) {
  final pht = value.toUtc().add(const Duration(hours: 8));
  return DateTime(pht.year, pht.month, pht.day);
}
