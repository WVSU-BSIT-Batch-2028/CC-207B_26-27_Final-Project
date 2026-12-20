import 'package:clinch_owner/core/outbox.dart';
import 'package:clinch_owner/ui/receipt_history.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('saved receipt opens a detail card with line items',
      (tester) async {
    const receipt = <String, dynamic>{
      'id': 'receipt-1',
      'merchant': 'Panay-Negros Food Distributors',
      'date': '2026-11-30',
      'currency': 'PHP',
      'subtotal': '6000.00',
      'tax': '810.00',
      'total': '6810.00',
      'lineItems': [
        {
          'description': 'Coffee beans',
          'quantity': '2',
          'unitPrice': '3000.00',
          'amount': '6000.00'
        }
      ]
    };

    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SavedReceiptsSection(
      receipts: const <Json>[receipt],
      title: 'Saved supplier receipts',
      emptyMessage: 'No reviewed receipts saved yet.',
    ))));

    await tester.tap(find.text('Panay-Negros Food Distributors'));
    await tester.pumpAndSettle();

    expect(find.text('Receipt details'), findsOneWidget);
    expect(find.text('Coffee beans'), findsOneWidget);
    expect(find.text('Subtotal'), findsOneWidget);
    expect(find.text('Tax'), findsOneWidget);
    expect(find.text('Receipt image is not stored.'), findsOneWidget);
  });
}
