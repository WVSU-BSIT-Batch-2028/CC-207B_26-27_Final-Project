
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:websupark/models/renewal_request.dart';
import 'package:websupark/repositories/renewal_repository.dart';

class FirestoreRenewalRepository implements RenewalRepository {
  FirestoreRenewalRepository({
    FirebaseFirestore? firestore,
  }) : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _requests =>
      _firestore.collection('pass_renewal_requests');

  String _requestId(String passNumber, String academicYear) {
    final safePass = passNumber.replaceAll(
      RegExp(r'[^a-zA-Z0-9_-]'),
      '_',
    );
    final safeYear = academicYear.replaceAll(
      RegExp(r'[^a-zA-Z0-9_-]'),
      '_',
    );
    return '${safePass}_$safeYear';
  }

  @override
    Future<RenewalRequest?> findPendingByPassNumber(
    String passNumber,
    ) async {
    debugPrint('========== RENEWAL LOOKUP ==========');
    debugPrint('Pass number: $passNumber');
    debugPrint('Reading renewal settings...');

    try {
        final settingsSnapshot = await _firestore
            .collection('system_settings')
            .doc('pass_renewal')
            .get();

        debugPrint(
        'Settings document exists: ${settingsSnapshot.exists}',
        );

        final settings = settingsSnapshot.data();
        debugPrint('Settings data: $settings');

        final academicYear = settings?['academicYear'] as String?;

        if (academicYear == null || academicYear.isEmpty) {
        throw StateError(
            'The current academic year is not configured.',
        );
        }

        debugPrint('Academic year: $academicYear');

        final requestId = _requestId(passNumber, academicYear);
        debugPrint('Reading renewal request: $requestId');

        final snapshot = await _requests.doc(requestId).get();

        debugPrint('Renewal request exists: ${snapshot.exists}');

        if (!snapshot.exists) {
        debugPrint('No existing renewal request.');
        return null;
        }

        final request = RenewalRequest.fromFirestore(snapshot);

        debugPrint('Request status: ${request.requestStatus}');

        return request.requestStatus == 'pending' ? request : null;
    } catch (e, stackTrace) {
        debugPrint('RENEWAL LOOKUP FAILED: $e');
        debugPrintStack(stackTrace: stackTrace);
        rethrow;
    }
    }

  @override
  Future<void> submitRenewal({
    required String driverId,
    required String vehicleId,
    required String passNumber,
    required String academicYear,
    required DateTime visitDate,
  }) async {
    final requestId = _requestId(passNumber, academicYear);
    final reference = _requests.doc(requestId);

    await _firestore.runTransaction((transaction) async {
      final existing = await transaction.get(reference);

      if (existing.exists) {
        throw StateError(
          'A renewal request already exists for this pass and school year.',
        );
      }

      transaction.set(reference, {
        'driverId': driverId,
        'vehicleId': vehicleId,
        'passNumber': passNumber,
        'academicYear': academicYear,
        'visitDate': Timestamp.fromDate(visitDate),
        'paymentMethod': 'Admin Cashier',
        'paymentStatus': 'pending',
        'requestStatus': 'pending',
        'submittedAt': FieldValue.serverTimestamp(),
      });
    });

    debugPrint('Renewal request submitted: $requestId');
  }
}
