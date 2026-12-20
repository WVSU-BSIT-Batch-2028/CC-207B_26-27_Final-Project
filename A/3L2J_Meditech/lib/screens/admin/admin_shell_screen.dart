import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../providers/admin_overview_providers.dart';
import '../../providers/admin_pharmacy_providers.dart';
import '../../providers/notification_providers.dart';
import '../../providers/session_providers.dart';
import '../../widgets/tablet/admin_frame.dart';
import '../../providers/audit_providers.dart';
import 'audit/audit_drawer.dart';
import 'audit/audit_list_screen.dart';
import '../../providers/catalogue_providers.dart';
import '../../providers/medicine_request_providers.dart';
import 'catalogue/catalogue_medicine_shell_drawer.dart';
import 'catalogue/catalogue_screen.dart';
import 'overview/admin_overview_screen.dart';
import 'pharmacies/application_drawer.dart';
import 'pharmacies/pharmacies_screen.dart';
import 'requests/medicine_request_shell_drawer.dart';
import 'requests/medicine_requests_screen.dart';

// Approved admins land in the tablet shell instead of the sign-in page
class AdminShellScreen extends ConsumerWidget {
  const AdminShellScreen({super.key, required this.section});

  final String section;

  void _clearDrawerSelections(WidgetRef ref, String leaving) {
    switch (leaving) {
      case 'catalogue':
        ref.read(selectedMedicineProvider.notifier).select(null);
      case 'pharmacies':
        ref.read(selectedPharmacyProvider.notifier).select(null);
      case 'audit':
        ref.read(selectedAuditProvider.notifier).select(null);
      case 'requests':
        ref.read(selectedMedicineRequestProvider.notifier).select(null);
      default:
        break;
    }
  }

  void _openFromOverview(BuildContext context, WidgetRef ref, String kind, [String? id]) {
    switch (kind) {
      case 'application' || 'active_pharmacies' || 'lto_expiring' || 'lto_renewal' || 'prc_renewal':
        final chip = switch (kind) {
          'application' => 'pending_approval',
          'active_pharmacies' || 'prc_renewal' => 'active',
          'lto_renewal' => 'inactive',
          _ => 'lto_expiring',
        };
        ref.read(pharmacyListFilterProvider.notifier).set(chip);
        ref.read(selectedPharmacyProvider.notifier).select(id);
        context.go('/pharmacies');
      case 'medicine':
        ref.read(catalogueFilterProvider.notifier).showOnly('draft');
        ref.read(selectedMedicineProvider.notifier).select(id);
        context.go('/catalogue');
      case 'request':
        ref.read(requestStatusProvider.notifier).set('open');
        ref.read(selectedPharmacyProvider.notifier).select(null);
        ref.read(selectedMedicineProvider.notifier).select(null);
        ref.read(selectedMedicineRequestProvider.notifier).select(null);
        context.go('/requests');
        if (id != null) {
          ref.read(requestListProvider.future).then((rows) {
            final match = rows.where((r) => r.id == id).firstOrNull;
            if (match != null) openMedicineRequestInCatalogueDrawer(ref, match);
            ref.read(selectedMedicineRequestProvider.notifier).select(match);
          });
        }
      default:
        break;
    }
  }

  void _go(BuildContext context, WidgetRef ref, String id) {
    final target = switch (id) {
      'overview' => 'overview',
      'pharmacies' => 'pharmacies',
      'listings' => 'pharmacies',
      'catalogue' => 'catalogue',
      'requests' => 'requests',
      'audit' => 'audit',
      _ => 'overview',
    };

    if (section != target) {
      _clearDrawerSelections(ref, section);
    }

    switch (id) {
      case 'overview':
        context.go('/overview');
      case 'pharmacies':
        context.go('/pharmacies');
      case 'listings':
        context.go('/listings');
      case 'catalogue':
        context.go('/catalogue');
      case 'audit':
        context.go('/audit');
      default:
        context.go('/overview');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(unreadNotificationCountProvider);
    final overview = ref.watch(adminOverviewProvider).value;
    final selected = switch (section) {
      'overview' ||
      'pharmacies' ||
      'catalogue' ||
      'requests' ||
      'audit' => section,
      // /listings now lives inside /pharmacies — redirect selection there
      'listings' => 'pharmacies',
      _ => 'overview',
    };

    final wide = MediaQuery.sizeOf(context).width >= 900;
    final selectedPharmacy =
        (selected == 'pharmacies') && wide
            ? ref.watch(selectedPharmacyProvider)
            : null;
    final selectedAudit = selected == 'audit' && wide ? ref.watch(selectedAuditProvider) : null;
    final selectedMedicine =
        selected == 'catalogue' && wide ? ref.watch(selectedMedicineProvider) : null;
    final selectedRequest =
        selected == 'requests' && wide ? ref.watch(selectedMedicineRequestProvider) : null;

    final body = switch (selected) {
      'pharmacies' => const PharmaciesScreen(drawerInShell: true),
      'catalogue' => const CatalogueScreen(drawerInShell: true),
      'requests' => const MedicineRequestsScreen(embeddedInShell: true),
      'audit' => const AuditListScreen(drawerInShell: true),
      _ => AdminOverviewScreen(
          showHeader: false,
          onOpen: (kind, [id]) => _openFromOverview(context, ref, kind, id),
        ),
    };

    return AdminFrame(
      adminName: 'Administrator',
      unreadNotifications: unread,
      pendingPharmaciesCount: overview?.pendingApplications ?? 0,
      medicineRequestsCount: overview?.openRequests ?? 0,
      selectedNavigationId: switch (selected) {
        'requests' => 'catalogue',
        _ => selected,
      },
      onNavigationSelected: (id) => _go(context, ref, id),
      onNotificationsTap: () {
        _clearDrawerSelections(ref, section);
        context.push('/notifications');
      },
      onLogoutTap: () async {
        await ref.read(sessionProvider.notifier).signOut();
        if (context.mounted) context.go('/');
      },
      body: body,
      rightDrawer: selectedPharmacy != null
          ? SizedBox(
              width: 420,
              child: ApplicationDrawer(
                branchId: selectedPharmacy,
                onClose: () => ref.read(selectedPharmacyProvider.notifier).select(null),
              ),
            )
          : selectedMedicine != null
              ? SizedBox(
                  width: 460,
                  child: CatalogueMedicineShellDrawer(
                    selection: selectedMedicine,
                    onClose: () => ref.read(selectedMedicineProvider.notifier).select(null),
                  ),
                )
              : selectedRequest != null
                  ? SizedBox(
                      width: 460,
                      child: MedicineRequestShellDrawer(
                        request: selectedRequest,
                        onClose: () => closeMedicineRequestDrawer(ref),
                      ),
                    )
                  : selectedAudit != null
                      ? SizedBox(
                          width: 420,
                          child: AuditDrawer(
                            recordId: selectedAudit,
                            onClose: () => ref.read(selectedAuditProvider.notifier).select(null),
                          ),
                        )
                      : null,
    );
  }
}
