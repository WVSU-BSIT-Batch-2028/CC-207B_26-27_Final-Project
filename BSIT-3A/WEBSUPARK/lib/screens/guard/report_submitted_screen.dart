import 'package:flutter/material.dart';
import 'package:websupark/repositories/guard_incident_repository.dart';
import 'package:websupark/routes/app_routes.dart';
import 'package:websupark/screens/guard/guard_vehicle.dart';
import 'package:websupark/screens/guard/incident_details_screen.dart';
import 'package:websupark/screens/guard/models/guard_case.dart';
import 'package:websupark/screens/guard/utils/time_format.dart';
import 'package:websupark/screens/guard/widgets/guard_colors.dart';
import 'package:websupark/screens/guard/widgets/guard_widgets.dart';
import 'package:websupark/services/app_services.dart';
import 'package:websupark/theme/app_colors.dart';
import 'package:websupark/widgets/phone_frame.dart';

class ReportSubmittedScreen extends StatefulWidget {
  final GuardCase guardCase;

  const ReportSubmittedScreen({super.key, required this.guardCase});

  @override
  State<ReportSubmittedScreen> createState() => _ReportSubmittedScreenState();
}

class _ReportSubmittedScreenState extends State<ReportSubmittedScreen> {
  late final Stream<IncidentRecord?> _incident = AppServices.incidents
      .watchIncident(widget.guardCase.incidentRef ?? '-');

  late bool _evidenceSaved = widget.guardCase.evidenceSaved;
  bool _retrying = false;

  GuardCase get guardCase => widget.guardCase;
  GuardVehicle get record => guardCase.record;
  String get incidentRef => guardCase.incidentRef ?? '-';

  // Goes back to the Patrol Console (S1) and clears the report flow.
  void _returnToPatrol() => Navigator.of(context).popUntil(
    (route) => route.settings.name == AppRoutes.guardConsole || route.isFirst,
  );

