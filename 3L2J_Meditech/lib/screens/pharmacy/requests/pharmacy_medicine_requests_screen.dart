import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../models/medicine_request.dart';
import '../../../providers/medicine_request_providers.dart';
import '../../../widgets/common/app_chip.dart';
import '../../../widgets/common/async_view.dart';
import '../../../widgets/common/status_badge.dart';
import '../../../widgets/tablet/tablet_controls.dart';
import '../../../widgets/theme/app_colors.dart';
import '../../../widgets/theme/app_spacing.dart';
import 'medicine_request_dialog.dart';

StatusBadge _statusBadge(String status) => switch (status) {
      'open' => const StatusBadge('Open', tone: BadgeTone.warning),
      'added' => const StatusBadge('Added', tone: BadgeTone.success),
      _ => const StatusBadge('Dismissed'),
    };

/// This branch's catalogue medicine requests and their status.
class PharmacyMedicineRequestsScreen extends ConsumerWidget {
  const PharmacyMedicineRequestsScreen({super.key});

  static const _tabs = <(String, String?)>[
    ('All', null),
    ('Open', 'open'),
    ('Added', 'added'),
    ('Dismissed', 'dismissed'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(pharmacyRequestStatusProvider);
    final requests = ref.watch(pharmacyMyMedicineRequestsProvider);
    final date = DateFormat('MMM d, yyyy');

    return Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'Back to inventory',
                onPressed: () => context.go('/inventory'),
                icon: const Icon(Icons.arrow_back),
              ),
              const SizedBox(width: AppSpacing.xs),
              const Expanded(
                child: Text(
                  'My medicine requests',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
                ),
              ),
              FilledButton.icon(
                onPressed: () async {
                  await openMedicineRequestFlow(context);
                  ref.invalidate(pharmacyMyMedicineRequestsProvider);
                },
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Request medicine'),
                style: TabletControls.actionFilled(),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          const Text(
            'Medicines you asked MediTech to add to the catalogue. Open means the administrator is still reviewing.',
            style: TextStyle(color: AppColors.textMuted, fontSize: 13),
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final (label, value) in _tabs)
                AppChip(
                  label: label,
                  selected: status == value,
                  onSelected: (_) => ref.read(pharmacyRequestStatusProvider.notifier).set(value),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Expanded(
            child: Card(
              clipBehavior: Clip.antiAlias,
              margin: EdgeInsets.zero,
              child: AsyncView<List<MedicineRequest>>(
                value: requests,
                onRetry: () => ref.invalidate(pharmacyMyMedicineRequestsProvider),
                isEmpty: (list) => list.isEmpty,
                emptyMessage: status == 'open'
                    ? 'No open requests. Use Request medicine when something is missing from the catalogue.'
                    : 'No requests in this tab.',
                builder: (list) => ListView.separated(
                  itemCount: list.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final r = list[i];
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg,
                        vertical: AppSpacing.sm,
                      ),
                      title: Row(
                        children: [
                          Expanded(
                            child: Text(
                              r.genericName,
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                          _statusBadge(r.status),
                        ],
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (r.details.isNotEmpty) Text(r.details),
                          Text(
                            '${r.displayId} · ${r.requestedBy} · ${date.format(r.createdAt)}',
                            style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                          ),
                          if (r.status == 'dismissed' && r.dismissReason != null) ...[
                            const SizedBox(height: 4),
                            Text(
                              'Reason: ${r.dismissReason}',
                              style: const TextStyle(fontSize: 12, color: AppColors.danger),
                            ),
                          ],
                          if (r.status == 'added') ...[
                            const SizedBox(height: 4),
                            const Text(
                              'In the catalogue — add it from Inventory when it is active.',
                              style: TextStyle(fontSize: 12, color: AppColors.primary),
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}