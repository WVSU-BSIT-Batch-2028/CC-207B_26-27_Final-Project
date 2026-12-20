// Record payment form (/shop/bookings/:bookingId/payment).
//
// * Kind: full / 50% down payment (before any payment) or balance (after).
// * Amount is pre-filled from the kind. Full and down amounts are fixed;
//   a balance payment may be partial.
// * Method: cash, GCash or bank transfer.
// * Shows the balance after this payment as staff type.
// * Validation (PaymentRules) is inline; the record_payment SQL function
//   checks the same rules again.
// * On success: snackbar, then back to the details screen with result true.
//
// Return penalties (0019): a returned booking that still owes a penalty
// gets the Penalty kind (and only that kind), pre-selected when opened with
// ?kind=penalty ("Record penalty payment"). The amount starts at the
// remaining penalty, may be partial, and is checked against it
// (PaymentRules.validatePenaltyAmount). It never changes the rental balance
// or the status; the sticky bar shows the penalty left after it.
//
// Shop-side redesign (Phase 2): grey page with sectioned white cards (the
// booking summary, then "Payment" with kind, amount and method), and the
// sticky bar shows the balance after this payment on the left and "Save
// payment" on the right, like the customer checkout (H1, H4). The rules and
// the save call are unchanged.
//
// OWNER: Member 3.

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:orange150_rental/core/router/route_names.dart';
import 'package:orange150_rental/core/theme/app_colors.dart';
import 'package:orange150_rental/core/utils/formatters.dart';
import 'package:orange150_rental/core/utils/validators.dart';
import 'package:orange150_rental/core/widgets/error_view.dart';
import 'package:orange150_rental/core/widgets/loading_view.dart';
import 'package:orange150_rental/core/widgets/shop_modal.dart';
import 'package:orange150_rental/features/shop_bookings/models/booking_rules.dart';
import 'package:orange150_rental/features/shop_bookings/models/payment_rules.dart';
import 'package:orange150_rental/features/shop_bookings/models/shop_booking.dart';
import 'package:orange150_rental/features/shop_bookings/services/shop_bookings_service.dart';
import 'package:orange150_rental/features/shop_bookings/widgets/detail_section.dart';
import 'package:orange150_rental/shared/models/booking.dart';
import 'package:orange150_rental/shared/models/booking_status.dart';
import 'package:orange150_rental/shared/models/payment.dart';
import 'package:orange150_rental/core/widgets/staff_form.dart';

/// The staff "Record Payment" screen.
class RecordPaymentScreen extends StatefulWidget {
  /// Creates the screen for [bookingId].
  const RecordPaymentScreen({
    super.key,
    required this.bookingId,
    this.initialKind,
  });

  /// Path parameter from the route (see shop_bookings_routes.dart).
  final String bookingId;

  /// Kind to pre-select when it applies, from ?kind=... (0019: "penalty"
  /// from "Record penalty payment"). Null picks the usual default.
  final PaymentKind? initialKind;

  /// URL query key for [initialKind], e.g. .../payment?kind=penalty.
  static const String kindParam = 'kind';

  @override
  State<RecordPaymentScreen> createState() => _RecordPaymentScreenState();
}

/// State for [RecordPaymentScreen]: loads the booking and saves a payment.
class _RecordPaymentScreenState extends State<RecordPaymentScreen> {
  final ShopBookingsService _service = ShopBookingsService();
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _amount = TextEditingController();

  ShopBooking? _booking;
  String? _loadError;
  bool _loading = true;

  PaymentKind _kind = PaymentKind.full;
  PaymentMethod _method = PaymentMethod.cash;

  /// True while the payment is being saved.
  bool _submitting = false;

