// "Request submitted" screen, shown after checkout (customer redesign,
// Phase 1): success icon, reference number, "Pay ₱Y by <deadline>",
// payment instructions for the chosen method (GCash number with Copy),
// the shop contact, and "View my booking" / "Back to browse".
//
// Reached with go (not push) from checkout, so Back does not return to
// the submitted form. Shop details come from core/config/shop_contact.dart.
//
// OWNER: Member 2.

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:orange150_rental/core/config/shop_contact.dart';
import 'package:orange150_rental/core/router/route_names.dart';
import 'package:orange150_rental/core/theme/app_colors.dart';
import 'package:orange150_rental/core/utils/formatters.dart';
import 'package:orange150_rental/core/widgets/contact_shop.dart';
import 'package:orange150_rental/core/widgets/error_view.dart';
import 'package:orange150_rental/core/widgets/loading_view.dart';
import 'package:orange150_rental/core/widgets/payment_instructions.dart';
import 'package:orange150_rental/core/widgets/payment_proof.dart';
import 'package:orange150_rental/core/widgets/status_chip.dart';
import 'package:orange150_rental/features/reservation/services/reservation_service.dart';
import 'package:orange150_rental/features/reservation/widgets/reservation_step_indicator.dart';
import 'package:orange150_rental/shared/models/booking.dart';
import 'package:orange150_rental/shared/models/payment_plan.dart';

/// The Request submitted screen.
class BookingConfirmationScreen extends StatefulWidget {
  /// Creates the screen for [bookingId]. The payment method chosen at
  /// checkout is read from the booking (bookings.preferred_payment_method,
  /// migration 0011), not from the link.
  const BookingConfirmationScreen({super.key, required this.bookingId});

  /// Path parameter.
  final String bookingId;

  @override
  State<BookingConfirmationScreen> createState() =>
      _BookingConfirmationScreenState();
}

/// State for [BookingConfirmationScreen]: loads the new booking.
class _BookingConfirmationScreenState extends State<BookingConfirmationScreen> {
  final ReservationService _service = ReservationService();
  late Future<Booking> _future = _service.getBooking(widget.bookingId);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: Colors.white,
      // Figma "Review Booking": white header like Checkout. Back goes to
      // My Bookings (the submitted checkout is not reopened).
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        foregroundColor: _ink,
        automaticallyImplyLeading: false,
        leading: IconButton(
          tooltip: 'Back to My Bookings',
          onPressed: () => context.go(RoutePaths.myBookings),
          icon: const Icon(Icons.arrow_back_ios_new, size: 20),
        ),
        titleSpacing: 0,
        title: const Text(
          'Review Booking',
          style: TextStyle(
            color: _ink,
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      body: FutureBuilder<Booking>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const LoadingView(message: 'Loading your request...');
          }
          if (snapshot.hasError) {
            return ErrorView(
              message:
                  'Your request was sent, but this page could not load. '
                  'Try again, or open My Bookings.',
              onRetry: () => setState(
                () => _future = _service.getBooking(widget.bookingId),
              ),
            );
          }
          return _content(snapshot.requireData, theme);
        },
      ),
    );
  }

  /// The review page for the submitted booking.
  Widget _content(Booking booking, ThemeData theme) {
    final payNow = PaymentPlan.dueNow(
      booking.totalAmount,
      booking.paymentOption,
    );
    final deadline = booking.expiresAt;

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        const ReservationStepIndicator(
          step: 3,
          labels: ['Date', 'Checkout', 'Review'],
        ),
        const SizedBox(height: 16),
        // Success header.
        const Icon(Icons.check_circle, size: 56, color: AppColors.success),
        const SizedBox(height: 8),
        const Text(
          'Request submitted',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: _ink,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        Center(child: StatusChip.booking(booking.displayStatus())),
        const SizedBox(height: 16),

        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Reference number',
                style: TextStyle(color: _muted, fontSize: 12),
              ),
              Row(
                children: [
                  Expanded(
                    child: SelectableText(
                      booking.referenceNo,
                      style: const TextStyle(
                        color: _ink,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Copy reference number',
                    onPressed: () => copyWithSnack(
                      context,
                      booking.referenceNo,
                      'Reference number copied.',
                    ),
                    icon: const Icon(Icons.copy, size: 20),
                  ),
                ],
              ),
              const Divider(height: 12),
              // What to pay, and by when.
              Text(
                deadline == null
                    ? 'Pay ${Formatters.peso(payNow)} to reserve your dates'
                    : 'Pay ${Formatters.peso(payNow)} by '
                          '${Formatters.dateTime(deadline)}',
                style: const TextStyle(
                  color: AppColors.maroon,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${booking.paymentOption.label}. Unpaid requests expire at '
                'the deadline. Strictly no down payment, no reservation.',
                style: const TextStyle(color: _muted, fontSize: 12),
              ),
            ],
          ),
        ),

        // Payment instructions for the chosen method (shared widget, the
        // same as on booking details).
        _card(
          title: 'How to Pay?',
          child: PaymentInstructions(
            method: booking.preferredPaymentMethod,
            referenceNo: booking.referenceNo,
          ),
        ),

        // 0022: GCash / bank screenshot for the shop to check (not cash).
        if (booking.preferredPaymentMethod != 'cash')
          _card(
            title: 'Payment Screenshot',
            child: PaymentProofUpload(booking: booking),
          ),

        _card(
          title: 'Shop details',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                ShopContact.name,
                style: const TextStyle(color: _ink, fontSize: 14),
              ),
              Text(
                ShopContact.address,
                style: const TextStyle(color: _muted, fontSize: 12),
              ),
              const SizedBox(height: 10),
              Center(
                child: OutlinedButton(
                  onPressed: () => showContactShopDialog(context),
                  style: _outlined,
                  child: const Text('Contact Details'),
                ),
              ),
            ],
          ),
        ),

        Padding(
          padding: const EdgeInsets.fromLTRB(40, 16, 40, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FilledButton(
                onPressed: () =>
                    context.go('${RoutePaths.myBookings}/${booking.id}'),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF751C2D),
                  minimumSize: const Size.fromHeight(50),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                child: const Text('View my booking'),
              ),
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: () => context.goNamed(RouteNames.browse),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF751C2D),
                  side: const BorderSide(color: Color(0xFF751C2D)),
                  minimumSize: const Size.fromHeight(50),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                child: const Text('Back to Browse'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Small outlined maroon button (Figma "Contact Details").
  static final ButtonStyle _outlined = OutlinedButton.styleFrom(
    foregroundColor: AppColors.maroon,
    side: const BorderSide(color: AppColors.maroon, width: 0.8),
    minimumSize: const Size(160, 36),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    textStyle: const TextStyle(fontSize: 12),
  );

  /// White card with a thin grey outline, like the Checkout cards.
  Widget _card({String? title, required Widget child}) => Container(
    margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
    padding: const EdgeInsets.fromLTRB(16, 12, 12, 14),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(9),
      border: Border.all(color: const Color(0x6B6F696B), width: 0.5),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null) ...[
          Semantics(
            header: true,
            child: Text(
              title,
              style: const TextStyle(
                color: _ink,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],
        child,
      ],
    ),
  );
}

/// Checkout colors (Figma).
const Color _ink = Color(0xFF173432);
const Color _muted = Color(0xFF525252);
