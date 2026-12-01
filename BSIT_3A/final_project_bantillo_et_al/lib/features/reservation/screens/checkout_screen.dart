// Reservation checkout (Figma "Checkout"), opened from the Book Now sheet
// with the chosen event date: /reserve/:itemId/checkout?date=yyyy-MM-dd
//
// White header "Checkout" with a close X, the Date / Checkout / Review
// steps, then compact cards:
//   Contact details   name, mobile, address; "Edit" opens a modal (full
//                     name, mobile, address, save address to profile)
//   Item              photo, name, size, price
//   Rental Schedule   pick-up / event / return; "Change" goes back
//   Fitting date      optional; "Choose date"
//   Measurements      optional; "Edit Fitting" opens a modal (sizes, notes,
//                     consent)
//   Payment Option    50% reservation fee or full payment, and Cash /
//                     GCash / Bank Transfer
//   Rental Agreement  "View Rental Agreement" opens a modal with the
//                     e-contract (RentalAgreementCard) and the typed
//                     typed signature (SignAndSubmitFields)
//   Additional Information  the note to the shop
//   Sticky bar        "Total ₱X · Pay now ₱Y" + "Submit request", disabled
//                     with a reason until the agreement is signed; the
//                     reason opens the agreement
// Missing contact details or a bad measurement open their modal on submit.
//
// Submitting calls create_reservation (0011), which stores the address,
// Facebook account, fitting date, note, payment method, typed signature
// and the exact terms shown (terms_snapshot), then opens the Request
// submitted screen.
//
// OWNER: Member 2.

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:orange150_rental/core/config/rental_terms.dart';
import 'package:orange150_rental/core/router/route_names.dart';
import 'package:orange150_rental/core/theme/app_colors.dart';
import 'package:orange150_rental/core/utils/error_messages.dart';
import 'package:orange150_rental/core/utils/formatters.dart';
import 'package:orange150_rental/core/utils/validators.dart';
import 'package:orange150_rental/core/widgets/error_view.dart';
import 'package:orange150_rental/core/widgets/loading_view.dart';
import 'package:orange150_rental/core/widgets/phone_form_field.dart';
import 'package:orange150_rental/core/widgets/sticky_action_bar.dart';
import 'package:orange150_rental/features/reservation/models/agreement_form.dart';
import 'package:orange150_rental/features/reservation/services/reservation_service.dart';
import 'package:orange150_rental/features/reservation/widgets/rental_agreement_card.dart';
import 'package:orange150_rental/features/reservation/widgets/sign_and_submit_fields.dart';
import 'package:orange150_rental/features/reservation/widgets/reservation_step_indicator.dart';
import 'package:orange150_rental/shared/models/booking.dart';
import 'package:orange150_rental/shared/models/item.dart';
import 'package:orange150_rental/shared/models/payment_plan.dart';

/// Everything the checkout needs, loaded together.
class _CheckoutData {
  const _CheckoutData({
    required this.item,
    required this.available,
    required this.fullName,
    required this.phone,
    required this.address,
    required this.measurements,
  });

  final Item item;

  /// False when the chosen dates were booked meanwhile.
  final bool available;
  final String fullName;
  final String phone;

  /// profiles.address ('' when not saved).
  final String address;
  final Map<String, dynamic>? measurements;
}

/// The checkout page.
class CheckoutScreen extends StatefulWidget {
  /// Creates the checkout for [itemId] on [eventDate] (null = bad link).
  const CheckoutScreen({super.key, required this.itemId, this.eventDate});

  /// Path parameter.
  final String itemId;

  /// From the ?date= query parameter.
  final DateTime? eventDate;

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

/// State for [CheckoutScreen]: contact, measurements, payment option and agreement.
class _CheckoutScreenState extends State<CheckoutScreen> {
  // Same measurement fields and ranges (inches) as the profile editor.
  static const Map<String, (String, double, double)> _measurementFields = {
    'chest': ('Chest', 10, 80),
    'waist': ('Waist', 10, 80),
    'hips': ('Hips', 10, 80),
    'shoulder': ('Shoulder', 6, 35),
    'height': ('Height', 24, 96),
    'inseam': ('Inseam', 8, 45),
  };

