// A booking as the staff screens need it: the shared Booking row plus the
// customer's name and phone, the booked items and the payment history.
// Built from one Supabase query with embedded tables (see
// ShopBookingsService).
//
// The shared Booking model has no customer or item fields, so this
// feature-private model wraps it instead of changing lib/shared/.
//
// Customer redesign 2: [checklistDates] (when the release / return
// checklist was saved) for the status timeline on the details screen.
//
// Return penalties (0019): [returnCharges], the return checklist's late
// fee, damage charge and damage notes, for the "Penalty" card.
//
// OWNER: Member 3.

import 'package:orange150_rental/shared/models/booking.dart';
import 'package:orange150_rental/shared/models/item.dart';
import 'package:orange150_rental/shared/models/payment.dart';

/// One item line of a booking (booking_items joined with items).
class ShopBookingItem {
  /// Creates an item line.
  const ShopBookingItem({
    required this.itemId,
    required this.name,
    required this.type,
    required this.size,
    required this.price,
    this.inclusions = const [],
    this.photoUrl,
  });

  /// Builds a line from `booking_items(price, item:items(...))`.
  factory ShopBookingItem.fromMap(Map<String, dynamic> map) {
    final item = map['item'] as Map<String, dynamic>? ?? const {};
    return ShopBookingItem(
      itemId: item['id'] as String? ?? '',
      name: item['name'] as String? ?? 'Unknown item',
      type: ItemType.fromDb(item['type'] as String? ?? 'gown'),
      size: item['size'] as String? ?? '',
      price: (map['price'] as num? ?? 0).toDouble(),
      inclusions: List<String>.from(item['inclusions'] as List? ?? const []),
      photoUrl: switch (item['photo_urls']) {
        final List<dynamic> urls when urls.isNotEmpty => urls.first as String,
        _ => null,
      },
    );
  }

  /// items.id
  final String itemId;

  /// items.name
  final String name;

  /// Gown or suit.
  final ItemType type;

  /// Size label.
  final String size;

  /// Price charged for this item in this booking (booking_items.price).
  final double price;

  /// What comes with the item (veil, gloves, ...).
  final List<String> inclusions;

  /// The item's first photo (shop-side redesign: booking cards), or null.
  final String? photoUrl;
}

/// Return penalties (0019): what the return checklist charged.
class ReturnCharges {
  /// Creates the breakdown.
  const ReturnCharges({
    this.lateFee = 0,
    this.damageCharge = 0,
    this.damageNotes,
  });

  /// Builds it from a `checklists(kind, late_fee, damage_charge,
  /// damage_notes)` row of kind 'return'.
  factory ReturnCharges.fromMap(Map<String, dynamic> map) => ReturnCharges(
    lateFee: (map['late_fee'] as num? ?? 0).toDouble(),
    damageCharge: (map['damage_charge'] as num? ?? 0).toDouble(),
    damageNotes: (map['damage_notes'] as String?)?.trim(),
  );

  /// checklists.late_fee
  final double lateFee;

  /// checklists.damage_charge
  final double damageCharge;

  /// checklists.damage_notes (null or empty when none).
  final String? damageNotes;
}

/// A booking with its customer, items and payments.
class ShopBooking {
  /// Creates a staff booking.
  const ShopBooking({
    required this.booking,
    required this.customerName,
    this.customerPhone,
    this.items = const [],
    this.payments = const [],
    this.checklistDates = const {},
    this.returnCharges,
  });

  /// Builds it from a `bookings` row with embedded `customer`,
  /// `booking_items` and (on the details query) `payments` and
  /// `checklists`.
  factory ShopBooking.fromMap(Map<String, dynamic> map) {
    final customer = map['customer'] as Map<String, dynamic>?;
    final itemRows = map['booking_items'] as List? ?? const [];
    final paymentRows = map['payments'] as List? ?? const [];
    final checklistRows = map['checklists'] as List? ?? const [];

    final name = (customer?['full_name'] as String? ?? '').trim();
    return ShopBooking(
      booking: Booking.fromMap(map),
      customerName: name.isEmpty ? 'Unnamed customer' : name,
      customerPhone: customer?['phone'] as String?,
      items: [
        for (final row in itemRows)
          ShopBookingItem.fromMap(row as Map<String, dynamic>),
      ],
      payments: [
        for (final row in paymentRows)
          Payment.fromMap(row as Map<String, dynamic>),
      ],
      checklistDates: {
        for (final row in checklistRows.cast<Map<String, dynamic>>())
          if (row['created_at'] != null)
            row['kind'] as String: DateTime.parse(row['created_at'] as String),
      },
      // 0019: the return checklist's charges (details query only).
      returnCharges: [
        for (final row in checklistRows.cast<Map<String, dynamic>>())
          if (row['kind'] == 'return') ReturnCharges.fromMap(row),
      ].firstOrNull,
    );
  }

  /// The return checklist's late fee / damage charge / notes, or null
  /// (no return checklist yet, or the list query).
  final ReturnCharges? returnCharges;

  /// The bookings row.
  final Booking booking;

  /// profiles.full_name of the customer.
  final String customerName;

  /// profiles.phone of the customer.
  final String? customerPhone;

  /// Booked items.
  final List<ShopBookingItem> items;

  /// Payments, oldest first. Empty on the list query.
  final List<Payment> payments;

  /// 'release' / 'return' -> when that checklist was saved. Empty on the
  /// list query.
  final Map<String, DateTime> checklistDates;

  /// Requested, Reserved (first payment), Picked up and Returned, with
  /// the date each was reached (null = not yet), for the status card.
  List<({String label, DateTime? date})> get timeline => [
    (label: 'Requested', date: booking.createdAt),
    (
      label: 'Reserved',
      date: payments.isEmpty ? null : payments.first.createdAt,
    ),
    (label: 'Picked up', date: checklistDates['release']),
    (label: 'Returned', date: checklistDates['return']),
  ];

  /// Item names joined, e.g. "Ivory Ball Gown, Classic Black Tuxedo".
  String get itemNames => items.map((i) => i.name).join(', ');
}
