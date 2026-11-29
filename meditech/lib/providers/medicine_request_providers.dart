import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/medicine_request.dart';
import '../services/medicine_request_service.dart';

// Gives screens the medicine request service
final medicineRequestServiceProvider = Provider<MedicineRequestService>(
  (ref) => MedicineRequestService(Supabase.instance.client),
);

// The chosen status tab (null means All); starts on Open
class RequestStatusController extends Notifier<String?> {
  @override
  String? build() => 'open';

  void set(String? status) => state = status;
}

final requestStatusProvider =
    NotifierProvider<RequestStatusController, String?>(RequestStatusController.new);

// Filter chip + search on the admin requests screen (client-side on loaded rows)
class RequestSearchController extends Notifier<String> {
  @override
  String build() => '';

  void set(String query) => state = query.trim();
}

final requestSearchProvider =
    NotifierProvider<RequestSearchController, String>(RequestSearchController.new);

// The admin's request list; reloads when the tab changes
final requestListProvider = FutureProvider.autoDispose<List<MedicineRequest>>((ref) {
  final status = ref.watch(requestStatusProvider);
  return ref.read(medicineRequestServiceProvider).list(status: status);
});

/// Fields copied into the catalogue drawer when an admin opens “Add in catalogue”.
class MedicineRequestCataloguePrefill {
  const MedicineRequestCataloguePrefill({
    required this.requestId,
    required this.genericName,
    this.brandName,
    this.strength,
    this.dosageForm,
    this.registrationNumber,
    this.notes,
  });

  final String requestId;
  final String genericName;
  final String? brandName;
  final String? strength;
  final String? dosageForm;
  final String? registrationNumber;
  final String? notes;

  factory MedicineRequestCataloguePrefill.fromRequest(MedicineRequest r) =>
      MedicineRequestCataloguePrefill(
        requestId: r.id,
        genericName: r.genericName,
        brandName: r.brandName,
        strength: r.strength,
        dosageForm: r.dosageForm,
        registrationNumber: r.registrationNumber,
        notes: r.notes,
      );
}

class MedicineRequestCataloguePrefillController extends Notifier<MedicineRequestCataloguePrefill?> {
  @override
  MedicineRequestCataloguePrefill? build() => null;

  void setFrom(MedicineRequest request) => state = MedicineRequestCataloguePrefill.fromRequest(request);

  void clear() => state = null;
}

final medicineRequestCataloguePrefillProvider =
    NotifierProvider<MedicineRequestCataloguePrefillController, MedicineRequestCataloguePrefill?>(
  MedicineRequestCataloguePrefillController.new,
);

/// After saving a new catalogue entry, optionally link it back to this request.
class PendingRequestLinkController extends Notifier<String?> {
  @override
  String? build() => null;

  void set(String requestId) => state = requestId;

  void clear() => state = null;
}

final pendingRequestLinkProvider =
    NotifierProvider<PendingRequestLinkController, String?>(PendingRequestLinkController.new);