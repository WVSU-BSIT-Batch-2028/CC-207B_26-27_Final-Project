import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../models/catalogue_medicine.dart';
import '../../../models/medicine_request.dart';
import '../../../providers/catalogue_providers.dart';
import '../../../providers/medicine_request_providers.dart';
import '../../../services/medicine_request_service.dart';
import '../../../widgets/common/app_chip.dart';
import '../../../widgets/common/async_view.dart';
import '../../../widgets/common/status_badge.dart';
import '../../../widgets/dialogs/confirm_dialog.dart';
import '../../../widgets/dialogs/reason_dialog.dart';
import '../../../widgets/dialogs/success_modal.dart';
import '../../../widgets/tablet/tablet_controls.dart';
import '../../../widgets/theme/app_colors.dart';
import '../../../widgets/theme/app_spacing.dart';

// Badge for a request's status
StatusBadge requestStatusBadge(String status) => switch (status) {
      'open' => const StatusBadge('Open', tone: BadgeTone.warning),
      'added' => const StatusBadge('Added', tone: BadgeTone.success),
      _ => const StatusBadge('Dismissed'),
    };

// Admin review of pharmacies' medicine requests (wireframe A-13)
class MedicineRequestsScreen extends ConsumerStatefulWidget {
  const MedicineRequestsScreen({super.key, this.embeddedInShell = false});

  /// When true, no nested [Scaffold]/[AppBar] — used inside [AdminShellScreen].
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

  @override
  Widget build(BuildContext context) {
    final status = ref.watch(requestStatusProvider);
    final rows = ref.watch(requestListProvider);

    final content = Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!widget.embeddedInShell) ...[
            const Text(
              'Medicine requests',
              style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: AppSpacing.xs),
          ],
          const Text(
            'Medicines pharmacies asked for that aren\'t in the catalogue yet. '
            'Add the medicine in the catalogue first, then mark the request as added.',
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
                          itemBuilder: (_, i) => _RequestRow(request: filtered[i]),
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

// One request with its actions
class _RequestRow extends ConsumerStatefulWidget {
  const _RequestRow({required this.request});

  final MedicineRequest request;

  @override
  ConsumerState<_RequestRow> createState() => _RequestRowState();
}

class _RequestRowState extends ConsumerState<_RequestRow> {
  bool _busy = false;

  MedicineRequest get r => widget.request;

  void _tell(String message) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));

  void _addInCatalogue() {
    ref.read(medicineRequestCataloguePrefillProvider.notifier).setFrom(r);
    ref.read(pendingRequestLinkProvider.notifier).set(r.id);
    ref.read(catalogueFilterProvider.notifier).setStatus(null);
    ref
        .read(catalogueFilterProvider.notifier)
        .setSearch((r.brandName ?? r.genericName).trim());
    ref.read(selectedMedicineProvider.notifier).select('new');
    context.go('/catalogue');
  }

