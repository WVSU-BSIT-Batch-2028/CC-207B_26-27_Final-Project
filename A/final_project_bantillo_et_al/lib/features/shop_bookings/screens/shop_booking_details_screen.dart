// Staff booking details: customer, measurements snapshot, items, dates,
// payment summary and history, e-contract indicator and the status actions
// allowed by BookingRules:
//   * Record payment  -> /shop/bookings/:bookingId/payment
//   * Mark picked up  -> /shop/checklist/release/:bookingId (checklist feature)
//   * Mark returned   -> /shop/checklist/return/:bookingId  (checklist feature)
//   * Cancel booking  -> confirmation dialog, then update_booking_status
// The checklist screens are opened BY PATH; this feature does not import
// the checklist feature.
//
// Used two ways: as a full page (/shop/bookings/:bookingId) and, with
// embedded: true, as the side panel of the bookings list on wide screens.
//
// Customer redesign 2 (Phase 1), same layout as the customer details:
//   * the header shows only "Booking Details" and the reference number
//   * "Booking status" is the FIRST card (shared BookingStatusCard): status
//     chip, status in words, what to do next, the payment deadline, the
//     timeline (Requested, Reserved, Picked up, Returned) and ONE primary
//     action for the next step (Record payment / Mark picked up / Mark
//     returned). The Actions card keeps only the other actions (H1, H2, H8).
//   No rule changed: the same BookingRules decide which actions exist.
//
// Shop-side redesign (Phase 2): grey page, cards in the customer details
// order (status, customer, item, schedule, payment, signed agreement,
// measurements), and the actions in a StickyActionBar: one filled button
// for the next step, the others outlined, Cancel red with a confirmation
// (H4, H5, H7, H8). The next-step button left the status card.
//
// Return penalties (0019): when the booking has a penalty, a "Penalty"
// card (late fee, damage charge, damage notes, total, paid and "Penalty
// due: ₱X" or "Penalty paid" in green). While a penalty is due the sticky
// bar's main button is "Record penalty payment", which opens Record
// payment with ?kind=penalty, and the bar shows the penalty due.
//
// OWNER: Member 3.

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:orange150_rental/core/widgets/confirm_dialog.dart';
import 'package:orange150_rental/core/router/route_names.dart';
import 'package:orange150_rental/core/theme/app_colors.dart';
import 'package:orange150_rental/core/utils/formatters.dart';
import 'package:orange150_rental/core/widgets/agreement_document.dart';
import 'package:orange150_rental/core/widgets/booking_status_card.dart';
import 'package:orange150_rental/core/widgets/brand_app_bar.dart';
import 'package:orange150_rental/core/widgets/error_view.dart';
import 'package:orange150_rental/core/widgets/loading_view.dart';
import 'package:orange150_rental/core/widgets/payment_proof.dart';
import 'package:orange150_rental/core/widgets/sticky_action_bar.dart';
import 'package:orange150_rental/features/shop_bookings/models/booking_rules.dart';
import 'package:orange150_rental/features/shop_bookings/models/payment_rules.dart';
import 'package:orange150_rental/features/shop_bookings/models/shop_booking.dart';
import 'package:orange150_rental/features/shop_bookings/models/staff_status_text.dart';
import 'package:orange150_rental/features/shop_bookings/screens/record_payment_screen.dart';
import 'package:orange150_rental/features/shop_bookings/services/shop_bookings_service.dart';
import 'package:orange150_rental/features/shop_bookings/widgets/detail_section.dart';
import 'package:orange150_rental/shared/models/booking.dart';
import 'package:orange150_rental/shared/models/booking_status.dart';
import 'package:orange150_rental/shared/models/payment.dart';

/// The staff "Booking Details" screen.
class ShopBookingDetailsScreen extends StatefulWidget {
  /// Creates the screen for [bookingId].
  const ShopBookingDetailsScreen({
    super.key,
    required this.bookingId,
    this.embedded = false,
    this.onChanged,
  });

  /// Path parameter from the route (see shop_bookings_routes.dart).
  final String bookingId;

