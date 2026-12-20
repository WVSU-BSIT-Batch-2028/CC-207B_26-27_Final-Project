import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/catalogue_medicine.dart';
import '../models/medicine_request.dart';
import '../services/medicine_request_service.dart';
import 'admin_overview_providers.dart';
import 'catalogue_providers.dart';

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

// The admin's request list; reloads when the tab changes (not autoDispose — keeps list visible while refreshing).
final requestListProvider = FutureProvider<List<MedicineRequest>>((ref) {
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

/// Open request in the admin shell right panel (full row so the drawer stays stable while the list reloads).
class SelectedMedicineRequestController extends Notifier<MedicineRequest?> {
  @override
  MedicineRequest? build() => null;

  void select(MedicineRequest? request) => state = request;
}

final selectedMedicineRequestProvider =
    NotifierProvider<SelectedMedicineRequestController, MedicineRequest?>(SelectedMedicineRequestController.new);

/// Catalogue row id or `'new'` for the request review drawer (same as pending medicine flow).
class RequestCatalogueSelectionController extends Notifier<String> {
  @override
  String build() => 'new';

  void set(String selection) => state = selection;

  void reset() => state = 'new';
}

final requestCatalogueSelectionProvider =
    NotifierProvider<RequestCatalogueSelectionController, String>(RequestCatalogueSelectionController.new);

String catalogueSelectionForRequest(MedicineRequest r, List<CatalogueMedicine>? rows) {
  if (rows == null || rows.isEmpty) return 'new';

  CatalogueMedicine? match;
  final reg = r.registrationNumber?.trim();
  if (reg != null && reg.isNotEmpty) {
    match = rows.where((m) => m.registrationNumber == reg).firstOrNull;
  }
  match ??= rows.where((m) {
    if (m.genericName.toLowerCase() != r.genericName.toLowerCase()) return false;
    final brand = r.brandName?.trim();
    if (brand != null && brand.isNotEmpty) {
      return m.brandName.toLowerCase() == brand.toLowerCase();
    }
    return true;
  }).firstOrNull;

  if (match != null) return match.id;
  return 'new';
}

void openMedicineRequestInCatalogueDrawer(WidgetRef ref, MedicineRequest r) {
  ref.read(medicineRequestCataloguePrefillProvider.notifier).setFrom(r);
  if (r.status == 'open') {
    ref.read(pendingRequestLinkProvider.notifier).set(r.id);
  } else {
    ref.read(pendingRequestLinkProvider.notifier).clear();
  }
  final rows = ref.read(catalogueListProvider).value;
  ref.read(requestCatalogueSelectionProvider.notifier).set(catalogueSelectionForRequest(r, rows));
}

void closeMedicineRequestDrawer(WidgetRef ref) {
  ref.read(selectedMedicineRequestProvider.notifier).select(null);
  ref.read(medicineRequestCataloguePrefillProvider.notifier).clear();
  ref.read(pendingRequestLinkProvider.notifier).clear();
  ref.read(requestCatalogueSelectionProvider.notifier).reset();
}

void refreshMedicineRequestCounts(WidgetRef ref) {
  ref.invalidate(adminOverviewProvider);
  ref.invalidate(requestListProvider);
}

// Pharmacy: status tab on "My medicine requests" (null = All)
class PharmacyRequestStatusController extends Notifier<String?> {
  @override
  String? build() => null;

  void set(String? status) => state = status;
}

final pharmacyRequestStatusProvider =
    NotifierProvider<PharmacyRequestStatusController, String?>(PharmacyRequestStatusController.new);

final pharmacyMyMedicineRequestsProvider = FutureProvider<List<MedicineRequest>>((ref) {
  final status = ref.watch(pharmacyRequestStatusProvider);
  return ref.read(medicineRequestServiceProvider).listMine(status: status);
});

final pharmacyOpenMedicineRequestsCountProvider = FutureProvider<int>((ref) {
  ref.watch(pharmacyMyMedicineRequestsProvider);
  return ref
      .read(medicineRequestServiceProvider)
      .listMine(status: 'open')
      .then((rows) => rows.length);
});