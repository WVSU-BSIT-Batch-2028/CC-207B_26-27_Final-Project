// Help Desk text, from the Figma frame "help & support content". Shop
// name, address and numbers come from ShopContact so they stay in one place.
//
// OWNER: Member 2.

/// One question and its answer.
typedef Faq = ({String question, String answer});

/// The Help & Support page content.
abstract final class HelpContent {
  /// Opening paragraph.
  static const String intro =
      'Need assistance with a booking, fitting, payment, or return? We’re '
      'here to help make your rental process smooth from reservation to '
      'drop-off.';

  /// "How a Rental Works" steps: (title, details).
  static const List<(String, String)> steps = [
    (
      'Submit Your Booking Details',
      'Enter your full name, contact number, item selection, measurements '
          '(such as waist and shoulder), fitting preference, and target dates '
          '(pick-up, event, and return).',
    ),
    (
      'Pay the 50% Reservation Fee',
      'Send the 50% down payment to our GCash number before the payment '
          'deadline so your request doesn’t expire.',
    ),
    (
      'Include Your Reference Number',
      'Put your booking reference number in the GCash message field and '
          'send your payment screenshot to the shop.',
    ),
    (
      'Pick Up & Inspect',
      'On Day 1 (Pick-up), inspect everything included with your gown or '
          'suit before taking it to avoid any disputes or charges later.',
    ),
    (
      'Attend Your Event & Return',
      'Enjoy your event on Day 2, and return the complete, undamaged item on '
          'Day 3 (Return)—either in person or via your own rider.',
    ),
  ];

  /// FAQ groups: (heading, questions).
  static const List<(String, List<Faq>)> faqs = [
    (
      'Reservations & Payments',
      [
        (
          question: 'Do I need to pay a down payment to reserve an item?',
          answer:
              'Yes. Reservations follow a strict "no down payment, no '
              'reservation" policy. A 50% reservation fee is required to lock '
              'in your booking, and unpaid requests expire once the payment '
              'deadline passes.',
        ),
        (
          question: 'Is the 50% reservation fee refundable?',
          answer:
              'No. The 50% reservation fee is non-refundable, and '
              'cancellations are strictly not allowed once the reservation fee '
              'has been paid.',
        ),
        (
          question: 'How do I pay my reservation fee through the app/system?',
          answer:
              'Send the required amount to our GCash number (09157352844), '
              'include your reference number in the GCash message, and send a '
              'screenshot of the transaction to the shop.',
        ),
        (
          question: 'How is my remaining balance calculated?',
          answer:
              'Once you pay the 50% reservation fee, the remaining 50% stays '
              'as your balance (for example, on a ₱3,000.00 rental, a '
              '₱1,500.00 down payment leaves a ₱1,500.00 balance).',
        ),
      ],
    ),
    (
      'Rental Period, Fittings & Extra Dates',
      [
        (
          question: 'How long is the standard rental period?',
          answer:
              'Each rental covers 3 days total: Day 1: Pick-up, Day 2: Event, '
              'Day 3: Return.',
        ),
        (
          question: 'How can I schedule a fitting?',
          answer:
              'Fittings can be arranged directly with the shop—check your '
              'booking summary or reach out to our contact numbers to '
              'coordinate a time.',
        ),
        (
          question: 'What if I need to use a gown on another date?',
          answer:
              'Using a gown on an additional date is charged per date at a '
              'discounted price. Contact the shop to confirm availability and '
              'pricing before your booking.',
        ),
      ],
    ),
    (
      'Returns, Care & Damages',
      [
        (
          question: 'What happens if I return the item late?',
          answer:
              'Late returns are charged ₱200 per extra day. Please message the '
              'shop right away if you run into delays.',
        ),
        (
          question: 'Can I return the gown or suit using a courier or rider?',
          answer:
              'Yes. Returns through your own rider are allowed, provided '
              'everything included with the rental is complete and undamaged.',
        ),
        (
          question: 'Why should I check the item before leaving with it?',
          answer:
              'Checking everything included with your gown or suit upon '
              'pick-up helps ensure nothing is missing from the start and '
              'protects you from avoidable charges.',
        ),
        (
          question: 'What counts as damage during my rental?',
          answer:
              'Any physical damage, missing inclusions, or discoloration counts '
              'as damage. Do not spray or apply perfume, cologne, or strong '
              'liquids directly onto gowns and suits.',
        ),
      ],
    ),
  ];
}