  Future<void> _retryEvidence() async {
    final guard = AppServices.auth.currentUser;
    if (guard == null || _retrying) return;
    setState(() => _retrying = true);

    try {
      await AppServices.incidents.saveEvidence(
        incidentRef,
        guardCase.photos,
        guardUid: guard.id,
      );
      if (mounted) setState(() => _evidenceSaved = true);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Evidence could not be saved yet: $error')),
      );
    } finally {
      if (mounted) setState(() => _retrying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: GuardAppBar(
        title: 'Report Submitted',
        subtitle: 'INCIDENT LOGGED',
        showBack: false,
        actions: [SquareIconButton(icon: Icons.close, onTap: _returnToPatrol)],
      ),
      body: SafeArea(
        child: StreamBuilder<IncidentRecord?>(
          stream: _incident,
          builder: (context, snapshot) {
            final incident = snapshot.data;
            // The server time of the saved incident = the sync time.
            final syncedAt = incident?.reportedAt == null
                ? (guardCase.syncedAt ?? '-')
                : formatHm(incident!.reportedAt!);
            final status = incident?.status ?? 'pending';
            final photos = guardCase.photos.length;

            final (followTitle, followText, followDone) = switch (status) {
              'resolved' => (
                'Follow-up complete',
                'Head Security marked this incident as resolved',
                true,
              ),
              'inReview' => (
                'Under review',
                'Head Security is reviewing this incident',
                false,
              ),
              _ => (
                'Follow-up pending',
                'Awaiting Head Security review · continue patrol',
                false,
              ),
            };

            return ScreenBody(
              bottom: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ElevatedButton.icon(
                    onPressed: _returnToPatrol,
                    icon: const Icon(Icons.shield_outlined, size: 20),
                    label: const Text(
                      'Return to Patrol',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size.fromHeight(56),
                    ),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => PhoneFrame(
                          child: IncidentDetailsScreen(
                            incidentRef: incidentRef,
                            guardCase: guardCase,
                          ),
                        ),
                      ),
                    ),
                    icon: const Icon(Icons.description_outlined, size: 20),
                    label: const Text(
                      'View Incident Details',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: AppColors.surface,
                      foregroundColor: AppColors.textPrimary,
                      side: const BorderSide(color: AppColors.border),
                      minimumSize: const Size.fromHeight(52),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ],
              ),
              children: [
                Center(
                  child: Container(
                    width: 96,
                    height: 96,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.success.withValues(alpha: 0.2),
                    ),
                    child: Container(
                      width: 72,
                      height: 72,
                      decoration: const BoxDecoration(
                        color: GuardColors.successDark,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.check,
                        color: Colors.white,
                        size: 36,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.successSoft,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Text(
                      '● SUCCESSFULLY SUBMITTED',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.4,
                        color: AppColors.success,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Violation recorded',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${guardCase.violationType?.label ?? 'Parking'} violation for vehicle ${record.plate} '
                  'has been added to the active incident queue.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13.5,
                    height: 1.4,
                    color: AppColors.textMuted,
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  decoration: BoxDecoration(
                    color: AppColors.navy,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    children: [
                      const Text(
                        'INCIDENT REFERENCE',
                        style: TextStyle(
                          fontSize: 10.5,
                          letterSpacing: 0.6,
                          color: Colors.white60,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        incidentRef,
                        style: monoStyle.copyWith(
                          fontSize: 22,
                          fontWeight: FontWeight.w500,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.cloud_done_outlined,
                            size: 14,
                            color: Color(0xFF7FD8A8),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            incident == null
                                ? 'Syncing to Command Center...'
                                : 'Synced to Command Center · $syncedAt',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: Color(0xFF7FD8A8),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                SectionCard(
                  title: 'WHAT HAPPENS NEXT',
                  child: Column(
                    children: [
                      _NextStepRow(
                        icon: Icons.task_outlined,
                        title: 'Incident saved',
                        subtitle: incident == null
                            ? 'Saving the incident...'
                            : 'Vehicle record and incident details saved',
                        done: incident != null,
                      ),
                      const SizedBox(height: 12),
                      _NextStepRow(
                        icon: Icons.photo_library_outlined,
                        title: _evidenceSaved
                            ? 'Evidence saved'
                            : 'Evidence not saved yet',
                        subtitle: _evidenceSaved
                            ? '$photos photo${photos == 1 ? '' : 's'} attached to the incident'
                            : 'The incident is saved, but the photos did not upload',
                        done: _evidenceSaved,
                        warning: !_evidenceSaved,
                        action: _evidenceSaved
                            ? null
                            : TextButton(
                                onPressed: _retrying ? null : _retryEvidence,
                                child: Text(_retrying ? 'Saving...' : 'Retry'),
                              ),
                      ),
                      const SizedBox(height: 12),
                      _NextStepRow(
                        icon: Icons.sensors,
                        title: 'Dispatch notified',
                        subtitle: incident == null
                            ? 'Sending the alert...'
                            : 'Head Security was alerted at $syncedAt',
                        done: incident != null,
                      ),
                      const SizedBox(height: 12),
                      _NextStepRow(
                        icon: Icons.schedule,
                        title: followTitle,
                        subtitle: followText,
                        done: followDone,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.action.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.alt_route, color: AppColors.action, size: 22),
                      SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'NEXT ACTION',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.5,
                                color: AppColors.primary,
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              'Resume patrol of the main campus.',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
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
          },
        ),
      ),
    );
  }
}

class _NextStepRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool done;
  final bool warning;
  final Widget? action;

  const _NextStepRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.done,
    this.warning = false,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    final color = warning
        ? GuardColors.warningText
        : done
        ? AppColors.success
        : AppColors.textMuted;

    return Row(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: warning
                ? AppColors.warningSoft
                : done
                ? AppColors.successSoft
                : AppColors.background,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 20, color: color),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
        ),
        if (action != null)
          action!
        else if (done)
          const Icon(Icons.check, size: 20, color: AppColors.success),
      ],
    );
  }
}
