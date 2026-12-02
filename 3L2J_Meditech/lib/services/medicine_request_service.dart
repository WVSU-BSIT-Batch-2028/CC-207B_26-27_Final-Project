import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/medicine_request.dart';

// Sending and reviewing medicine requests
class MedicineRequestService {
  MedicineRequestService(this._client);

  final SupabaseClient _client;

  // A pharmacy sends a request; returns its number, like REQ-000001
  Future<String> submit(Map<String, dynamic> details) async {
    return await _client.rpc('submit_medicine_request', params: {'p': details}) as String;
  }

  // Admin list, optionally only one status
  Future<List<MedicineRequest>> list({String? status}) async {
    final rows = await _client.rpc('admin_list_medicine_requests', params: {'p_status': status}) as List;
    return rows.map((r) => MedicineRequest.fromJson(r as Map<String, dynamic>)).toList();
  }

  /// This branch's requests (RLS limits rows to [my_branch_id]).
  Future<List<MedicineRequest>> listMine({String? status}) async {
    var query = _client.from('medicine_requests').select(
      'id, display_id, generic_name, brand_name, strength, dosage_form, '
      'registration_number, notes, status, dismiss_reason, requested_by_label, created_at, '
      'branches!inner(pharmacy_name, branch_name)',
    );
    if (status != null) {
      query = query.eq('status', status);
    }
    final rows = await query.order('created_at', ascending: false);
    return [
      for (final row in rows) _fromBranchJson(Map<String, dynamic>.from(row as Map)),
    ];
  }

  static MedicineRequest _fromBranchJson(Map<String, dynamic> json) {
    final branch = json['branches'] as Map<String, dynamic>?;
    return MedicineRequest.fromJson({
      ...json,
      'pharmacy_name': branch?['pharmacy_name'] ?? '',
      'branch_name': branch?['branch_name'] ?? '',
    });
  }

  // Link the request to the medicine that was added to the catalogue
  Future<void> markAdded(String requestId, String medicineId) async {
    await _client.rpc('mark_request_added', params: {
      'p_request_id': requestId,
      'p_medicine_id': medicineId,
    });
  }

  // Dismiss with a reason the pharmacy will see
  Future<void> dismiss(String requestId, String reason) async {
    await _client.rpc('dismiss_medicine_request', params: {
      'p_request_id': requestId,
      'p_reason': reason,
    });
  }

  // Turn server errors into friendly messages
  static String friendlyError(Object error) {
    final text = error is PostgrestException ? error.message : error.toString();
    if (text.contains('DUPLICATE_REQUEST')) {
      return 'You already have an open request for this medicine.';
    }
    if (text.contains('NOT_ALLOWED')) return 'Only approved pharmacies can request medicines.';
    if (text.contains('NOT_OPEN')) return 'This request was already handled.';
    if (text.contains('REASON_LENGTH')) return 'The reason must be 5 to 200 characters.';
    if (text.contains('generic_name')) return 'Enter the generic name (2 to 100 characters).';
    return 'Something went wrong. Please try again.';
  }
}