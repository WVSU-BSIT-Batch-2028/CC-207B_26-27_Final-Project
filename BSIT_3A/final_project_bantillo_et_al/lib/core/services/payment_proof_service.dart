// Payment screenshots (0022): the customer uploads one to the private
// payment-proofs bucket and links it to their pending booking; staff and
// the customer view it through a short-lived signed link.
//
// OWNER: Member 2 (my_bookings).

import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:orange150_rental/core/services/supabase_service.dart';
import 'package:orange150_rental/shared/models/booking.dart';

/// Uploads and shows payment screenshots.
class PaymentProofService {
  /// Private bucket created in 0022.
  static const String bucket = 'payment-proofs';

  /// Largest screenshot uploaded (bigger ones are compressed first).
  static const int maxBytes = 3 * 1024 * 1024;

  /// Shared Supabase client.
  SupabaseClient get _db => SupabaseService.client;

  /// Uploads [bytes] for [booking] and links it. Returns the updated
  /// booking. Path: `customer/booking/timestamp.ext` (the database
  /// checks the folder).
  Future<Booking> upload({
    required Booking booking,
    required Uint8List bytes,
    required String extension,
  }) async {
    final stamp = DateTime.now().toUtc().millisecondsSinceEpoch;
    final path = '${booking.customerId}/${booking.id}/$stamp.$extension';
    await _db.storage
        .from(bucket)
        .uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(
            contentType: extension == 'jpg' ? 'image/jpeg' : 'image/$extension',
          ),
        );
    final row = await _db.rpc<Map<String, dynamic>>(
      'attach_payment_proof',
      params: {'p_booking_id': booking.id, 'p_path': path},
    );
    return Booking.fromMap(row);
  }

  /// A link to view [path] for one hour.
  Future<String> viewUrl(String path) =>
      _db.storage.from(bucket).createSignedUrl(path, 3600);
}
