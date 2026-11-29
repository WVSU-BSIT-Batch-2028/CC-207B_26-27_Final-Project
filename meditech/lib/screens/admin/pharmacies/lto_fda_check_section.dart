import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../providers/admin_pharmacy_providers.dart';
import '../../../providers/official_link_providers.dart';
import '../../../services/admin_pharmacy_service.dart';
import '../../../widgets/common/app_chip.dart';
import '../../../widgets/common/app_text_field.dart';
import '../../../widgets/common/status_badge.dart';
import '../../../widgets/dialogs/success_modal.dart';
import '../../../widgets/tablet/tablet_controls.dart';
import '../../../widgets/theme/app_colors.dart';
import '../../../widgets/theme/app_spacing.dart';

// LTO / branch FDA check results (same values as medicine product checks)
const ltoFdaCheckResults = <String, (String, BadgeTone)>{
  'matched': ('Matched and valid', BadgeTone.success),
  'not_found': ('Not found', BadgeTone.danger),
  'details_mismatch': ("Details don't match", BadgeTone.danger),
  'expired': ('Expired', BadgeTone.danger),
  'unreadable': ("Couldn't check", BadgeTone.neutral),
};

/// Copy LTO, open FDA portal, record check, and show history — mirrors catalogue FDA tab.
class LtoFdaCheckSection extends ConsumerStatefulWidget {
  const LtoFdaCheckSection({
    super.key,
    required this.branchId,
    required this.ltoNumber,
    this.enableRecording = true,
  });

  final String branchId;
  final String ltoNumber;
  final bool enableRecording;

  @override
  ConsumerState<LtoFdaCheckSection> createState() => _LtoFdaCheckSectionState();
}

class _LtoFdaCheckSectionState extends ConsumerState<LtoFdaCheckSection> {
  final _notes = TextEditingController();
  String? _result;
  bool _busy = false;

  AdminPharmacyService get _service => ref.read(adminPharmacyServiceProvider);

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  void _tell(String message) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));

  void _refresh() {
    ref.invalidate(branchChecksProvider(widget.branchId));
    ref.invalidate(branchHasMatchProvider(widget.branchId));
    ref.invalidate(applicationDetailsProvider(widget.branchId));
    ref.invalidate(pharmacyListProvider);
  }

  Future<void> _copyLto() async {
    await Clipboard.setData(ClipboardData(text: widget.ltoNumber));
    _tell('LTO number copied.');
  }

  Future<void> _openPortal() async {
    final portal = await ref.read(fdaVerificationPortalProvider.future);
    if (portal == null) {
      _tell('No verification portal is configured in the database yet.');
      return;
    }
    try {
      await launchUrl(Uri.parse(portal.url), mode: LaunchMode.externalApplication);
    } catch (_) {
      _tell('Could not open ${portal.label}.');
    }
  }

  Future<void> _record() async {
    final result = _result;
    if (result == null) {
      _tell('Choose a result first.');
      return;
    }
    setState(() => _busy = true);
    try {
      await _service.recordCheck(widget.branchId, result, _notes.text);
      _refresh();
      if (mounted) {
        setState(() {
          _result = null;
          _notes.clear();
        });
        final label = ltoFdaCheckResults[result]!.$1;
        await showSuccessModal(
          context,
          title: 'FDA check saved',
          message: result == 'matched'
              ? '$label — you can approve this application when you are ready.'
              : '$label — the check is on file. Update the LTO details if needed before approving.',
        );
      }
    } catch (e) {
      _tell(AdminPharmacyService.friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final checks = ref.watch(branchChecksProvider(widget.branchId));
    final date = DateFormat('MMM d, yyyy · h:mm a');
    final portal = ref.watch(fdaVerificationPortalProvider).asData?.value;
    final siteName = portal?.label ?? 'the official verification site';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _LtoSectionHeader(Icons.fact_check_outlined, 'LTO FDA check'),
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.md),
          child: Text(
            'Look up the license number on $siteName, then record what you found.',
            style: const TextStyle(color: AppColors.textMuted, fontSize: 13),
          ),
        ),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            OutlinedButton.icon(
              onPressed: _copyLto,
              style: TabletControls.toolbarOutlined(),
              icon: const Icon(Icons.copy, size: 18),
              label: const Text('Copy number'),
            ),
            if (portal != null)
              OutlinedButton.icon(
                onPressed: _openPortal,
                style: TabletControls.toolbarOutlined(),
                icon: const Icon(Icons.open_in_new, size: 18),
                label: Text('Open ${portal.label}'),
              ),
          ],
        ),
        if (widget.enableRecording) ...[
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final entry in ltoFdaCheckResults.entries)
                AppChip(
                  label: entry.value.$1,
                  selected: _result == entry.key,
                  onSelected: _busy
                      ? null
                      : (selected) => setState(() => _result = selected ? entry.key : null),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          AppTextField(
            label: 'Notes (optional)',
            controller: _notes,
            maxLength: 500,
            maxLines: 2,
            hint: 'What you checked on the FDA portal',
          ),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _busy ? null : _record,
              style: TabletControls.actionFilled(),
              child: const Text('Save check'),
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.lg),
        const _LtoSectionHeader(Icons.history, 'Check history'),
        checks.when(
          loading: () => const LinearProgressIndicator(),
          error: (_, _) => const Text(
            'Could not load the check history.',
            style: TextStyle(color: AppColors.danger),
          ),
          data: (list) => list.isEmpty
              ? const Text(
                  'No FDA checks recorded yet.',
                  style: TextStyle(color: AppColors.textMuted),
                )
              : Column(
                  children: [
                    for (final c in list)
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            StatusBadge(
                              ltoFdaCheckResults[c.result]?.$1 ?? c.result,
                              tone: ltoFdaCheckResults[c.result]?.$2 ?? BadgeTone.neutral,
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: Text(
                                'Manually checked against FDA records on ${date.format(c.checkedAt)} '
                                '· ${c.checkedByLabel}${c.notes != null ? '\n${c.notes}' : ''}',
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _LtoSectionHeader extends StatelessWidget {
  const _LtoSectionHeader(this.icon, this.title);

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.md),
        child: Row(
          children: [
            Icon(icon, size: 20, color: AppColors.primary),
            const SizedBox(width: AppSpacing.sm),
            Text(
              title,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppColors.text,
              ),
            ),
          ],
        ),
      );
}