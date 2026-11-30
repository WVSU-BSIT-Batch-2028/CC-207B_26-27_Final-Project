import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../core/outbox.dart';
import '../data/owner_controller.dart';
import 'receipt_history.dart';

class ReceiptScannerDialog extends StatefulWidget {
  const ReceiptScannerDialog({super.key, required this.controller});
  final OwnerController controller;

  @override
  State<ReceiptScannerDialog> createState() => _ReceiptScannerDialogState();
}

class _ReceiptScannerDialogState extends State<ReceiptScannerDialog> {
  final _merchant = TextEditingController();
  final _date = TextEditingController();
  final _currency = TextEditingController();
  final _subtotal = TextEditingController();
  final _tax = TextEditingController();
  final _total = TextEditingController();
  final List<_LineItemDraft> _lineItems = [];
  bool _hasDraft = false;
  String? _message;

  @override
  void dispose() {
    _merchant.dispose();
    _date.dispose();
    _currency.dispose();
    _subtotal.dispose();
    _tax.dispose();
    _total.dispose();
    _clearLineItems();
    super.dispose();
  }

  void _clearLineItems() {
    for (final item in _lineItems) {
      item.dispose();
    }
    _lineItems.clear();
  }

  Future<void> _scan() async {
    if (_hasDraft) {
      final discard = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
                title: const Text('Discard this draft?'),
                content: const Text(
                    'Your edits will be lost if you scan another image.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Keep editing')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Discard draft'))
                ],
              ));
      if (discard != true || !mounted) return;
    }
    if (!widget.controller.receiptScanningConfigured) {
      setState(() =>
          _message = 'Receipt scanning is not configured in this app build.');
      return;
    }
    if (widget.controller.firebaseOwnerUid == null) {
      setState(() => _message =
          'Verify the Firebase Owner connection in Workspace first.');
      return;
    }
    if (!widget.controller.online) {
      setState(() =>
          _message = 'Connect to the business API before scanning a receipt.');
      return;
    }

    final selected = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp'],
      allowMultiple: false,
      withData: true,
    );
    if (selected == null || selected.files.isEmpty || !mounted) return;
    final file = selected.files.single;
    if (file.size > 5 * 1024 * 1024) {
      setState(() => _message = 'Choose an image that is 5 MB or smaller.');
      return;
    }
    final Uint8List? bytes = file.bytes;
    if (bytes != null && bytes.length > 5 * 1024 * 1024) {
      setState(() => _message = 'Choose an image that is 5 MB or smaller.');
      return;
    }
    if (bytes == null || bytes.isEmpty) {
      setState(() => _message = 'The selected image could not be read.');
      return;
    }
    final mimeType = switch (file.extension?.toLowerCase()) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'webp' => 'image/webp',
      _ => null
    };
    if (mimeType == null) {
      setState(() => _message = 'Use a JPEG, PNG, or WebP image.');
      return;
    }

    Json? extracted;
    final success = await widget.controller.run(() async {
      extracted =
          await widget.controller.extractPurchaseReceipt(bytes, mimeType);
    });
    if (!mounted) return;
    if (!success || extracted == null) {
      setState(() =>
          _message = widget.controller.error ?? 'Receipt extraction failed.');
      return;
    }
    final result = extracted!;
    final lines = result['lineItems'];
    setState(() {
      _merchant.text = '${result['merchant'] ?? ''}';
      _date.text = '${result['date'] ?? ''}';
      _currency.text = '${result['currency'] ?? ''}';
      _subtotal.text = '${result['subtotal'] ?? ''}';
      _tax.text = '${result['tax'] ?? ''}';
      _total.text = '${result['total'] ?? ''}';
      _clearLineItems();
      if (lines is List) {
        for (final line in lines.whereType<Map>()) {
          _lineItems.add(_LineItemDraft.from(Map<String, dynamic>.from(line)));
        }
      }
      _hasDraft = true;
      _message = null;
    });
  }

  Future<void> _save() async {
    if (!_hasDraft) return;
    if (_merchant.text.trim().isEmpty || _total.text.trim().isEmpty) {
      setState(() => _message = 'Enter the merchant and total before saving.');
      return;
    }

    final data = <String, dynamic>{
      'merchant': _merchant.text.trim(),
      'date': _date.text.trim(),
      'currency': _currency.text.trim(),
      'subtotal': _subtotal.text.trim(),
      'tax': _tax.text.trim(),
      'total': _total.text.trim(),
      'lineItems': _lineItems.map((item) => item.toJson()).toList()
    };
    final success = await widget.controller.run(() async {
      await widget.controller.savePurchaseReceipt(data);
    });
    if (!mounted) return;
    if (!success) {
      setState(() =>
          _message = widget.controller.error ?? 'Receipt could not be saved.');
      return;
    }
    setState(() {
      _merchant.clear();
      _date.clear();
      _currency.clear();
      _subtotal.clear();
      _tax.clear();
      _total.clear();
      _clearLineItems();
      _hasDraft = false;
      _message = 'Reviewed receipt saved. Keep the physical receipt.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final size = MediaQuery.sizeOf(context);
    return Dialog(
      child: ConstrainedBox(
        constraints: BoxConstraints(
            maxWidth: 900, maxHeight: size.height * 0.9, minWidth: 320),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                const Expanded(
                    child: Text('Supplier receipt scanner',
                        style: TextStyle(
                            fontSize: 23, fontWeight: FontWeight.w700))),
                IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close))
              ]),
              const SizedBox(height: 8),
              const Text(
                  'Choose a clear receipt photo. The image is sent to Google Gemini for extraction and is not saved by Clinch. Keep the physical receipt.',
                  style: TextStyle(color: Colors.white70, height: 1.5)),
              const SizedBox(height: 14),
              if (!c.receiptScanningConfigured)
                const _InfoMessage(
                    'Configure the receipt extraction Function in this app build.'),
              if (c.receiptScanningConfigured && c.firebaseOwnerUid == null)
                const _InfoMessage(
                    'Verify the Firebase Owner connection in Workspace before scanning.'),
              if (c.receiptScanningConfigured &&
                  c.firebaseOwnerUid != null &&
                  !c.online)
                const _InfoMessage(
                    'Connect to the business API before scanning.'),
              if (_message != null) ...[
                const SizedBox(height: 12),
                _InfoMessage(_message!)
              ],
              const SizedBox(height: 12),
              Wrap(spacing: 10, runSpacing: 10, children: [
                FilledButton.icon(
                    onPressed: c.busy ||
                            !c.receiptScanningConfigured ||
                            c.firebaseOwnerUid == null ||
                            !c.online
                        ? null
                        : _scan,
                    icon: const Icon(Icons.document_scanner_outlined),
                    label: Text(_hasDraft
                        ? 'Scan another receipt'
                        : 'Choose receipt image')),
                if (_hasDraft)
                  OutlinedButton.icon(
                      onPressed: c.busy ? null : _save,
                      icon: const Icon(Icons.save_outlined),
                      label: const Text('Save reviewed receipt'))
              ]),
              if (_hasDraft) ...[
                const SizedBox(height: 12),
                const Text(
                    'Review and correct the extracted fields before saving. Keep the physical receipt; the image is not retained.',
                    style: TextStyle(color: receiptGold, height: 1.4)),
              ],
              const SizedBox(height: 14),
              Expanded(
                  child: SingleChildScrollView(
                      child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_hasDraft) _draftForm(),
                  const SizedBox(height: 20),
                  SavedReceiptsSection(
                      receipts: c.records('purchaseReceipts'),
                      title: 'Recently saved',
                      emptyMessage: 'No reviewed receipts saved yet.',
                      limit: 10)
                ],
              )))
            ],
          ),
        ),
      ),
    );
  }

  Widget _draftForm() => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Review extracted data',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
          const SizedBox(height: 12),
          Wrap(spacing: 12, runSpacing: 12, children: [
            _field(_merchant, 'Merchant', 320),
            _field(_date, 'Date (YYYY-MM-DD)', 180),
            _field(_currency, 'Currency (ISO code)', 160),
            _field(_subtotal, 'Subtotal', 160),
            _field(_tax, 'Tax', 160),
            _field(_total, 'Total (required)', 160)
          ]),
          const SizedBox(height: 20),
          Row(children: [
            const Expanded(
                child: Text('Line items',
                    style:
                        TextStyle(fontSize: 17, fontWeight: FontWeight.w600))),
            TextButton.icon(
                onPressed: () =>
                    setState(() => _lineItems.add(_LineItemDraft())),
                icon: const Icon(Icons.add),
                label: const Text('Add line'))
          ]),
          for (var index = 0; index < _lineItems.length; index++)
            _lineItemCard(index, _lineItems[index])
        ],
      );

  Widget _field(TextEditingController controller, String label, double width) =>
      SizedBox(
          width: width,
          child: TextField(
              controller: controller,
              decoration: InputDecoration(labelText: label),
              keyboardType: label.contains('Date')
                  ? TextInputType.datetime
                  : TextInputType.text));

  Widget _lineItemCard(int index, _LineItemDraft item) => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Wrap(spacing: 10, runSpacing: 8, children: [
            _field(item.description, 'Description', 280),
            _field(item.quantity, 'Quantity', 110),
            _field(item.unitPrice, 'Unit price', 130),
            _field(item.amount, 'Amount', 130),
            IconButton(
                tooltip: 'Remove line',
                onPressed: () => setState(() {
                      _lineItems.removeAt(index).dispose();
                    }),
                icon: const Icon(Icons.delete_outline))
          ]),
        ),
      );
}