  Future<void> _markAdded() async {
    final medicine = await showDialog<CatalogueMedicine>(
      context: context,
      builder: (_) => _PickMedicineDialog(
        search: r.brandName ?? r.genericName,
        onAddInCatalogue: _addInCatalogue,
      ),
    );
    if (medicine == null || !mounted) return;

    final confirmed = await showConfirmDialog(
      context,
      title: 'Mark request as added?',
      subject: '${r.genericName} → ${medicine.brandName}',
      whatWillHappen: const [
        'The request is closed and linked to this catalogue medicine.',
        'The pharmacy that asked is notified.',
        'They can add the medicine to inventory once it is active.',
      ],
      actionLabel: 'Mark as added',
    );
    if (!confirmed || !mounted) return;

    setState(() => _busy = true);
    try {
      await ref.read(medicineRequestServiceProvider).markAdded(r.id, medicine.id);
      ref.invalidate(requestListProvider);
      if (!mounted) return;
      await showSuccessModal(
        context,
        title: 'Request marked as added',
        message: '${r.pharmacyName} was notified that ${medicine.brandName} '
            '(${medicine.displayId}) is linked to their request.',
      );
    } catch (e) {
      _tell(MedicineRequestService.friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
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
      ref.invalidate(requestListProvider);
      if (!mounted) return;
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
    final date = DateFormat('MMM d, yyyy · h:mm a');

    return Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Text(r.genericName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
              const SizedBox(width: AppSpacing.sm),
              requestStatusBadge(r.status),
            ]),
            if (r.details.isNotEmpty) Text(r.details),
            if (r.registrationNumber != null)
              Text('Registration: ${r.registrationNumber}',
                  style: const TextStyle(color: AppColors.textMuted, fontSize: 13)),
            const SizedBox(height: AppSpacing.xs),
            Text('${r.pharmacyName} · ${r.branchName} · ${r.requestedBy}',
                style: const TextStyle(color: AppColors.textMuted, fontSize: 13)),
            Text('${r.displayId} · ${date.format(r.createdAt)}',
                style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
            if (r.notes != null) ...[
              const SizedBox(height: AppSpacing.xs),
              Text('"${r.notes}"', style: const TextStyle(fontStyle: FontStyle.italic)),
            ],
            if (r.dismissReason != null)
              Text('Dismissed: ${r.dismissReason}', style: const TextStyle(color: AppColors.danger)),
          ]),
        ),
        if (r.status == 'open')
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            OutlinedButton(
              onPressed: _busy ? null : _addInCatalogue,
              style: TabletControls.actionOutlined(),
              child: const Text('Add in catalogue'),
            ),
            const SizedBox(height: AppSpacing.sm),
            FilledButton(
              onPressed: _busy ? null : _markAdded,
              style: TabletControls.actionFilled(),
              child: const Text('Mark as added'),
            ),
            const SizedBox(height: AppSpacing.sm),
            OutlinedButton(
              onPressed: _busy ? null : _dismiss,
              style: TabletControls.dangerOutlined(),
              child: const Text('Dismiss'),
            ),
          ]),
      ]),
    );
  }
}

// Search the catalogue and pick the medicine this request became
class _PickMedicineDialog extends ConsumerStatefulWidget {
  const _PickMedicineDialog({required this.search, required this.onAddInCatalogue});

  final String search;
  final VoidCallback onAddInCatalogue;

  @override
  ConsumerState<_PickMedicineDialog> createState() => _PickMedicineDialogState();
}

class _PickMedicineDialogState extends ConsumerState<_PickMedicineDialog> {
  late final _search = TextEditingController(text: widget.search);
  late Future<List<CatalogueMedicine>> _results = _find();

  Future<List<CatalogueMedicine>> _find() =>
      ref.read(catalogueServiceProvider).list(search: _search.text.trim());

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 560),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Which catalogue medicine is it?',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: AppSpacing.sm),
            SizedBox(
              height: TabletControls.toolbarHeight,
              child: TextField(
                controller: _search,
                textInputAction: TextInputAction.search,
                onChanged: (_) => setState(() => _results = _find()),
                onSubmitted: (_) => setState(() => _results = _find()),
                decoration: TabletControls.searchDecoration(
                  hint: 'Search the catalogue',
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.search, size: 18),
                    onPressed: () => setState(() => _results = _find()),
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Expanded(
              child: FutureBuilder<List<CatalogueMedicine>>(
                future: _results,
                builder: (context, snap) {
                  if (snap.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final list = snap.data ?? const [];
                  if (list.isEmpty) {
                    return Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const StateMessage(
                          icon: Icons.search_off,
                          message:
                              'Not in the catalogue yet. Add it first, then mark this request as added.',
                        ),
                        const SizedBox(height: AppSpacing.md),
                        FilledButton(
                          onPressed: () {
                            Navigator.pop(context);
                            widget.onAddInCatalogue();
                          },
                          style: TabletControls.actionFilled(),
                          child: const Text('Add in catalogue'),
                        ),
                      ],
                    );
                  }
                  return ListView(children: [
                    for (final m in list)
                      ListTile(
                        title: Text('${m.brandName} · ${m.strength}'),
                        subtitle: Text('${m.genericName} · ${m.dosageForm} · ${m.displayId}'),
                        trailing: StatusBadge(
                          m.status == 'active' ? 'Active' : m.status == 'draft' ? 'Pending review' : 'Inactive',
                          tone: m.status == 'active' ? BadgeTone.success : BadgeTone.neutral,
                        ),
                        onTap: () => Navigator.pop(context, m),
                      ),
                  ]);
                },
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton(
                onPressed: () => Navigator.pop(context),
                style: TabletControls.toolbarOutlined(),
                child: const Text('Cancel'),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}