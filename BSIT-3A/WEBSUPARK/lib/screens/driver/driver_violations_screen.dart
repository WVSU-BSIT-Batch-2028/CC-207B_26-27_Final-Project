
import 'package:flutter/material.dart';
import 'package:websupark/screens/driver/driver_common.dart';
import 'package:websupark/theme/app_colors.dart';
import 'package:websupark/widgets/status_chip.dart';

// ---------------------------------------------------------------------------
// SAMPLE DATA
// TODO: Replace with repository data.
// ---------------------------------------------------------------------------

const String _schoolYear = '2026-2027';

class _Violation {
  const _Violation({
    required this.date,
    required this.title,
    required this.description,
    required this.location,
    required this.reference,
    required this.isResolved,
  });

  final String date;
  final String title;
  final String description;
  final String location;
  final String reference;
  final bool isResolved;
}

// Illustrative records only. These are not actual violation reports.
const List<_Violation> _violations = [
  _Violation(
    date: 'Sept. 28, 2026',
    title: 'Wrong Parking Area',
    description:
        'Vehicle was reported parked outside its assigned parking area.',
    location: 'P-2',
    reference: 'PV-0928-14',
    isResolved: false,
  ),
  _Violation(
    date: 'Sept. 10, 2026',
    title: 'Wrong Parking Area',
    description:
        'Vehicle was previously reported in an unauthorized parking area.',
    location: 'P-3',
    reference: 'PV-0910-07',
    isResolved: true,
  ),
];

// ---------------------------------------------------------------------------
// DRIVER VIOLATIONS SCREEN
// ---------------------------------------------------------------------------

class DriverViolationsScreen extends StatelessWidget {
  const DriverViolationsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DriverPage(
      maxWidth: 850,
      children: [
        const DriverHeader(
          title: 'My Violations',
          subtitle: 'Review your parking violation records and their status',
          icon: Icons.warning_amber_outlined,
        ),
        const SizedBox(height: 22),

        const _SummaryCard(),

        const SizedBox(height: 24),

        DriverSectionHeader(
          title: 'Violation History',
          action: 'SY $_schoolYear',
        ),

        const SizedBox(height: 12),

        if (_violations.isEmpty)
          const _EmptyViolations()
        else
          for (final violation in _violations)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _ViolationCard(violation: violation),
            ),

        const SizedBox(height: 10),

        const _ClarifyNote(),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// VIOLATION SUMMARY
// ---------------------------------------------------------------------------

class _SummaryCard extends StatelessWidget {
  const _SummaryCard();

  @override
  Widget build(BuildContext context) {
    final total = _violations.length;
    final resolved = _violations.where((v) => v.isResolved).length;
    final pending = total - resolved;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.navy,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.analytics_outlined,
                color: Colors.white,
                size: 21,
              ),
              SizedBox(width: 9),
              Text(
                'Violation Overview',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: _SummaryStat(
                  value: '$total',
                  label: 'TOTAL RECORDS',
                  valueColor: Colors.white,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _SummaryStat(
                  value: '$pending',
                  label: 'PENDING',
                  valueColor: AppColors.warningSoft,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _SummaryStat(
                  value: '$resolved',
                  label: 'RESOLVED',
                  valueColor: AppColors.successSoft,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SummaryStat extends StatelessWidget {
  const _SummaryStat({
    required this.value,
    required this.label,
    required this.valueColor,
  });

  final String value;
  final String label;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 6,
        vertical: 13,
      ),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              color: valueColor,
              fontSize: 25,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 9,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.5,
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// VIOLATION RECORD CARD
// ---------------------------------------------------------------------------

class _ViolationCard extends StatelessWidget {
  const _ViolationCard({required this.violation});

  final _Violation violation;

  @override
  Widget build(BuildContext context) {
    final resolved = violation.isResolved;

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Container(
        decoration: BoxDecoration(
          border: Border(
            left: BorderSide(
              color: resolved ? AppColors.success : AppColors.warning,
              width: 4,
            ),
          ),
        ),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DriverIconBox(
                  icon: Icons.warning_amber_rounded,
                  iconColor:
                      resolved ? AppColors.success : AppColors.warning,
                  backgroundColor:
                      resolved ? AppColors.successSoft : AppColors.warningSoft,
                  size: 44,
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        violation.date,
                        style: const TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 11,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        violation.title,
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                StatusChip(
                  label: resolved ? 'RESOLVED' : 'PENDING',
                  kind: resolved ? StatusKind.success : StatusKind.warning,
                ),
              ],
            ),

            const SizedBox(height: 14),

            Text(
              violation.description,
              style: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 12,
                height: 1.5,
              ),
            ),

            const SizedBox(height: 15),

            const Divider(
              color: AppColors.border,
              height: 1,
            ),

            const SizedBox(height: 14),

            Row(
              children: [
                Expanded(
                  child: _Detail(
                    icon: Icons.location_on_outlined,
                    label: 'Reported Location',
                    value: violation.location,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _Detail(
                    icon: Icons.confirmation_number_outlined,
                    label: 'Reference Number',
                    value: violation.reference,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Detail extends StatelessWidget {
  const _Detail({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              icon,
              size: 13,
              color: AppColors.textMuted,
            ),
            const SizedBox(width: 5),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 10,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        Text(
          value,
          style: const TextStyle(
            color: AppColors.textPrimary,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// EMPTY STATE
// ---------------------------------------------------------------------------

class _EmptyViolations extends StatelessWidget {
  const _EmptyViolations();

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: 20,
          vertical: 38,
        ),
        child: Center(
          child: Column(
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: AppColors.successSoft,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Icon(
                  Icons.verified_outlined,
                  color: AppColors.success,
                  size: 30,
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'No Violation Records',
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 5),
              const Text(
                'You currently have no recorded parking violations.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// CLARIFICATION INFORMATION
// ---------------------------------------------------------------------------

class _ClarifyNote extends StatelessWidget {
  const _ClarifyNote();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: AppColors.primary.withValues(alpha: 0.12),
        ),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.info_outline,
            color: AppColors.primary,
            size: 21,
          ),
          SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Need to clarify a record?',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                SizedBox(height: 5),
                Text(
                  'Visit the Parking Services Office within 5 working days and bring your vehicle pass.',
                  style: TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 12,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