  /// Error from the server after submit (shown above the button).
  String? _submitError;

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  /// Retry button: show the spinner and load again.
  Future<void> _reload() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    await _fetch();
  }

  /// Loads the booking and picks the default kind and amount.
  Future<void> _fetch() async {
    try {
      final booking = await _service.getBookingDetails(widget.bookingId);
      if (!mounted) return;
      final row = booking.booking;
      final kinds = PaymentRules.allowedKinds(paid: row.amountPaid);
      // Default: what the customer chose (full or 50%), or balance.
      final preferred = row.paymentOption == PaymentOption.half
          ? PaymentKind.down
          : PaymentKind.full;
      // 0019: a returned booking with a penalty due takes a penalty
      // payment (asked for with ?kind=penalty, or the only thing left).
      final penalty =
          BookingRules.canRecordPenaltyPayment(row) &&
          (widget.initialKind == PaymentKind.penalty ||
              !BookingRules.canRecordPayment(row));
      setState(() {
        _booking = booking;
        _loading = false;
        _kind = penalty
            ? PaymentKind.penalty
            : kinds.contains(preferred)
            ? preferred
            : kinds.first;
      });
      _fillAmount();
    } on ShopBookingsException catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = e.message;
        _loading = false;
      });
    }
  }

  /// Puts the suggested amount for [_kind] into the amount field.
  void _fillAmount() {
    final row = _booking!.booking;
    final amount = PaymentRules.suggestedAmount(
      _kind,
      total: row.totalAmount,
      paid: row.amountPaid,
      penaltyDue: row.penaltyDue, // 0019: pre-fill the remaining penalty
    );
    _amount.text = amount.toStringAsFixed(2);
  }

  /// True for a penalty payment (0019).
  bool get _isPenalty => _kind == PaymentKind.penalty;

  /// True when this booking takes any payment: a rental payment, or a
  /// penalty payment once returned (0019).
  static bool _canPay(Booking row) =>
      BookingRules.canRecordPayment(row) ||
      BookingRules.canRecordPenaltyPayment(row);

  /// Changes the kind and refills the amount.
  void _onKindChanged(PaymentKind kind) {
    setState(() {
      _kind = kind;
      _submitError = null;
    });
    _fillAmount();
  }

  /// Validates and saves the payment.
  Future<void> _submit() async {
    setState(() => _submitError = null);
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final amount = PaymentRules.parseAmount(_amount.text)!;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _submitting = true);
    try {
      final updated = await _service.recordPayment(
        bookingId: widget.bookingId,
        amount: amount,
        kind: _kind,
        method: _method,
      );
      if (!mounted) return;
      final reservedNow =
          _booking!.booking.status == BookingStatus.pending &&
          updated.status == BookingStatus.reserved;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            // 0019: penalty payments say so, and when the penalty is settled.
            _isPenalty
                ? 'Penalty payment of ${Formatters.peso(amount)} recorded.'
                      '${updated.hasPenaltyDue ? '' : ' Penalty paid in full.'}'
                : 'Payment of ${Formatters.peso(amount)} recorded.'
                      '${reservedNow ? ' Booking is now Reserved.' : ''}',
          ),
        ),
      );
      // Back to the details screen. If this page was opened directly from
      // a URL there is nothing to pop, so go to the details instead.
      if (context.canPop()) {
        context.pop(true);
      } else {
        context.go('${RoutePaths.shopBookings}/${widget.bookingId}');
      }
    } on ShopBookingsException catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _submitError = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final booking = _booking;
    final showForm =
        !_loading &&
        _loadError == null &&
        booking != null &&
        _canPay(booking.booking); // 0019: penalty payments too
    return Theme(
      data: staffFormTheme(Theme.of(context)),
      // Figma "Record Payments": a modal (ShopModalPage) with a white
      // header, one card and a footer with the balance after this payment.
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: const ShopModalHeader(title: 'Record Payments'),
        body: _buildBody(),
        bottomNavigationBar: showForm
            ? ShopModalFooter(
                // 0019: the penalty left when paying a penalty.
                label: _isPenalty
                    ? 'Penalty after this payment'
                    : 'Balance after this payment',
                amount: _balanceAfter(booking.booking),
                onCancel: _submitting ? () {} : null,
                action: FilledButton(
                  onPressed: _submitting ? null : _submit,
                  style: ShopModalFooter.primaryStyle,
                  child: _submitting
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Save Payment'),
                ),
              )
            : null,
      ),
    );
  }

  /// Loading, error, or the payment form.
  Widget _buildBody() {
    if (_loading) return const LoadingView(message: 'Loading booking...');
    final booking = _booking;
    if (_loadError != null || booking == null) {
      return ErrorView(
        message: _loadError ?? 'Could not load this booking.',
        onRetry: _reload,
      );
    }

    final row = booking.booking;
    if (!_canPay(row)) {
      final status = BookingRules.effectiveStatus(row);
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            // 0019: a returned booking can only take a penalty payment.
            status == BookingStatus.returned
                ? 'This booking has no penalty due.'
                : row.balance <= 0
                ? 'This booking is already paid in full.'
                : 'Payments cannot be recorded for a ${status.label} booking.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    // Keep the form readable on tablets and web.
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
            children: [
              // Figma: the summary and the form in one card.
              ShopModalCard(
                children: [
                  ..._summary(booking),
                  const ShopModalHeading(
                    'Payment',
                    icon: Icons.payments_outlined,
                  ),
                  _kindPicker(row),
                  const SizedBox(height: 16),
                  // Amount and method side by side when there is room.
                  LayoutBuilder(
                    builder: (context, box) => box.maxWidth >= 420
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: _amountField(row)),
                              const SizedBox(width: 16),
                              Expanded(child: _methodField()),
                            ],
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _amountField(row),
                              const SizedBox(height: 16),
                              _methodField(),
                            ],
                          ),
                  ),
                ],
              ),
              if (_submitError != null) ...[
                const SizedBox(height: 16),
                NoticeBox(
                  icon: Icons.error_outline,
                  color: AppColors.deepRed,
                  text: _submitError!,
                ),
              ],
              // Save payment is in the sticky bottom bar (see build).
            ],
          ),
        ),
      ),
    );
  }

  /// Booking reference, customer and current amounts (Figma: label on
  /// the left, value in a second column).
  List<Widget> _summary(ShopBooking booking) {
    final row = booking.booking;
    return [
      Row(
        children: [
          const Icon(Icons.receipt_long_outlined, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              row.referenceNo,
              style: const TextStyle(fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
      const SizedBox(height: 6),
      _line('Customer', booking.customerName),
      _line('Payment Option', row.paymentOption.label),
      _line('Total', Formatters.peso(row.totalAmount)),
      _line(
        'Paid so far',
        Formatters.peso(row.amountPaid),
        color: AppColors.maroon,
      ),
      _line('Balance', Formatters.peso(row.balance)),
      ..._penaltyLines(row),
    ];
  }

  /// One summary line.
  Widget _line(String label, String value, {Color? color}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(color: AppColors.textMuted, fontSize: 13),
          ),
        ),
        Expanded(
          child: Text(value, style: TextStyle(color: color, fontSize: 13)),
        ),
      ],
    ),
  );

  /// 0019: the return penalty, when paying it.
  List<Widget> _penaltyLines(Booking row) {
    return [
      if (_isPenalty) ...[
        _line('Penalty total', Formatters.peso(row.penaltyTotal)),
        _line('Penalty paid', Formatters.peso(row.penaltyPaid)),
        _line(
          'Penalty due',
          Formatters.peso(row.penaltyDue),
          color: AppColors.deepRed,
        ),
      ],
    ];
  }

  /// Full / down / balance. Kinds that do not apply are disabled.
  /// 0019: a returned booking shows only "Penalty" (rental payments and
  /// penalty payments never apply to the same booking at once).
  Widget _kindPicker(Booking row) {
    final allowed = PaymentRules.allowedKinds(paid: row.amountPaid);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Choose your mode of payment',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        // Figma toggle buttons; kinds that do not apply are disabled.
        StaffChoiceGroup<PaymentKind>(
          values: _isPenalty
              ? const [PaymentKind.penalty]
              : const [PaymentKind.full, PaymentKind.down, PaymentKind.balance],
          labelOf: (kind) => switch (kind) {
            PaymentKind.down => 'Down 50%',
            _ => kind.label,
          },
          selected: _kind,
          isEnabled: (kind) => _isPenalty || allowed.contains(kind),
          onChanged: _submitting ? null : _onKindChanged,
        ),
      ],
    );
  }

  /// Amount in pesos. Read-only for full and down payments.
  Widget _amountField(Booking row) {
    // Balance and penalty (0019) payments may be partial; full and down
    // are fixed by the kind.
    final fixed = _kind != PaymentKind.balance && !_isPenalty;
    return TextFormField(
      controller: _amount,
      readOnly: fixed,
      enabled: !_submitting,
      // UI audit #16: digits and one decimal point (max 2 decimals) only.
      inputFormatters: Validators.moneyFormatters,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      autovalidateMode: AutovalidateMode.onUserInteraction,
      decoration: InputDecoration(
        labelText: 'Amount',
        prefixText: '₱ ',
        hintText: 'e.g. 1500.00',
        helperText: fixed
            ? 'Set by the payment kind.'
            : _isPenalty
            ? 'Up to ${Formatters.peso(row.penaltyDue)} penalty due. '
                  'Partial payments are OK.'
            : 'Up to ${Formatters.peso(row.balance)}. Partial payments are OK.',
        helperMaxLines: 2,
      ),
      // Rebuild the running balance as staff type.
      onChanged: (_) => setState(() => _submitError = null),
      validator: (value) => PaymentRules.validateAmount(
        value,
        kind: _kind,
        total: row.totalAmount,
        paid: row.amountPaid,
        penaltyDue: row.penaltyDue, // 0019: checked for penalty payments
      ),
    );
  }

  /// Cash / GCash / bank transfer.
  Widget _methodField() {
    return DropdownButtonFormField<PaymentMethod>(
      initialValue: _method,
      decoration: const InputDecoration(labelText: 'Payment Method'),
      items: [
        for (final method in PaymentMethod.values)
          DropdownMenuItem(value: method, child: Text(method.label)),
      ],
      onChanged: _submitting
          ? null
          : (method) => setState(() => _method = method ?? _method),
      validator: (method) => method == null ? 'Choose a payment method.' : null,
    );
  }

  /// The balance left after the amount typed so far (same PaymentRules).
  /// 0019: for a penalty payment, the penalty left instead.
  double _balanceAfter(Booking row) {
    final amount = PaymentRules.parseAmount(_amount.text) ?? 0;
    if (_isPenalty) {
      return PaymentRules.penaltyAfter(
        penaltyDue: row.penaltyDue,
        amount: amount,
      );
    }
    return PaymentRules.balance(
      total: row.totalAmount,
      paid: row.amountPaid + (amount > 0 ? amount : 0),
    );
  }
}