  /// True inside the list's side panel: no Scaffold / AppBar of its own.
  final bool embedded;

  /// Called after this screen changed the booking (payment, cancel...),
  /// so the list can refresh.
  final VoidCallback? onChanged;

  /// Width from which sections are shown in two columns.
  static const double twoColumnBreakpoint = 520;

  @override
  State<ShopBookingDetailsScreen> createState() =>
      _ShopBookingDetailsScreenState();
}

/// State for [ShopBookingDetailsScreen]: loads the booking and runs staff actions.
class _ShopBookingDetailsScreenState extends State<ShopBookingDetailsScreen> {
  final ShopBookingsService _service = ShopBookingsService();

  ShopBooking? _booking;
  String? _error;
  bool _loading = true;

  /// True while a cancel request is running.
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  /// Shows the spinner again, then loads (Retry button).
  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    await _fetch();
  }

  /// Loads the booking. Old data stays on screen while it loads, so
  /// pull-to-refresh does not flash a spinner.
  Future<void> _fetch() async {
    try {
      final booking = await _service.getBookingDetails(widget.bookingId);
      if (!mounted) return;
      setState(() {
        _booking = booking;
        _error = null;
        _loading = false;
      });
    } on ShopBookingsException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  /// Reloads and tells the list something changed.
  Future<void> _afterChange() async {
    widget.onChanged?.call();
    await _fetch();
  }

  /// Opens a route and reloads when coming back.
  Future<void> _pushAndReload(String path) async {
    await context.push<Object?>(path);
    if (mounted) await _afterChange();
  }

  /// Record payment form (same feature).
  void _recordPayment() =>
      _pushAndReload('${RoutePaths.shopBookings}/${widget.bookingId}/payment');

  /// Record payment with the Penalty kind pre-selected (0019).
  void _recordPenaltyPayment() => _pushAndReload(
    '${RoutePaths.shopBookings}/${widget.bookingId}/payment'
    '?${RecordPaymentScreen.kindParam}=${PaymentKind.penalty.dbValue}',
  );

  /// Release checklist (checklist feature, by path).
  void _markPickedUp() => _pushAndReload(
    RoutePaths.releaseChecklist.replaceFirst(':bookingId', widget.bookingId),
  );

  /// Return checklist (checklist feature, by path).
  void _markReturned() => _pushAndReload(
    RoutePaths.returnChecklist.replaceFirst(':bookingId', widget.bookingId),
  );

  /// Asks for confirmation, then cancels.
  Future<void> _cancel(Booking booking) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Are you sure you want to cancel this booking?',
      message: 'This action cannot be undone.',
      cancelLabel: 'Keep booking',
      confirmLabel: 'Cancel booking',
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await _service.cancelBooking(booking.id);
      messenger.showSnackBar(
        SnackBar(content: Text('Booking ${booking.referenceNo} cancelled.')),
      );
      await _afterChange();
    } on ShopBookingsException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final body = _buildBody();
    final booking = _booking;
    // Shop-side redesign: the actions in a sticky bottom bar (once loaded).
    final bar = booking == null || _error != null
        ? null
        : _actionBar(booking.booking);
    // Figma "Bookings Details": white cards on the light blush page.
    const background = AppColors.blush;
    if (widget.embedded) {
      // Side panel: no Scaffold, so the bar goes under the scrolling body.
      return ColoredBox(
        color: background,
        child: Column(
          children: [
            Expanded(child: body),
            ?bar,
          ],
        ),
      );
    }
    return Scaffold(
      backgroundColor: background,
      // Customer redesign 2: shared header with the Orange 150 mark (H4):
      // only the title and the reference number.
      appBar: BrandAppBar(
        // Staff header: dark maroon, as on the Dashboard.
        backgroundColor: AppColors.maroonDeep,
        showLogo: false, // no hanger mark on staff headers
        titleWidget: _HeaderTitle(reference: _booking?.booking.referenceNo),
      ),
      body: body,
      bottomNavigationBar: bar,
    );
  }

  /// Loading, error, or the booking details.
  Widget _buildBody() {
    if (_loading && _booking == null) {
      return const LoadingView(message: 'Loading booking...');
    }
    final booking = _booking;
    if (_error != null || booking == null) {
      return ErrorView(
        message: _error ?? 'Could not load this booking.',
        onRetry: _load,
      );
    }

    return RefreshIndicator(
      onRefresh: _fetch,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final twoColumns =
              constraints.maxWidth >=
              ShopBookingDetailsScreen.twoColumnBreakpoint;

          // Figma "Bookings Details": status, payment and its history on
          // the left; customer, rental details, measurements and the
          // e-contract on the right. The actions are in the sticky bar.
          final left = [
            _statusCard(booking),
            _paymentSection(booking.booking),
            // 0019: only when the return set a penalty.
            if (booking.booking.penaltyTotal > 0) _penaltySection(booking),
            _historySection(booking),
          ];
          final right = [
            _customerSection(booking),
            _rentalSection(booking),
            _measurementsSection(booking.booking),
            _contractSection(booking.booking),
          ];

          return SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.embedded) _panelHeading(booking.booking),
                if (twoColumns)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: Column(children: left)),
                      const SizedBox(width: 16),
                      Expanded(child: Column(children: right)),
                    ],
                  )
                else ...[
                  ...left,
                  ...right,
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  /// Customer redesign 2: the "Booking status" card (it replaces the old
  /// header with the reference, status chip, requested date and expired
  /// notice; the requested date is now the first timeline step and the
  /// expired text is the next step).
  Widget _statusCard(ShopBooking booking) {
    final row = booking.booking;
    final status = BookingRules.effectiveStatus(row);
    final card = BookingStatusCard(
      status: status,
      statusText: StaffStatusText.words(status),
      nextStep: StaffStatusText.nextStep(row, status),
      deadline: status == BookingStatus.pending ? row.expiresAt : null,
      steps: booking.timeline,
      // Shop-side redesign: the next-step button moved to the sticky bar
      // with the other actions, so it is not shown twice (H8).
      margin: const EdgeInsets.only(bottom: 12),
    );
    return card;
  }

  /// Side panel (no app bar): "BOOKING DETAILS" and the reference at the
  /// top left, above both columns (Figma).
  Widget _panelHeading(Booking row) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'BOOKING DETAILS',
          style: TextStyle(
            color: AppColors.textMuted,
            fontSize: 11,
            letterSpacing: 1.1,
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 16),
          child: Text(
            'Ref ${row.referenceNo}',
            style: const TextStyle(color: AppColors.inkDark, fontSize: 18),
          ),
        ),
      ],
    );
  }

  /// The ONE filled button for the next step, chosen with the same
  /// BookingRules as before: a payment is owed first, then pick-up, then
  /// return. Null when nothing is next.
  Widget? _primaryAction(Booking booking) {
    if (BookingRules.canRecordPayment(booking)) {
      return FilledButton.icon(
        onPressed: _busy ? null : _recordPayment,
        icon: const Icon(Icons.add_card),
        label: Text(
          booking.status == BookingStatus.pending
              ? 'Record payment to reserve'
              : 'Record balance payment',
        ),
      );
    }
    if (BookingRules.canMarkPickedUp(booking)) {
      return FilledButton.icon(
        onPressed: _busy ? null : _markPickedUp,
        icon: const Icon(Icons.outbox_outlined),
        label: const Text('Mark Pick-up'),
      );
    }
    if (BookingRules.canMarkReturned(booking)) {
      return FilledButton.icon(
        onPressed: _busy ? null : _markReturned,
        icon: const Icon(Icons.assignment_return_outlined),
        label: const Text('Mark returned'),
      );
    }
    // 0019: after the return, collect any penalty still due.
    if (BookingRules.canRecordPenaltyPayment(booking)) {
      return FilledButton.icon(
        onPressed: _busy ? null : _recordPenaltyPayment,
        icon: const Icon(Icons.add_card),
        label: const Text('Record penalty payment'),
      );
    }
    return null;
  }

  /// Return penalties (0019): what the return charged and what is paid.
  Widget _penaltySection(ShopBooking booking) {
    final row = booking.booking;
    final charges = booking.returnCharges;
    final notes = charges?.damageNotes ?? '';
    return DetailSection(
      title: 'Penalty',
      icon: Icons.report_outlined,
      children: [
        if (charges != null) ...[
          DetailRow(label: 'Late fee', value: Formatters.peso(charges.lateFee)),
          DetailRow(
            label: 'Damage charge',
            value: Formatters.peso(charges.damageCharge),
          ),
          if (notes.isNotEmpty) DetailRow(label: 'Damage notes', value: notes),
        ],
        DetailRow(label: 'Total', value: Formatters.peso(row.penaltyTotal)),
        DetailRow(label: 'Paid', value: Formatters.peso(row.penaltyPaid)),
        // Due in red, or settled in green; icon + text, never color only.
        if (row.hasPenaltyDue)
          NoticeBox(
            icon: Icons.error_outline,
            color: AppColors.deepRed,
            text: 'Penalty due: ${Formatters.peso(row.penaltyDue)}',
          )
        else
          const NoticeBox(
            icon: Icons.check_circle_outline,
            color: AppColors.success,
            text: 'Penalty paid',
          ),
      ],
    );
  }

  /// Customer name and mobile number.
  Widget _customerSection(ShopBooking booking) {
    final phone = booking.customerPhone ?? '';
    final row = booking.booking;
    return DetailSection(
      title: 'Customer',
      icon: Icons.person_outline,
      children: [
        DetailRow(label: 'Name', value: booking.customerName),
        // The name given at checkout (0012); the signature is checked
        // against it, and it can differ from the account name.
        if ((row.customerFullName ?? '').isNotEmpty)
          DetailRow(label: 'Name on booking', value: row.customerFullName!),
        DetailRow(
          label: 'Mobile',
          value: phone.isEmpty ? 'Not provided' : phone,
        ),
        // E-contract details given at checkout (Phase 2), when present.
        if ((row.facebookAccount ?? '').isNotEmpty)
          DetailRow(label: 'Facebook', value: row.facebookAccount!),
        if ((row.customerAddress ?? '').isNotEmpty)
          DetailRow(label: 'Address', value: row.customerAddress!),
        if (row.preferredPaymentMethod != null)
          DetailRow(
            label: 'Will pay by',
            value: PaymentMethod.labelFor(row.preferredPaymentMethod!),
          ),
        if (row.preferredFittingDate != null)
          DetailRow(
            label: 'Fitting date',
            value: Formatters.date(row.preferredFittingDate!),
          ),
        if ((row.notes ?? '').isNotEmpty)
          DetailRow(label: 'Note', value: row.notes!),
      ],
    );
  }

  /// Measurements copied into the booking when the customer booked.
  Widget _measurementsSection(Booking booking) {
    const labels = {
      'chest': 'Chest',
      'waist': 'Waist',
      'hips': 'Hips',
      'shoulder': 'Shoulder',
      'height': 'Height',
      'inseam': 'Inseam',
    };
    final snapshot = booking.measurementsSnapshot ?? const {};
    final rows = <Widget>[
      for (final entry in labels.entries)
        if (snapshot[entry.key] != null)
          DetailRow(label: entry.value, value: '${snapshot[entry.key]} in'),
    ];
    final notes = (snapshot['notes'] as String? ?? '').trim();

    return DetailSection(
      title: 'Measurements',
      icon: Icons.straighten,
      children: [
        if (rows.isEmpty && notes.isEmpty)
          const Text('No measurements were saved with this booking.'),
        ...rows,
        if (notes.isNotEmpty) DetailRow(label: 'Notes', value: notes),
      ],
    );
  }

  /// Figma "Rental details": the item(s), then pick-up, return and event
  /// dates in one card.
  Widget _rentalSection(ShopBooking booking) {
    final row = booking.booking;
    return DetailSection(
      title: 'Rental details',
      icon: Icons.checkroom_outlined,
      children: [
        DetailRow(
          label: 'Item',
          value: booking.items.isEmpty
              ? 'No items on this booking.'
              : [
                  for (final item in booking.items)
                    '${item.name} (size ${item.size})',
                ].join('\n'),
        ),
        DetailRow(label: 'Pick-up', value: Formatters.date(row.pickupDate)),
        DetailRow(label: 'Return', value: Formatters.date(row.returnDate)),
        DetailRow(label: 'Event Date', value: Formatters.date(row.eventDate)),
      ],
    );
  }

  /// "Customer acknowledged rental terms on (date)" or a warning.
  Widget _contractSection(Booking booking) {
    final acknowledgedAt = booking.termsAcknowledgedAt;
    final version = booking.termsVersion;
    return DetailSection(
      title: 'E-contract',
      icon: Icons.assignment_turned_in_outlined,
      children: [
        // Phase 2: bookings signed with a typed name.
        if (booking.isSigned)
          NoticeBox(
            icon: Icons.verified_outlined,
            color: AppColors.success,
            text:
                'Customer signed as ${booking.signedName}'
                '${acknowledgedAt == null ? '' : ' on ${Formatters.dateTime(acknowledgedAt)}'}'
                '${version == null ? '' : ' (terms version $version)'}.',
          )
        else if (acknowledgedAt != null)
          NoticeBox(
            icon: Icons.verified_outlined,
            color: AppColors.success,
            text:
                'Customer acknowledged rental terms on '
                '${Formatters.dateTime(acknowledgedAt)}'
                '${version == null ? '' : ' (version $version)'}.',
          )
        else
          const NoticeBox(
            icon: Icons.warning_amber_rounded,
            color: AppColors.warningOrange,
            text:
                'The customer has NOT acknowledged the rental terms. '
                'Ask them to accept the terms before releasing the items.',
          ),
        if (booking.termsSnapshot != null)
          Align(
            alignment: Alignment.centerRight,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.maroon,
                backgroundColor: const Color(0xFFFBE9EB),
                side: const BorderSide(color: AppColors.maroon, width: 0.8),
                minimumSize: const Size(0, 36),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                ),
                textStyle: const TextStyle(fontSize: 12),
              ),
              iconAlignment: IconAlignment.end,
              onPressed: () => showSignedAgreement(
                context,
                snapshot: booking.termsSnapshot!,
                signedName: booking.signedName ?? '',
                signedAt: acknowledgedAt,
                version: version,
                customerFullName: booking.customerFullName,
              ),
              icon: const Icon(Icons.arrow_forward, size: 16),
              label: const Text('View Agreement'),
            ),
          ),
      ],
    );
  }

  /// Total, paid, balance and payment option.
  Widget _paymentSection(Booking booking) {
    return DetailSection(
      title: 'Payment',
      icon: Icons.payments_outlined,
      children: [
        DetailRow(label: 'Payment option', value: booking.paymentOption.label),
        DetailRow(label: 'Total', value: Formatters.peso(booking.totalAmount)),
        DetailRow(
          label: 'Amount paid',
          value: Formatters.peso(booking.amountPaid),
        ),
        DetailRow(
          label: 'Balance',
          value: Formatters.peso(booking.balance),
          emphasize: true,
        ),
        DetailRow(
          label: 'Status',
          value: BookingRules.paymentStatusLabel(booking),
        ),
        // 0022: the customer's GCash / bank screenshot. Check the amount,
        // then use Record payment; the screenshot alone does not pay.
        if (booking.hasPaymentProof) ...[
          const SizedBox(height: 8),
          Text(
            booking.paymentProofAt == null
                ? 'Payment screenshot'
                : 'Payment screenshot · sent '
                      '${Formatters.dateTime(booking.paymentProofAt!.toLocal())}',
          ),
          const SizedBox(height: 4),
          PaymentProofImage(path: booking.paymentProofPath!),
        ],
      ],
    );
  }

  /// List of recorded payments.
  Widget _historySection(ShopBooking booking) {
    return DetailSection(
      title: 'Payment history',
      icon: Icons.receipt_long_outlined,
      children: [
        if (booking.payments.isEmpty) const Text('No payments recorded yet.'),
        for (final payment in booking.payments)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.check_circle_outline),
            title: Text(
              '${Formatters.peso(payment.amount)} · ${payment.kind.label}',
            ),
            subtitle: Text(
              [
                PaymentMethod.labelFor(payment.method),
                if (payment.createdAt != null)
                  Formatters.dateTime(payment.createdAt!),
              ].join(' · '),
            ),
          ),
      ],
    );
  }

  /// Shop-side redesign (Phase 2): the staff actions in a sticky bottom
  /// bar, always reachable (H7): ONE filled button for the next step
  /// (_primaryAction, same BookingRules as before), and the other actions
  /// as outlined buttons above it; Cancel is red and still asks first (H5).
  /// Null when no action is allowed (returned, cancelled, expired).
  Widget? _actionBar(Booking booking) {
    final primary = _primaryAction(booking);
    final secondary = <Widget>[
      // UI audit #31: only ONE filled button. While a balance is owed,
      // "Record balance payment" is primary and this one is outlined.
      if (BookingRules.canMarkPickedUp(booking) &&
          BookingRules.canRecordPayment(booking))
        OutlinedButton(
          onPressed: _busy ? null : _markPickedUp,
          child: const Text('Mark Pick-up'),
        ),
      if (BookingRules.canCancel(booking))
        OutlinedButton(
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.deepRed,
            side: const BorderSide(color: AppColors.deepRed),
          ),
          onPressed: _busy ? null : () => _cancel(booking),
          child: _busy
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Cancel booking'),
        ),
    ];
    if (primary == null && secondary.isEmpty) return null;

    // Figma "Bookings Details" (side panel): one slim bar, the balance on
    // the left and compact buttons on the right.
    if (widget.embedded) {
      final message =
          BookingRules.canMarkPickedUp(booking) && booking.balance > 0
          ? 'Collect the ${Formatters.peso(booking.balance)} balance before '
                'releasing the items.'
          : null;
      return Material(
        color: Colors.white,
        child: Container(
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: Color(0xFFEDE7E7))),
          ),
          padding: const EdgeInsets.fromLTRB(20, 10, 16, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (message != null) ...[
                Text(
                  message,
                  textAlign: TextAlign.end,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 6),
              ],
              Row(
                children: [
                  _balanceSummary(booking),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 8,
                      runSpacing: 8,
                      children: [...secondary, ?primary],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    return StickyActionBar(
      // Why the items cannot be released yet (H1, H9).
      message: BookingRules.canMarkPickedUp(booking) && booking.balance > 0
          ? 'Collect the ${Formatters.peso(booking.balance)} balance before '
                'releasing the items.'
          : null,
      // Balance on the left, like Record payment and the checklists.
      leading: _balanceSummary(booking),
      // With no next step, the last other action takes the main place.
      secondary: primary == null
          ? secondary.sublist(0, secondary.length - 1)
          : secondary,
      action: primary ?? secondary.last,
    );
  }

  /// "Balance ₱875.00" (or "Fully paid") for the bar's left side.
  /// 0019: while a penalty is due, "Penalty due ₱300.00" instead.
  Widget _balanceSummary(Booking booking) {
    final theme = Theme.of(context);
    if (BookingRules.canRecordPenaltyPayment(booking)) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Penalty due', style: theme.textTheme.bodySmall),
          Text(
            Formatters.peso(booking.penaltyDue),
            style: theme.textTheme.titleMedium?.copyWith(
              color: AppColors.deepRed,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Balance', style: theme.textTheme.bodySmall),
        Text(
          booking.balance > 0 ? Formatters.peso(booking.balance) : 'Paid',
          style: theme.textTheme.titleMedium?.copyWith(
            color: booking.balance > 0 ? AppColors.deepRed : AppColors.success,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }
}

/// Header title: "Booking Details" and, once loaded, "Ref O150-..."
/// (customer redesign 2: the status itself is in the status card).
class _HeaderTitle extends StatelessWidget {
  const _HeaderTitle({this.reference});

  final String? reference;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Booking Details', maxLines: 1),
        if (reference != null)
          Text(
            'Ref $reference',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.normal),
          ),
      ],
    );
  }
}
