// Return penalties (0019), no Supabase:
//   * total penalty = late fee + damage charge (centavo-exact)
//   * damage notes are required once a damage charge is set
//   * penalty payment amount: > 0, at most 2 decimals, not more than due
//   * Booking.penaltyDue / hasPenaltyDue and the 'penalty' payment kind
//   * who may record a penalty payment, the "Penalty due" list filter and
//     the dashboard's "Unpaid penalties" link
// Run with: flutter test test/features/return_penalties_test.dart

import 'package:flutter_test/flutter_test.dart';

import 'package:orange150_rental/features/checklist/models/checklist_rules.dart';
import 'package:orange150_rental/features/shop_bookings/models/booking_rules.dart';
import 'package:orange150_rental/features/shop_bookings/models/payment_rules.dart';
import 'package:orange150_rental/features/shop_bookings/models/shop_booking_filter.dart';
import 'package:orange150_rental/features/shop_dashboard/models/dashboard_section.dart';
import 'package:orange150_rental/shared/models/booking.dart';
import 'package:orange150_rental/shared/models/booking_status.dart';
import 'package:orange150_rental/shared/models/payment.dart';

Booking _booking({
  BookingStatus status = BookingStatus.returned,
  double penaltyTotal = 0,
  double penaltyPaid = 0,
}) => Booking(
  id: 'b1',
  referenceNo: 'O150-TEST',
  customerId: 'c1',
  status: status,
  paymentOption: PaymentOption.full,
  totalAmount: 3500,
  amountPaid: 3500,
  pickupDate: DateTime(2026, 12, 23),
  eventDate: DateTime(2026, 12, 24),
  returnDate: DateTime(2026, 12, 25),
  penaltyTotal: penaltyTotal,
  penaltyPaid: penaltyPaid,
);

