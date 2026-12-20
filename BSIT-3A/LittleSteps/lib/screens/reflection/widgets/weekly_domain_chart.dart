import 'package:flutter/material.dart';

import '../../../theme/app_tokens.dart';
import '../../../utils/domain_labels.dart';

/// Visual bar breakdown of completed activities across developmental domains.
class WeeklyDomainChart extends StatelessWidget {
  /// Creates a [WeeklyDomainChart].
  const WeeklyDomainChart({
    super.key,
    required this.distribution,
    required this.completedCount,
    required this.totalPlannedCount,
  });

  /// Map of canonical domain keys (`cognitive`, `motor`, `language`, `socioEmotional`) to counts.
  final Map<String, int> distribution;

  /// Number of activities completed in the selected week.
  final int completedCount;

  /// Number of active planned activities in the selected week.
  final int totalPlannedCount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final maxCount = developmentalDomains.fold<int>(
      1,
      (max, domain) => (distribution[domain.$1] ?? 0) > max
          ? (distribution[domain.$1] ?? 0)
          : max,
    );
    final completionRatio = totalPlannedCount > 0
        ? (completedCount / totalPlannedCount).clamp(0.0, 1.0)
        : 0.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (totalPlannedCount > 0) ...[
          Semantics(
            label:
                '$completedCount of $totalPlannedCount planned activities completed this week',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'Weekly rhythm',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '$completedCount of $totalPlannedCount planned',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.space8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.chip),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween<double>(begin: 0, end: completionRatio),
                    duration: const Duration(milliseconds: 320),
                    curve: Curves.easeOutCubic,
                    builder: (context, value, _) => LinearProgressIndicator(
                      value: value,
                      minHeight: 10,
                      backgroundColor: AppColors.surfaceCanvas,
                      valueColor: const AlwaysStoppedAnimation<Color>(
                        AppColors.forest,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.space16),
        ],
        ...developmentalDomains.map((domain) {
          final count = distribution[domain.$1] ?? 0;
          final fraction = count == 0
              ? 0.0
              : (count / maxCount).clamp(0.0, 1.0);
          final countText = count == 0
              ? 'None this week'
              : count == 1
              ? '1 activity'
              : '$count activities';
          final barColor = _colorForDomain(domain.$1);

          return Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.space12),
            child: Semantics(
              label: '${domain.$2}: $countText',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        domain.$2,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        countText,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: count == 0
                              ? AppColors.textTertiary
                              : AppColors.textPrimary,
                          fontWeight: count == 0
                              ? FontWeight.normal
                              : FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.space4),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.badge),
                    child: Container(
                      height: 8,
                      width: double.infinity,
                      color: AppColors.surfaceCanvas,
                      alignment: Alignment.centerLeft,
                      child: TweenAnimationBuilder<double>(
                        tween: Tween<double>(begin: 0, end: fraction),
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeOutCubic,
                        builder: (context, value, _) => FractionallySizedBox(
                          widthFactor: value,
                          child: Container(color: barColor),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }

  Color _colorForDomain(String domain) {
    return switch (domain) {
      'cognitive' => AppColors.forest,
      'motor' => AppColors.artworkForest,
      'language' => AppColors.infoIcon,
      'socioEmotional' => AppColors.orange,
      _ => AppColors.forest,
    };
  }
}