  final ReservationService _service = ReservationService();
  late Future<_CheckoutData> _future;

  // Card 1.
  final TextEditingController _name = TextEditingController();
  final TextEditingController _phone = TextEditingController();
  final TextEditingController _address = TextEditingController();

  // Card 3.
  DateTime? _fittingDate;

  // Card 4.
  final Map<String, TextEditingController> _measure = {
    for (final key in _measurementFields.keys) key: TextEditingController(),
  };
  final TextEditingController _measureNotes = TextEditingController();
  bool _measureConsent = false;

  // Card 5.
  PaymentOption _option = PaymentOption.half;
  PlannedPaymentMethod _method = PlannedPaymentMethod.gcash;

  // Card 1: save the address to the profile? (only when ticked)
  bool _saveAddress = false;
  String _profileAddress = '';

  // Card 6: e-contract fields and signature.
  final TextEditingController _facebook = TextEditingController();
  final TextEditingController _note = TextEditingController();
  final TextEditingController _shoeSize = TextEditingController();
  final TextEditingController _sleevesSize = TextEditingController();
  final TextEditingController _signature = TextEditingController();

  /// When the signature became valid (shown as "Signed on ..."); null
  /// while not signed.
  DateTime? _signedAt;

  bool _submitting = false;
  bool _prefilled = false;

  /// Signed = the typed name matches Card 1's full name (no separate
  /// checkbox). Submit request stays disabled until then.
  bool get _signed => AgreementRules.nameMatches(_signature.text, _name.text);