void main() {
  group('total penalty', () {
    test('late fee + damage charge', () {
      expect(ChecklistRules.totalPenalty(lateFee: 400, damageCharge: 500), 900);
      expect(ChecklistRules.totalPenalty(lateFee: 0, damageCharge: 0), 0);
      // Centavo-exact (0.1 + 0.2 is not 0.30000000000000004).
      expect(ChecklistRules.totalPenalty(lateFee: 0.1, damageCharge: 0.2), 0.3);
      // Negative parts never lower the total.
      expect(ChecklistRules.totalPenalty(lateFee: -50, damageCharge: 100), 100);
    });

    test('each field: 0 or more, at most 2 decimals', () {
      expect(ChecklistRules.validateLateFee('400'), isNull);
      expect(ChecklistRules.validateDamageCharge('0'), isNull);
      expect(
        ChecklistRules.validateLateFee('-1'),
        'Enter a late fee of 0 or more.',
      );
      expect(
        ChecklistRules.validateDamageCharge('-1'),
        'Enter a damage charge of 0 or more.',
      );
      expect(
        ChecklistRules.validateDamageCharge('10.555'),
        'Use at most 2 decimal places.',
      );
    });
  });

  group('damage notes', () {
    test('required once a damage charge is set', () {
      expect(
        ChecklistRules.validateDamageNotes('', damageCharge: 500),
        ChecklistRules.damageNotesRequired,
      );
      expect(
        ChecklistRules.validateDamageNotes('   ', damageCharge: 0.01),
        'Describe the damage before adding a charge.',
      );
      expect(
        ChecklistRules.validateDamageNotes('Wine stain', damageCharge: 500),
        isNull,
      );
    });

    test('optional without a damage charge', () {
      expect(ChecklistRules.validateDamageNotes('', damageCharge: 0), isNull);
      expect(ChecklistRules.validateDamageNotes(null, damageCharge: 0), isNull);
    });
  });

  group('penalty payment amount', () {
    String? check(String text, {double due = 300}) =>
        PaymentRules.validateAmount(
          text,
          kind: PaymentKind.penalty,
          total: 3500,
          paid: 3500,
          penaltyDue: due,
        );

    test('partial or full penalty is fine', () {
      expect(check('100'), isNull);
      expect(check('300'), isNull);
      expect(check('₱299.99'), isNull);
    });

    test('rejects empty, zero, too many decimals and overpayment', () {
      expect(check(''), 'Enter the amount paid.');
      expect(check('0'), 'Enter an amount greater than 0.');
      expect(check('10.555'), 'Use at most 2 decimal places.');
      expect(
        check('300.01'),
        'Amount cannot be more than the penalty due of ₱300.00.',
      );
      expect(check('100', due: 0), 'This booking has no penalty due.');
    });

    test('pre-fills the remaining penalty and shows what is left', () {
      expect(
        PaymentRules.suggestedAmount(
          PaymentKind.penalty,
          total: 3500,
          paid: 3500,
          penaltyDue: 300,
        ),
        300,
      );
      expect(PaymentRules.penaltyAfter(penaltyDue: 900, amount: 600), 300);
      expect(PaymentRules.penaltyAfter(penaltyDue: 300, amount: 500), 0);
    });

    test('the rental kinds keep their rules', () {
      // A penalty due does not loosen the balance check.
      expect(
        PaymentRules.validateAmount(
          '100',
          kind: PaymentKind.balance,
          total: 3500,
          paid: 3500,
          penaltyDue: 300,
        ),
        contains('balance'),
      );
    });
  });

  group('Booking.penaltyDue', () {
    test('total minus paid, never negative', () {
      expect(_booking(penaltyTotal: 900, penaltyPaid: 600).penaltyDue, 300);
      expect(_booking(penaltyTotal: 900, penaltyPaid: 900).penaltyDue, 0);
      expect(_booking(penaltyTotal: 900, penaltyPaid: 1000).penaltyDue, 0);
      expect(_booking().penaltyDue, 0);
      // Centavo-exact.
      expect(_booking(penaltyTotal: 900, penaltyPaid: 600.1).penaltyDue, 299.9);
    });

    test('hasPenaltyDue', () {
      expect(
        _booking(penaltyTotal: 900, penaltyPaid: 600).hasPenaltyDue,
        isTrue,
      );
      expect(
        _booking(penaltyTotal: 900, penaltyPaid: 900).hasPenaltyDue,
        isFalse,
      );
    });

    test('reads the 0019 columns; older rows default to 0', () {
      final base = {
        'id': 'b1',
        'reference_no': 'O150-TEST',
        'customer_id': 'c1',
        'status': 'returned',
        'payment_option': 'full',
        'total_amount': 3500,
        'amount_paid': 3500,
        'pickup_date': '2026-12-23',
        'event_date': '2026-12-24',
        'return_date': '2026-12-25',
      };
      final withPenalty = Booking.fromMap({
        ...base,
        'penalty_total': 900,
        'penalty_paid': 600,
      });
      expect(withPenalty.penaltyTotal, 900);
      expect(withPenalty.penaltyDue, 300);
      expect(Booking.fromMap(base).penaltyDue, 0);
    });

    test('payment kind penalty', () {
      expect(PaymentKind.fromDb('penalty'), PaymentKind.penalty);
      expect(PaymentKind.penalty.label, 'Penalty');
    });
  });

  group('who may record a penalty payment', () {
    test('returned with a penalty due only', () {
      expect(
        BookingRules.canRecordPenaltyPayment(
          _booking(penaltyTotal: 900, penaltyPaid: 600),
        ),
        isTrue,
      );
      expect(
        BookingRules.canRecordPenaltyPayment(
          _booking(penaltyTotal: 900, penaltyPaid: 900),
        ),
        isFalse,
      );
      expect(
        BookingRules.canRecordPenaltyPayment(
          _booking(status: BookingStatus.rentedOut, penaltyTotal: 900),
        ),
        isFalse,
      );
    });
  });

  group('links', () {
    test('?penalty=due round trip, and it is part of equality', () {
      final filter = ShopBookingFilter.fromQuery({'penalty': 'due'});
      expect(filter.penaltyDue, isTrue);
      expect(filter.toQuery(), {'penalty': 'due'});
      expect(filter == const ShopBookingFilter(), isFalse);
      expect(ShopBookingFilter.fromQuery({'penalty': 'x'}).penaltyDue, isFalse);
    });

    test('dashboard "Unpaid penalties" opens the Penalty due filter', () {
      final link = DashboardDates.bookingsLink(
        DashboardSection.unpaidPenalties,
        DateTime(2026, 11, 29),
      );
      expect(link, '/shop/bookings?penalty=due');
      // The link is read back as the list's filter.
      expect(
        ShopBookingFilter.fromQuery(Uri.parse(link).queryParameters).penaltyDue,
        isTrue,
      );
      expect(
        DashboardDates.detailFor(
          DashboardSection.unpaidPenalties,
          _booking(penaltyTotal: 900, penaltyPaid: 600),
          DateTime(2026, 11, 29),
        ),
        'Penalty due ₱300.00',
      );
    });
  });
}
