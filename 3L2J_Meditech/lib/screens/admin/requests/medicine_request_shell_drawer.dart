import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/medicine_request.dart';
import '../../../providers/admin_overview_providers.dart';
import '../../../providers/medicine_request_providers.dart';
import '../../../services/medicine_request_service.dart';
import '../../../widgets/common/status_badge.dart';
import '../../../widgets/dialogs/confirm_dialog.dart';
import '../../../widgets/dialogs/reason_dialog.dart';
import '../../../widgets/dialogs/success_modal.dart';
import '../../../widgets/tablet/tablet_controls.dart';
import '../../../widgets/theme/app_colors.dart';
import '../../../widgets/theme/app_spacing.dart';
import '../catalogue/catalogue_medicine_shell_drawer.dart';

StatusBadge _requestStatusBadge(String status) => switch (status) {
      'open' => const StatusBadge('Open', tone: BadgeTone.warning),
      'added' => const StatusBadge('Added', tone: BadgeTone.success),
      _ => const StatusBadge('Dismissed'),
    };

/// Request context banner + the same [MedicineDrawer] flow as pending catalogue review.
class MedicineRequestShellDrawer extends ConsumerStatefulWidget {
  const MedicineRequestShellDrawer({super.key, required this.request, required this.onClose});

  final MedicineRequest request;
  final VoidCallback onClose;

  @override
  ConsumerState<MedicineRequestShellDrawer> createState() => _MedicineRequestShellDrawerState();
}

class _MedicineRequestShellDrawerState extends ConsumerState<MedicineRequestShellDrawer> {
  bool _busy = false;

  MedicineRequest get r => widget.request;

  void _tell(String message) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));

  Future<void> _reloadList() async {
    refreshMedicineRequestCounts(ref);
    await ref.read(requestListProvider.future);
  }

  Future<void> _dismiss() async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Dismiss this request?',
      subject: '${r.genericName} · ${r.displayId}',
      message: '${r.pharmacyName} will see your reason.',
      actionLabel: 'Continue',
      destructive: true,
    );
    if (!confirmed || !mounted) return;

    final reason = await showReasonDialog(
      context,
      title: 'Dismiss ${r.displayId}?',
      description: '${r.pharmacyName} sees this reason.',
      actionLabel: 'Dismiss request',
      hint: 'e.g. Already listed under the brand Keflex.',
    );
    if (reason == null) return;

    setState(() => _busy = true);
    try {
      await ref.read(medicineRequestServiceProvider).dismiss(r.id, reason);
      closeMedicineRequestDrawer(ref);
      await _reloadList();
      if (!mounted) return;
      widget.onClose();
      await showSuccessModal(
        context,
        title: 'Request dismissed',
        message: '${r.pharmacyName} was notified with your reason.',
      );
    } catch (e) {
      _tell(MedicineRequestService.friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final selection = ref.watch(requestCatalogueSelectionProvider);
    final open = r.status == 'open';

    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: const Border(left: BorderSide(color: AppColors.border)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 16,
            offset: const Offset(-4, 0),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.md,
              AppSpacing.sm,
              AppSpacing.sm,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Pharmacy request · ${r.displayId}',
                        style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        r.genericName,
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                      ),
                      if (r.details.isNotEmpty)
                        Text(r.details, style: const TextStyle(fontSize: 13)),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        '${r.pharmacyName} · ${r.branchName}',
                        style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      _requestStatusBadge(r.status),
                    ],
                  ),
                ),
                if (open)
                  TextButton(
                    onPressed: _busy ? null : _dismiss,
                    style: TabletControls.dangerOutlined(),
                    child: const Text('Dismiss request'),
                  ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: widget.onClose,
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: CatalogueMedicineShellDrawer(
              selection: selection,
              onClose: widget.onClose,
            ),
          ),
        ],
      ),
    );
  }
}