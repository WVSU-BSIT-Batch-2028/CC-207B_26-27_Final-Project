import 'package:flutter/material.dart';

import '../core/outbox.dart';

const receiptGold = Color(0xFFD8B56A);

class SavedReceiptsSection extends StatelessWidget {
  const SavedReceiptsSection({
    super.key,
    required this.receipts,
    required this.title,
    required this.emptyMessage,
    this.limit,
  });

  final List<Json> receipts;
  final String title;
  final String emptyMessage;
  final int? limit;

  @override
  Widget build(BuildContext context) {
    final visible = limit == null ? receipts : receipts.take(limit!).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        if (receipts.isEmpty)
          Text(emptyMessage, style: const TextStyle(color: Colors.white54)),
        for (final receipt in visible)
          Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: ListTile(
              leading:
                  const Icon(Icons.receipt_long_outlined, color: receiptGold),
              title: Text(_receiptValue(receipt['merchant'])),
              subtitle: Text(_receiptSummary(receipt)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => showPurchaseReceiptDetails(context, receipt),
            ),
          ),
        if (visible.length < receipts.length)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('Showing ${visible.length} of ${receipts.length}',
                style: const TextStyle(color: Colors.white54, fontSize: 12)),
          ),
      ],
    );
  }
}

Future<void> showPurchaseReceiptDetails(
    BuildContext context, Json receipt) async {
  final rawLineItems = receipt['lineItems'];
  final lineItems = rawLineItems is List
      ? rawLineItems
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
      : const <Json>[];

  await showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Receipt details'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_receiptValue(receipt['merchant']),
                  style: const TextStyle(
                      fontSize: 19, fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              Text(_receiptValue(receipt['date']),
                  style: const TextStyle(color: Colors.white54)),
              const SizedBox(height: 16),
              _detailRow('Currency', _receiptValue(receipt['currency'])),
              _detailRow('Subtotal', _receiptValue(receipt['subtotal'])),
              _detailRow('Tax', _receiptValue(receipt['tax'])),
              _detailRow(
                'Total',
                _receiptValue(receipt['total']),
                emphasized: true,
              ),
              const Divider(height: 28),
              const Text('Line items',
                  style: TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              if (lineItems.isEmpty)
                const Text('No line items were recorded.',
                    style: TextStyle(color: Colors.white54)),
              for (final item in lineItems)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(_receiptValue(item['description'])),
                            const SizedBox(height: 2),
                            Text(
                              '${_receiptValue(item['quantity'])} × ${_receiptValue(item['unitPrice'])}',
                              style: const TextStyle(
                                  color: Colors.white54, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(_receiptValue(item['amount']),
                          textAlign: TextAlign.end),
                    ],
                  ),
                ),
              const SizedBox(height: 12),
              const Text('Receipt image is not stored.',
                  style: TextStyle(color: Colors.white54, fontSize: 12)),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    ),
  );
}

Widget _detailRow(String label, String value, {bool emphasized = false}) =>
    Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(label,
                style: TextStyle(
                    color: emphasized ? receiptGold : Colors.white70,
                    fontWeight:
                        emphasized ? FontWeight.w600 : FontWeight.normal)),
          ),
          Text(value,
              style: TextStyle(
                  color: emphasized ? receiptGold : null,
                  fontWeight:
                      emphasized ? FontWeight.w700 : FontWeight.normal)),
        ],
      ),
    );

String _receiptSummary(Json receipt) {
  final date = _receiptValue(receipt['date']);
  final currency = _receiptValue(receipt['currency']);
  final total = _receiptValue(receipt['total']);
  final amount =
      [if (currency != '—') currency, if (total != '—') total].join(' ');
  return [if (date != '—') date, if (amount.isNotEmpty) amount].join(' · ');
}

String _receiptValue(dynamic value) {
  if (value == null || value.toString().trim().isEmpty) return '—';
  return value.toString();
}