  /// Re-checks the signature after any change and keeps [_signedAt]: set
  /// when it becomes valid, cleared when it becomes invalid again.
  void _onSignatureChanged() {
    setState(() {
      if (_signed) {
        _signedAt ??= DateTime.now();
      } else {
        _signedAt = null;
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void dispose() {
    for (final c in [
      _name,
      _phone,
      _address,
      _measureNotes,
      _facebook,
      _note,
      _shoeSize,
      _sleevesSize,
      _signature,
      ..._measure.values,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Loads the item, checks the date is still free, and loads the profile.
  Future<_CheckoutData> _load() async {
    final date = widget.eventDate;
    if (date == null) throw StateError('missing date');
    final results = await Future.wait<Object?>([
      _service.getItem(widget.itemId),
      _service.isItemAvailable(itemId: widget.itemId, eventDate: date),
      _service.loadContact(),
      _service.loadSavedMeasurements(),
    ]);
    final contact = results[2]! as CheckoutContact;
    return _CheckoutData(
      item: results[0]! as Item,
      available: results[1]! as bool,
      fullName: contact.fullName,
      phone: contact.phone,
      address: contact.address,
      measurements: results[3] as Map<String, dynamic>?,
    );
  }

  /// Fills the fields once with the profile values.
  void _prefill(_CheckoutData data) {
    if (_prefilled) return;
    _prefilled = true;
    _name.text = data.fullName;
    _phone.text = Validators.normalizePhone(data.phone) ?? data.phone;
    _address.text = data.address;
    _profileAddress = data.address;
    final saved = data.measurements;
    if (saved != null) {
      for (final key in _measurementFields.keys) {
        if (saved[key] != null) _measure[key]!.text = '${saved[key]}';
      }
      _measureNotes.text = saved['notes'] as String? ?? '';
      _measureConsent = saved['consent_at'] != null;
    }
  }

  /// True when any measurement or note has been typed.
  bool get _hasMeasurements =>
      _measure.values.any((c) => c.text.trim().isNotEmpty) ||
      _measureNotes.text.trim().isNotEmpty;

  /// Preferred fitting date: from today until the day before pick-up.
  Future<void> _pickFittingDate(DateTime pickup) async {
    final today = DateUtils.dateOnly(DateTime.now());
    final last = pickup.subtract(const Duration(days: 1));
    if (last.isBefore(today)) return;
    final picked = await showDatePicker(
      context: context,
      initialDate: _fittingDate ?? today,
      firstDate: today,
      lastDate: last,
      helpText: 'Preferred fitting date',
    );
    if (picked != null) setState(() => _fittingDate = picked);
  }

  /// Everything on the rental agreement, from the other cards.
  AgreementForm _agreementForm(_CheckoutData data) => AgreementForm(
    fullName: _name.text.trim(),
    phone: _phone.text.trim(),
    address: _address.text.trim(),
    facebook: _facebook.text.trim(),
    item: data.item,
    eventDate: widget.eventDate!,
    fittingDate: _fittingDate,
    paymentOption: _option,
    method: _method,
    shoeSize: _shoeSize.text.trim(),
    longSleevesSize: _sleevesSize.text.trim(),
    waist: double.tryParse(_measure['waist']!.text.trim()),
    shoulder: double.tryParse(_measure['shoulder']!.text.trim()),
    adjustments: _measureNotes.text.trim(),
    note: _note.text.trim(),
  );

  /// Checks the form, then creates the booking and opens the review screen.
  Future<void> _submit(_CheckoutData data) async {
    final messenger = ScaffoldMessenger.of(context);
    if (!_signed) return; // button is disabled; safety net
    // The contact and measurement fields live in modals: check them here
    // and open the modal that needs fixing.
    final contactProblem = _contactProblem();
    if (contactProblem != null) {
      messenger.showSnackBar(SnackBar(content: Text(contactProblem)));
      await _editContact(data);
      return;
    }
    final measurementProblem = _measurementProblem();
    if (measurementProblem != null) {
      messenger.showSnackBar(SnackBar(content: Text(measurementProblem)));
      await _editMeasurements();
      return;
    }
    if (_hasMeasurements && !_measureConsent) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Tick the measurement consent box, or clear the measurements.',
          ),
        ),
      );
      return;
    }

    setState(() => _submitting = true);
    try {
      // 1. Keep the profile up to date with the contact details used. The
      //    address is saved to the profile only when the box is ticked.
      await _service.saveContact(
        fullName: _name.text,
        phone: _phone.text,
        address: _saveAddress ? _address.text : null,
      );

      // 2. Measurements (optional).
      final measurements = <String, dynamic>{};
      if (_hasMeasurements) {
        measurements.addAll({
          for (final key in _measurementFields.keys)
            key: double.tryParse(_measure[key]!.text.trim()),
          'notes': _measureNotes.text.trim().isEmpty
              ? null
              : _measureNotes.text.trim(),
        });
        await _service.saveMeasurements(measurements);
      }

      // Accessory sizes from the agreement travel with the measurements
      // snapshot (the measurements table itself only keeps body sizes).
      final snapshotMeasurements = {
        ...measurements,
        if (_shoeSize.text.trim().isNotEmpty)
          'shoe_size': _shoeSize.text.trim(),
        if (_sleevesSize.text.trim().isNotEmpty)
          'long_sleeves_size': _sleevesSize.text.trim(),
      };

      // 3. The booking with its signed e-contract (create_reservation,
      //    one transaction; it re-checks the signature too).
      final signedAt = _signedAt ?? DateTime.now();
      final form = _agreementForm(data);
      final booking = await _service.submitReservation(
        itemId: widget.itemId,
        eventDate: widget.eventDate!,
        paymentOption: _option,
        measurementsSnapshot: snapshotMeasurements,
        termsVersion: RentalTerms.version,
        // Card 1's name: the database checks the signature against
        // it (0012), not against the profile name.
        fullName: _name.text,
        signedName: _signature.text,
        termsAcknowledgedAt: signedAt,
        termsSnapshot: form.toSnapshot(
          signedName: _signature.text,
          signedAt: signedAt,
        ),
        paymentMethod: _method,
        address: _address.text,
        facebook: _facebook.text,
        fittingDate: _fittingDate,
        notes: _note.text,
      );
      if (!mounted) return;

      // go (not push): Back from "Request submitted" must not return here.
      // The payment method is now saved with the booking (no link value).
      context.goNamed(
        RouteNames.bookingConfirmation,
        pathParameters: {'bookingId': booking.id},
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _submitting = false);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(
              error,
              fallback: 'Could not submit your request. Please try again.',
            ),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_CheckoutData>(
      future: _future,
      builder: (context, snapshot) {
        final ready =
            snapshot.connectionState == ConnectionState.done &&
            !snapshot.hasError;
        final data = ready ? snapshot.requireData : null;
        if (data != null) _prefill(data);

        return Scaffold(
          backgroundColor: Colors.white,
          // Figma "Checkout": white header, back arrow and title.
          appBar: AppBar(
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            foregroundColor: _ink,
            automaticallyImplyLeading: false,
            leading: IconButton(
              tooltip: 'Back',
              onPressed: _submitting ? null : () => context.pop(),
              icon: const Icon(Icons.arrow_back_ios_new, size: 20),
            ),
            titleSpacing: 0,
            title: const Text(
              'Checkout',
              style: TextStyle(
                color: _ink,
                fontSize: 18,
                fontWeight: FontWeight.w600,
              ),
            ),
            shape: const Border(bottom: BorderSide(color: Color(0xFFEDE7DF))),
          ),
          body: switch (snapshot.connectionState) {
            ConnectionState.done when snapshot.hasError => ErrorView(
              message: widget.eventDate == null
                  ? 'Choose an event date on the item page first.'
                  : friendlyErrorMessage(
                      snapshot.error!,
                      fallback:
                          'Could not load the checkout. Please try again.',
                    ),
              onRetry: () => setState(() => _future = _load()),
            ),
            ConnectionState.done => _body(data!),
            _ => const LoadingView(message: 'Preparing your checkout...'),
          },
          bottomNavigationBar: data == null || !data.available
              ? null
              : _bottomBar(data),
        );
      },
    );
  }

  /// Sticky bar: totals on the left, Submit request on the right.
  Widget _bottomBar(_CheckoutData data) {
    final total = data.item.price;
    final now = PaymentPlan.dueNow(total, _option);
    return StickyActionBar(
      message: _signed
          ? null
          : 'Open "View Rental Agreement" to read and sign it before '
                'submitting.',
      // Tapping the reason opens the agreement (H5, H7).
      onMessageTap: _signed ? null : () => _openAgreement(data),
      leading: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Total ${Formatters.peso(total)}',
            style: const TextStyle(color: _muted, fontSize: 11),
          ),
          Text.rich(
            TextSpan(
              text: 'Pay now  ',
              style: const TextStyle(color: _muted, fontSize: 13),
              children: [
                TextSpan(
                  text: Formatters.peso(now),
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      action: FilledButton(
        onPressed: _signed && !_submitting ? () => _submit(data) : null,
        style: FilledButton.styleFrom(
          backgroundColor: const Color(0xFF751C2D),
          minimumSize: const Size.fromHeight(48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(11),
          ),
        ),
        child: _submitting
            ? const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Text('Confirm Reservation'),
      ),
    );
  }

  /// The checkout page for a loaded item.
  Widget _body(_CheckoutData data) {
    final event = widget.eventDate!;
    final pickup = event.subtract(const Duration(days: 1));
    final returnDay = event.add(const Duration(days: 1));
    final contactProblem = _contactProblem();
    final phone = Validators.normalizePhone(_phone.text) ?? _phone.text.trim();

    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ReservationStepIndicator(
            step: 2,
            labels: ['Date', 'Checkout', 'Review'],
          ),
          const SizedBox(height: 16),
          if (!data.available)
            _card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'These dates were just booked by someone else. '
                    'Please choose another date.',
                    style: TextStyle(color: AppColors.deepRed),
                  ),
                  const SizedBox(height: 8),
                  FilledButton(
                    onPressed: () => context.pop(),
                    child: const Text('Choose another date'),
                  ),
                ],
              ),
            ),

          // Contact details (edited in a modal).
          _card(
            title: 'Contact details',
            trailing: _chipButton('Edit', () => _editContact(data)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final line in [
                  _name.text.trim(),
                  if (phone.isNotEmpty) phone,
                  _address.text.trim(),
                ])
                  if (line.isNotEmpty) Text(line, style: _body12),
                if (contactProblem != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.error_outline,
                          size: 16,
                          color: AppColors.deepRed,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            contactProblem,
                            style: const TextStyle(
                              color: AppColors.deepRed,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),

          // Item.
          _card(
            title: 'Item',
            icon: Icons.checkroom_outlined,
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(5),
                  child: SizedBox(
                    width: 59,
                    height: 50,
                    child: data.item.photoUrls.isEmpty
                        ? const ColoredBox(
                            color: Color(0xFFEEEEEE),
                            child: Icon(Icons.checkroom),
                          )
                        : Image.network(
                            data.item.photoUrls.first,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) =>
                                const Icon(Icons.checkroom),
                          ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        data.item.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: _ink,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        '${data.item.type.label}  -  Size ${data.item.size}',
                        style: const TextStyle(color: _ink, fontSize: 10),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        Formatters.peso(data.item.price),
                        style: const TextStyle(
                          color: _price,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Rental schedule; Change goes back to pick another date.
          _card(
            title: 'Rental Schedule',
            trailing: _chipButton(
              'Change',
              _submitting ? null : () => context.pop(),
            ),
            child: Column(
              children: [
                _row('Pick-up', Formatters.date(pickup)),
                _row('Event', Formatters.date(event)),
                _row('Return', Formatters.date(returnDay)),
              ],
            ),
          ),

          // Preferred fitting date.
          _card(
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _fittingDate == null
                        ? 'Preferred fitting date (optional)\n'
                              'To be arranged with the shop'
                        : 'Preferred fitting date\n'
                              '${Formatters.date(_fittingDate!)}',
                    style: const TextStyle(color: Colors.black, fontSize: 12),
                  ),
                ),
                if (_fittingDate != null)
                  IconButton(
                    tooltip: 'Remove fitting date',
                    onPressed: () => setState(() => _fittingDate = null),
                    icon: const Icon(Icons.close, size: 18),
                  ),
                _outlineSmall(
                  icon: Icons.calendar_month_outlined,
                  _fittingDate == null ? 'Choose date' : 'Change date',
                  _submitting ? null : () => _pickFittingDate(pickup),
                ),
              ],
            ),
          ),

          // Measurements (edited in a modal).
          _card(
            child: Row(
              children: [
                const Padding(
                  padding: EdgeInsets.only(right: 8),
                  child: Icon(Icons.straighten, size: 20, color: _ink),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text.rich(
                        TextSpan(
                          text: 'Measurements ',
                          style: TextStyle(
                            color: _ink,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                          children: [
                            TextSpan(
                              text: '(optional)',
                              style: TextStyle(fontWeight: FontWeight.w400),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        _hasMeasurements
                            ? 'Saved measurements will be shared with the shop.'
                            : 'Helps the shop prepare your fit.',
                        style: const TextStyle(color: _muted, fontSize: 11),
                      ),
                    ],
                  ),
                ),
                _outlineSmall(
                  icon: Icons.edit_outlined,
                  'Edit Fitting',
                  _submitting ? null : _editMeasurements,
                ),
              ],
            ),
          ),

          // Payment option and method.
          _card(
            title: 'Payment Option',
            icon: Icons.account_balance_wallet_outlined,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _optionCard(
                  PaymentOption.half,
                  '50% reservation fee',
                  'Pay ${Formatters.peso(PaymentPlan.dueNow(data.item.price, PaymentOption.half))} now, '
                      '${Formatters.peso(PaymentPlan.balanceAfter(data.item.price, PaymentOption.half))} at pick-up. '
                      'Non-refundable.',
                ),
                const SizedBox(height: 8),
                _optionCard(
                  PaymentOption.full,
                  'Full Payment',
                  'Pay ${Formatters.peso(data.item.price)} now, nothing at pick-up.',
                ),
                const SizedBox(height: 16),
                const Text(
                  'Payment Method',
                  style: TextStyle(
                    color: _ink,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    for (final method in PlannedPaymentMethod.values) ...[
                      if (method != PlannedPaymentMethod.values.first)
                        const SizedBox(width: 8),
                      Expanded(child: _methodButton(method)),
                    ],
                  ],
                ),
              ],
            ),
          ),

          // Rental agreement: read and sign in a modal.
          _card(
            child: Column(
              children: [
                const Text(
                  'Rental Agreement Form',
                  style: TextStyle(
                    color: _ink,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                const Text.rich(
                  TextSpan(
                    text: 'Click ',
                    children: [
                      TextSpan(
                        text: 'View Rental Agreement',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      TextSpan(
                        text:
                            ' to review the rental terms, conditions, and '
                            'responsibilities before proceeding. Please read '
                            'it carefully to ensure you understand and agree '
                            'to the terms of your rental.',
                      ),
                    ],
                  ),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: _muted, fontSize: 11),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _submitting ? null : () => _openAgreement(data),
                    style: FilledButton.styleFrom(
                      // Darker than the design's #CC591D so white text
                      // passes WCAG AA.
                      backgroundColor: const Color(0xFFB04A14),
                      minimumSize: const Size.fromHeight(46),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(11),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    child: const Text('View Rental Agreement'),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      _signed ? Icons.check_circle : Icons.info_outline,
                      size: 16,
                      color: _signed ? AppColors.success : _muted,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        _signed
                            ? 'Signed as ${_signature.text.trim()}'
                            : 'Not signed yet',
                        style: TextStyle(
                          color: _signed ? AppColors.success : _muted,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Additional information (the note to the shop).
          _card(
            title: 'Additional Information',
            child: TextField(
              controller: _note,
              enabled: !_submitting,
              minLines: 4,
              maxLines: 6,
              maxLength: 500,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                hintText: 'e.g. I will pick up after 3 PM (optional)',
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
                isDense: true,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Modals
  // ---------------------------------------------------------------------------

  /// A bottom sheet with a title, scrolling [body] and a Done button that
  /// runs [onDone] (return false to keep the sheet open).
  Future<void> _sheet({
    required String title,
    required Widget Function(StateSetter setModal) body,
    bool Function()? onDone,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setModal) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.92,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 12, 8, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: const TextStyle(
                            color: _ink,
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close',
                        onPressed: () => Navigator.of(sheetContext).pop(),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(22, 4, 22, 8),
                    child: body(setModal),
                  ),
                ),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(22, 8, 22, 16),
                    child: FilledButton(
                      onPressed: () {
                        if (onDone == null || onDone()) {
                          Navigator.of(sheetContext).pop();
                        }
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF751C2D),
                        minimumSize: const Size.fromHeight(52),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        textStyle: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      child: const Text('Done'),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ).whenComplete(() {
      if (mounted) _onSignatureChanged(); // name may have changed
    });
  }

  /// Contact details: full name, mobile, address (+ save to profile).
  Future<void> _editContact(_CheckoutData data) {
    final formKey = GlobalKey<FormState>();
    return _sheet(
      title: 'Contact details',
      onDone: () => formKey.currentState?.validate() ?? false,
      body: (setModal) => Form(
        key: formKey,
        child: Column(
          children: [
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.name],
              autovalidateMode: AutovalidateMode.onUserInteraction,
              decoration: const InputDecoration(
                labelText: 'Full name *',
                hintText: 'e.g. Juan Dela Cruz',
              ),
              validator: (v) => Validators.required(v, fieldName: 'Full name'),
            ),
            const SizedBox(height: 12),
            PhoneFormField(controller: _phone, isRequired: true),
            const SizedBox(height: 12),
            TextFormField(
              controller: _address,
              textCapitalization: TextCapitalization.words,
              autofillHints: const [AutofillHints.fullStreetAddress],
              maxLength: 200,
              textInputAction: TextInputAction.done,
              onChanged: (_) => setModal(() {}),
              decoration: const InputDecoration(
                labelText: 'Address (optional)',
                helperText: 'Barangay and city, e.g. Jaro, Iloilo City',
              ),
            ),
            // Only offered when the address differs from the profile; the
            // profile changes only if the customer ticks it.
            if (_address.text.trim() != _profileAddress)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _saveAddress,
                onChanged: (v) {
                  setState(() => _saveAddress = v ?? false);
                  setModal(() {});
                },
                title: const Text('Save this address to my profile'),
              ),
          ],
        ),
      ),
    );
  }

  /// Measurements, fitting notes and the sharing consent.
  Future<void> _editMeasurements() {
    final formKey = GlobalKey<FormState>();
    return _sheet(
      title: 'Measurements (optional)',
      onDone: () => formKey.currentState?.validate() ?? false,
      body: (setModal) => Form(
        key: formKey,
        child: Column(
          children: [
            for (final entry in _measurementFields.entries) ...[
              TextFormField(
                controller: _measure[entry.key],
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: Validators.measurementFormatters,
                autovalidateMode: AutovalidateMode.onUserInteraction,
                textInputAction: TextInputAction.next,
                onChanged: (_) => setModal(() {}),
                decoration: InputDecoration(
                  labelText: entry.value.$1,
                  hintText: Validators.measurementHints[entry.key],
                  suffixText: 'in',
                ),
                validator: (v) => Validators.numberRange(
                  v,
                  min: entry.value.$2,
                  max: entry.value.$3,
                  fieldName: entry.value.$1,
                  isRequired: false,
                  unit: 'inches',
                ),
              ),
              const SizedBox(height: 8),
            ],
            TextFormField(
              controller: _measureNotes,
              maxLength: 500,
              maxLines: 2,
              onChanged: (_) => setModal(() {}),
              decoration: const InputDecoration(
                labelText: 'Fitting notes (optional)',
                hintText: 'e.g. Prefers a looser fit at the waist',
              ),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _measureConsent,
              onChanged: (v) {
                setState(() => _measureConsent = v ?? false);
                setModal(() {});
              },
              title: const Text(
                'I consent to sharing these measurements with the shop.',
              ),
              subtitle: const Text('Only needed if you entered any.'),
            ),
          ],
        ),
      ),
    );
  }

  /// The rental agreement (read-only form, terms, optional fields) and
  /// the typed signature. Done without a
  /// valid signature keeps the sheet open, highlights the name field and
  /// scrolls to it.
  Future<void> _openAgreement(_CheckoutData data) {
    var showErrors = false;
    StateSetter? refresh;
    final signKey = GlobalKey(debugLabel: 'signature');
    return _sheet(
      // Figma: the form itself is the heading; only the close X shows.
      title: '',
      onDone: () {
        if (_signed) return true;
        refresh?.call(() => showErrors = true);
        // Scroll the signature into view after the error rebuild.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final target = signKey.currentContext;
          if (target != null) {
            Scrollable.ensureVisible(
              target,
              duration: const Duration(milliseconds: 300),
              alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
            );
          }
        });
        return false;
      },
      body: (setModal) {
        refresh = setModal;
        void changed() {
          _onSignatureChanged();
          setModal(() {});
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            RentalAgreementCard(
              form: _agreementForm(data),
              facebook: _facebook,
              note: _note,
              shoeSize: _shoeSize,
              longSleevesSize: _sleevesSize,
              enabled: !_submitting,
              onChanged: changed,
            ),
            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 8),
            SignAndSubmitFields(
              key: signKey,
              showErrors: showErrors,
              fullName: _name.text.trim(),
              signature: _signature,
              signedAt: _signedAt,
              enabled: !_submitting,
              onChanged: changed,
            ),
          ],
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Pieces
  // ---------------------------------------------------------------------------

  /// What is missing in the contact details, or null when complete.
  String? _contactProblem() {
    if (!_prefilled) return null;
    return Validators.required(_name.text, fieldName: 'Full name') ??
        Validators.phone(_phone.text);
  }

  /// The first invalid measurement, or null.
  String? _measurementProblem() {
    for (final entry in _measurementFields.entries) {
      final error = Validators.numberRange(
        _measure[entry.key]!.text,
        min: entry.value.$2,
        max: entry.value.$3,
        fieldName: entry.value.$1,
        isRequired: false,
      );
      if (error != null) return error;
    }
    return null;
  }

  /// White card with the soft grey border of the design.
  Widget _card({
    String? title,
    IconData? icon,
    Widget? trailing,
    required Widget child,
  }) {
    return Container(
      margin: const EdgeInsets.fromLTRB(25, 0, 25, 10),
      padding: const EdgeInsets.fromLTRB(18, 12, 14, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: const Color(0x6B6F696B), width: 0.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null || trailing != null) ...[
            Row(
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 20, color: _ink),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Text(
                    title ?? '',
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                ?trailing,
              ],
            ),
            const SizedBox(height: 8),
          ],
          child,
        ],
      ),
    );
  }

  /// Small grey button ("Edit", "Change").
  Widget _chipButton(String label, VoidCallback? onPressed) => TextButton(
    onPressed: onPressed,
    style: TextButton.styleFrom(
      backgroundColor: const Color(0xFFE7E7E7),
      foregroundColor: Colors.black,
      minimumSize: const Size(61, 36),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      textStyle: const TextStyle(fontSize: 12),
    ),
    child: Text(label),
  );

  /// Small outlined button ("Choose date", "Edit Fitting").
  Widget _outlineSmall(
    String label,
    VoidCallback? onPressed, {
    IconData? icon,
  }) => OutlinedButton.icon(
    onPressed: onPressed,
    icon: icon == null ? null : Icon(icon, size: 16),
    style: OutlinedButton.styleFrom(
      foregroundColor: Colors.black,
      minimumSize: const Size(0, 36),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      side: const BorderSide(color: Colors.black, width: 0.5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      textStyle: const TextStyle(fontSize: 11),
    ),
    label: Text(label),
  );

  /// One payment option card with a check box; the chosen one is maroon.
  Widget _optionCard(PaymentOption option, String title, String subtitle) {
    final selected = _option == option;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: _submitting ? null : () => setState(() => _option = option),
        borderRadius: BorderRadius.circular(9),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(9),
            border: Border.all(
              color: selected ? AppColors.maroon : const Color(0xFF6F696B),
              width: selected ? 1.6 : 0.8,
            ),
          ),
          child: Row(
            children: [
              Icon(
                selected ? Icons.check_box : Icons.check_box_outline_blank,
                color: selected ? AppColors.maroon : Colors.black,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: Colors.black,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: const TextStyle(color: _muted, fontSize: 11),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Cash / GCash / Bank Transfer; the chosen one is maroon.
  Widget _methodButton(PlannedPaymentMethod method) {
    final selected = _method == method;
    return Semantics(
      selected: selected,
      child: OutlinedButton(
        onPressed: _submitting ? null : () => setState(() => _method = method),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 40),
          padding: const EdgeInsets.symmetric(horizontal: 4),
          backgroundColor: selected ? AppColors.maroon : Colors.white,
          foregroundColor: selected ? Colors.white : Colors.black,
          side: BorderSide(
            color: selected ? AppColors.maroon : Colors.black,
            width: 0.5,
          ),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
          textStyle: const TextStyle(fontSize: 12),
        ),
        child: Text(method.label, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    );
  }

  /// One label and value row.
  Widget _row(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      children: [
        Expanded(child: Text(label, style: _body12)),
        Text(
          value,
          style: const TextStyle(
            color: _muted,
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    ),
  );
}

// Figma "Checkout" colors.
const Color _ink = Color(0xFF173432);
const Color _muted = Color(0xFF525252);
const Color _price = Color(0xFF490C17);
const TextStyle _body12 = TextStyle(color: _muted, fontSize: 12);

/// Reads the ?date= query parameter (yyyy-MM-dd); null when missing/bad.
DateTime? parseCheckoutDate(String? value) {
  final parsed = DateTime.tryParse(value ?? '');
  return parsed == null
      ? null
      : DateTime(parsed.year, parsed.month, parsed.day);
}
