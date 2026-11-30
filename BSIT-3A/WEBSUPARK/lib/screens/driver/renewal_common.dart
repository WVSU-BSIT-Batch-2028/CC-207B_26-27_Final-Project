
import 'package:flutter/material.dart';
import 'package:websupark/screens/driver/driver_common.dart';
import 'package:websupark/theme/app_colors.dart';

// ---------------------------------------------------------------------------
// SHARED RENEWAL DATA
// TODO: Replace these values with repository data.
// ---------------------------------------------------------------------------

const String renewalFee = '₱500.00';
const String renewalVehicle = 'White Toyota Vios';
const String renewalPlate = 'ABC-1234';
const String renewalPass = 'S123';
const String renewalPassType = 'Blue Pass';
const String renewalValidUntil = 'March 31, 2027';

/// Page frame for the remaining renewal screens.
class RenewalScaffold extends StatelessWidget {
  const RenewalScaffold({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.children,
    this.step,
    this.contentMaxWidth,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final List<Widget> children;
  final int? step;
  final double? contentMaxWidth;

  @override
  Widget build(BuildContext context) {
    final pageColor = Theme.of(context).scaffoldBackgroundColor;

    return DriverTextScale(
      child: Scaffold(
        body: SafeArea(
          child: ColoredBox(
            color: AppColors.border,
            child: LayoutBuilder(
              builder: (context, outer) {
                final wide = outer.maxWidth >= driverWideBreakpoint;

                return Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: wide ? 760 : 560,
                    ),
                    child: ColoredBox(
                      color: pageColor,
                      child: Column(
                        children: [
                          Container(
                            color: AppColors.surface,
                            padding: const EdgeInsets.fromLTRB(4, 8, 16, 8),
                            child: Row(
                              children: [
                                IconButton(
                                  icon: const Icon(Icons.arrow_back, size: 20),
                                  color: AppColors.textPrimary,
                                  onPressed: () => Navigator.maybePop(context),
                                ),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        title,
                                        style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.textPrimary,
                                        ),
                                      ),
                                      Text(
                                        subtitle,
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: AppColors.textMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                DriverIconBox(icon: icon, size: 36),
                              ],
                            ),
                          ),
                          Expanded(
                            child: LayoutBuilder(
                              builder: (context, constraints) {
                                final width = constraints.maxWidth;
                                final side = width < 360
                                    ? 12.0
                                    : (width >= 640 ? 24.0 : 16.0);

                                final content = Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (step != null) ...[
                                      _StepProgress(step: step!),
                                      const SizedBox(height: 22),
                                    ],
                                    ...children,
                                  ],
                                );

                                return SingleChildScrollView(
                                  padding: EdgeInsets.fromLTRB(
                                    side,
                                    12,
                                    side,
                                    24,
                                  ),
                                  child: contentMaxWidth == null
                                      ? content
                                      : Center(
                                          child: ConstrainedBox(
                                            constraints: BoxConstraints(
                                              maxWidth: contentMaxWidth!,
                                            ),
                                            child: SizedBox(
                                              width: double.infinity,
                                              child: content,
                                            ),
                                          ),
                                        ),
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _StepProgress extends StatelessWidget {
  const _StepProgress({required this.step});

  final int step;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 1; i <= 3; i++)
          Expanded(
            child: Container(
              height: 3,
              margin: EdgeInsets.only(right: i < 3 ? 6 : 0),
              decoration: BoxDecoration(
                color: i <= step
                    ? AppColors.primary
                    : AppColors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
      ],
    );
  }
}

class RenewalHeading extends StatelessWidget {
  const RenewalHeading({
    super.key,
    required this.title,
    required this.subtitle,
  });

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          style: const TextStyle(
            fontSize: 12,
            color: AppColors.textMuted,
          ),
        ),
      ],
    );
  }
}

class RenewalRow {
  const RenewalRow(
    this.label,
    this.value, {
    this.trailing,
  });

  final String label;
  final String value;
  final Widget? trailing;
}

class RenewalRowsCard extends StatelessWidget {
  const RenewalRowsCard({
    super.key,
    required this.rows,
  });

  final List<RenewalRow> rows;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 4,
        ),
        child: Column(
          children: [
            for (var i = 0; i < rows.length; i++) ...[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: DriverInfoRow(
                  label: rows[i].label,
                  value: rows[i].value,
                  trailing: rows[i].trailing,
                ),
              ),
              if (i != rows.length - 1)
                const Divider(
                  height: 1,
                  color: AppColors.border,
                ),
            ],
          ],
        ),
      ),
    );
  }
}