class _InfoMessage extends StatelessWidget {
  const _InfoMessage(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Material(
        color: const Color(0xFF47351C),
        borderRadius: BorderRadius.circular(8),
        child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              const Icon(Icons.info_outline, size: 18),
              const SizedBox(width: 8),
              Expanded(child: Text(text, style: const TextStyle(fontSize: 12)))
            ])),
      );
}

class _LineItemDraft {
  _LineItemDraft({
    String description = '',
    String quantity = '',
    String unitPrice = '',
    String amount = '',
  })  : description = TextEditingController(text: description),
        quantity = TextEditingController(text: quantity),
        unitPrice = TextEditingController(text: unitPrice),
        amount = TextEditingController(text: amount);

  factory _LineItemDraft.from(Json value) => _LineItemDraft(
        description: '${value['description'] ?? ''}',
        quantity: '${value['quantity'] ?? ''}',
        unitPrice: '${value['unitPrice'] ?? ''}',
        amount: '${value['amount'] ?? ''}',
      );

  final TextEditingController description;
  final TextEditingController quantity;
  final TextEditingController unitPrice;
  final TextEditingController amount;

  Json toJson() => {
        'description': description.text.trim(),
        'quantity': quantity.text.trim(),
        'unitPrice': unitPrice.text.trim(),
        'amount': amount.text.trim()
      };

  void dispose() {
    description.dispose();
    quantity.dispose();
    unitPrice.dispose();
    amount.dispose();
  }
}
