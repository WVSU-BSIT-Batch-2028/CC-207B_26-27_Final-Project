import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../models/medicine_request.dart';
import '../../../providers/catalogue_providers.dart';
import '../../../providers/medicine_request_providers.dart';
import '../../../widgets/common/app_chip.dart';
import '../../../widgets/common/async_view.dart';
import '../../../widgets/common/status_badge.dart';
import '../../../widgets/tablet/tablet_controls.dart';
import '../../../widgets/theme/app_colors.dart';
import '../../../widgets/theme/app_spacing.dart';
import 'medicine_request_shell_drawer.dart';

// Badge for a request's status
StatusBadge requestStatusBadge(String status) => switch (status) {
      'open' => const StatusBadge('Open', tone: BadgeTone.warning),
      'added' => const StatusBadge('Added', tone: BadgeTone.success),
      _ => const StatusBadge('Dismissed'),
    };

// Admin review of pharmacies' medicine requests (wireframe A-13)
class MedicineRequestsScreen extends ConsumerStatefulWidget {
  const MedicineRequestsScreen({super.key, this.embeddedInShell = false});

  /// When true, selection opens [MedicineRequestReviewDrawer] in [AdminShellScreen].
  final bool embeddedInShell;

  @override
  ConsumerState<MedicineRequestsScreen> createState() => _MedicineRequestsScreenState();
}

class _MedicineRequestsScreenState extends ConsumerState<MedicineRequestsScreen> {
  static const _tabs = <(String, String?)>[
    ('Open', 'open'),
    ('Added', 'added'),
    ('Dismissed', 'dismissed'),
    ('All', null),
  ];

  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<MedicineRequest> _filter(List<MedicineRequest> all) {
    final q = ref.watch(requestSearchProvider).toLowerCase();
    if (q.isEmpty) return all;
    return all.where((r) {
      return r.genericName.toLowerCase().contains(q) ||
          (r.brandName?.toLowerCase().contains(q) ?? false) ||
          r.pharmacyName.toLowerCase().contains(q) ||
          r.branchName.toLowerCase().contains(q) ||
          r.requestedBy.toLowerCase().contains(q) ||
          r.displayId.toLowerCase().contains(q);
    }).toList();
  }

  void _backToCatalogue() {
    closeMedicineRequestDrawer(ref);
    ref.read(catalogueFilterProvider.notifier).setStatus(null);
    ref.read(catalogueFilterProvider.notifier).setSearch('');
    context.go('/catalogue');
  }

  void _openReview(MedicineRequest request) {
    openMedicineRequestInCatalogueDrawer(ref, request);
    if (widget.embeddedInShell && MediaQuery.sizeOf(context).width >= 900) {
      ref.read(selectedMedicineRequestProvider.notifier).select(request);
      return;
    }
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close',
      pageBuilder: (context, _, _) => Align(
        alignment: Alignment.centerRight,
        child: SizedBox(
          width: 460,
          height: MediaQuery.sizeOf(context).height,
          child: MedicineRequestShellDrawer(
            request: request,
            onClose: () {
              closeMedicineRequestDrawer(ref);
              Navigator.pop(context);
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final status = ref.watch(requestStatusProvider);
    final rows = ref.watch(requestListProvider);
    final selectedRequest = widget.embeddedInShell ? ref.watch(selectedMedicineRequestProvider) : null;

    final content = Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (widget.embeddedInShell)
                IconButton(
                  tooltip: 'Back to catalogue',
                  onPressed: _backToCatalogue,
                  icon: const Icon(Icons.arrow_back),
                )
              else
                IconButton(
                  tooltip: 'Back',
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.arrow_back),
                ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  'Medicine requests',
                  style: TextStyle(
                    fontSize: widget.embeddedInShell ? 22 : 30,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          const Text(
            'Open a request to see what the pharmacy asked for. Use the same FDA check and '
            'approve flow as pending catalogue medicines—or dismiss with a reason.',
            style: TextStyle(color: AppColors.textMuted),
          ),
          const SizedBox(height: AppSpacing.md),

          SizedBox(
            height: TabletControls.toolbarHeight,
            child: TextField(
              controller: _search,
              onChanged: (v) {
                ref.read(requestSearchProvider.notifier).set(v);
                setState(() {});
              },
              textInputAction: TextInputAction.search,
              decoration: TabletControls.searchDecoration(
                hint: 'Search generic, brand, pharmacy, or request ID',
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear, size: 18),
                        onPressed: () {
                          _search.clear();
                          ref.read(requestSearchProvider.notifier).set('');
                          setState(() {});
                        },
                      ),
              ),
            ),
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
                  onSelected: (_) => ref.read(requestStatusProvider.notifier).set(value),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),

          Expanded(
            child: Card(
              clipBehavior: Clip.antiAlias,
              child: AsyncView<List<MedicineRequest>>(
                value: rows,
                onRetry: () => ref.invalidate(requestListProvider),
                isEmpty: (list) => _filter(list).isEmpty,
                emptyMessage: status == 'open' ? 'No open requests. All caught up!' : 'No requests here.',
                builder: (list) {
                  final filtered = _filter(list);
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.lg,
                          AppSpacing.md,
                          AppSpacing.lg,
                          AppSpacing.sm,
                        ),
                        child: Text(
                          '${filtered.length} of ${list.length} requests',
                          style: const TextStyle(color: AppColors.textMuted, fontSize: 13),
                        ),
                      ),
                      const Divider(height: 1),
                      Expanded(
                        child: ListView.separated(
                          itemCount: filtered.length,
                          separatorBuilder: (_, _) => const Divider(height: 1),
                          itemBuilder: (_, i) {
                            final r = filtered[i];
                            final selected = selectedRequest?.id == r.id;
                            return Material(
                              color: selected ? AppColors.primaryLight.withValues(alpha: 0.35) : null,
                              child: InkWell(
                                onTap: () => _openReview(r),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: AppSpacing.lg,
                                    vertical: AppSpacing.md,
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Flexible(
                                                  child: Text(
                                                    r.genericName,
                                                    style: const TextStyle(
                                                      fontWeight: FontWeight.w700,
                                                      fontSize: 15,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: AppSpacing.sm),
                                                requestStatusBadge(r.status),
                                              ],
                                            ),
                                            if (r.details.isNotEmpty)
                                              Text(
                                                r.details,
                                                style: const TextStyle(fontSize: 13),
                                              ),
                                            const SizedBox(height: 2),
                                            Text(
                                              '${r.pharmacyName} · ${r.displayId}',
                                              style: const TextStyle(
                                                color: AppColors.textMuted,
                                                fontSize: 12,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (r.status == 'open')
                                        OutlinedButton(
                                          onPressed: () => _openReview(r),
                                          style: TabletControls.toolbarOutlined(),
                                          child: const Text('Review'),
                                        )
                                      else
                                        const Icon(
                                          Icons.chevron_right,
                                          color: AppColors.textMuted,
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );

    if (widget.embeddedInShell) return content;
    return Scaffold(appBar: AppBar(title: const Text('Medicine requests')), body: content);
  }
}