
import 'package:flutter/material.dart';
import 'package:websupark/screens/guard/incident_details_screen.dart';
import 'package:websupark/screens/guard/models/vehicle_check.dart';
import 'package:websupark/screens/guard/utils/time_format.dart';
import 'package:websupark/screens/guard/widgets/guard_colors.dart';
import 'package:websupark/screens/guard/widgets/guard_widgets.dart';
import 'package:websupark/theme/app_colors.dart';
import 'package:websupark/widgets/phone_frame.dart';
import 'package:websupark/widgets/status_chip.dart';

/// Opens a recent check. Reported checks with an incident reference
/// open the corresponding Firestore incident details.
void openCheckDetails(BuildContext context, VehicleCheck check) {
  final Widget page =
      check.status == CheckStatus.reported && check.incidentRef != null
          ? PhoneFrame(
              child: IncidentDetailsScreen(
                incidentRef: check.incidentRef!,
              ),
            )
          : CheckDetailsScreen(check: check);

  Navigator.push(
    context,
    MaterialPageRoute<void>(builder: (_) => page),
  );
}

/// Opens one record of "Recent checks": vehicle, location and verification.
class CheckDetailsScreen extends StatelessWidget {
  const CheckDetailsScreen({super.key, required this.check});

  final VehicleCheck check;

  @override
  Widget build(BuildContext context) {
    final (label, kind, message, color) = switch (check.status) {
      CheckStatus.cleared => (
          'CLEARED',
          StatusKind.success,
          'The vehicle was parked in its assigned area.',
          AppColors.success,
        ),
      CheckStatus.mismatch => (
          'MISMATCH',
          StatusKind.warning,
          'The vehicle was parked in a different area than assigned.',
          GuardColors.warningText,
        ),
      CheckStatus.reported => (
          'REPORTED',
          StatusKind.danger,
          'A parking violation was reported for this check.',
          AppColors.danger,
        ),
      CheckStatus.noEntry => (
          'NO ENTRY',
          StatusKind.neutral,
          'The vehicle had no recorded open entry when it was checked.',
          AppColors.primary,
        ),
    };

    final created = check.createdAt;

    return Scaffold(
      appBar: GuardAppBar(title: 'Check Details', subtitle: check.plate),
      body: SafeArea(
        child: ScreenBody(
          bottom: check.incidentRef == null
              ? null
              : ElevatedButton.icon(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => PhoneFrame(
                        child: IncidentDetailsScreen(
                          incidentRef: check.incidentRef!,
                        ),
                      ),
                    ),
                  ),
                  icon: const Icon(Icons.description_outlined, size: 20),
                  label: const Text('View Incident Details'),
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size.fromHeight(56),
                  ),
                ),
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: color.withValues(alpha: 0.35)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          check.plate,
                          style: monoStyle.copyWith(fontSize: 24),
                        ),
                      ),
                      StatusChip(label: label, kind: kind),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    message,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.35,
                      color: color,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            SectionCard(
              title: 'VERIFICATION',
              child: Column(
                children: [
                  DetailRow('Result', label),
                  DetailRow(
                    'Date',
                    created == null ? 'Today' : formatDate(created),
                  ),
                  DetailRow('Time', check.time),
                  DetailRow('Checked by', check.guardName ?? '-'),
                  if (check.incidentRef != null)
                    DetailRow(
                      'Incident',
                      check.incidentRef!,
                      valueStyle: monoStyle.copyWith(
                        fontSize: 13,
                        color: AppColors.danger,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            SectionCard(
              title: 'LOCATION',
              child: Column(
                children: [
                  DetailRow(
                    'Found in',
                    check.location,
                    valueStyle: monoStyle.copyWith(fontSize: 13),
                  ),
                  DetailRow(
                    'Assigned area',
                    check.assignedAreaLabel ?? '-',
                    valueStyle: monoStyle.copyWith(fontSize: 13),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            SectionCard(
              title: 'VEHICLE',
              child: Column(
                children: [
                  DetailRow('Driver', check.driverName ?? '-'),
                  DetailRow('Pass type', check.passTypeLabel ?? '-'),
                  DetailRow(
                    'Pass number',
                    check.passNumber ?? '-',
                    valueStyle: monoStyle.copyWith(fontSize: 14),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
