import 'package:flutter/material.dart';

import '../../../models/age_band.dart';
import '../../../models/weather.dart';
import '../../../theme/app_tokens.dart';
import '../../../utils/domain_labels.dart';
import '../../../widgets/weather_hint_banner.dart';

/// Play setting choices accepted by the Idea Helper request.
enum PlaySettingOption {
  /// Either indoor or outdoor play.
  either(PlaySetting.either, 'Indoor or outdoor'),

  /// Indoor play only.
  indoor(PlaySetting.indoor, 'Indoor'),

  /// Outdoor play only.
  outdoor(PlaySetting.outdoor, 'Outdoor');

  const PlaySettingOption(this.code, this.label);

  /// API wire value sent to the recommendation endpoint.
  final String code;

  /// Caregiver-facing chip label.
  final String label;
}

/// Supported caregiver languages for Idea Helper recommendations.
enum PlayLanguageOption {
  /// English language responses.
  english(AppLanguages.english, 'English'),

  /// Filipino language responses.
  filipino(AppLanguages.filipino, 'Filipino'),

  /// Hiligaynon language responses.
  hiligaynon(AppLanguages.hiligaynon, 'Hiligaynon');

  const PlayLanguageOption(this.code, this.label);

  /// ISO-639 language code sent to the recommendation endpoint.
  final String code;

  /// Caregiver-facing chip label.
  final String label;
}

/// Form card collecting time, setting, domain, age band, language, and materials.
class AiIdeaFormCard extends StatelessWidget {
  /// Creates an [AiIdeaFormCard].
  const AiIdeaFormCard({
    super.key,
    required this.timeOptions,
    required this.selectedTimeMinutes,
    required this.selectedSetting,
    required this.selectedAgeBand,
    required this.selectedLanguage,
    required this.materialsController,
    required this.onTimeChanged,
    required this.onSettingChanged,
    required this.onAgeBandChanged,
    required this.onLanguageChanged,
    required this.onSubmit,
    this.selectedDomain,
    this.onDomainChanged,
    this.weatherHint,
    this.weatherCityLabel,
  });

  /// Preset play duration choices in minutes.
  final List<int> timeOptions;

  /// Currently selected play duration in minutes.
  final int selectedTimeMinutes;

  /// Currently selected play setting code (`either`, `indoor`, or `outdoor`).
  final String selectedSetting;

  /// Currently selected child age band wire code (for example, `12-23m`).
  final String selectedAgeBand;

  /// Currently selected language code (`en`, `fil`, or `hil`).
  final String selectedLanguage;

  /// Controller for comma-separated household materials input.
  final TextEditingController materialsController;

  /// Callback invoked when the caregiver selects a duration chip.
  final ValueChanged<int> onTimeChanged;

  /// Callback invoked when the caregiver selects a play setting chip.
  final ValueChanged<String> onSettingChanged;

  /// Callback invoked when the caregiver selects a child age band.
  final ValueChanged<String> onAgeBandChanged;

  /// Callback invoked when the caregiver selects a language chip.
  final ValueChanged<String> onLanguageChanged;

  /// Callback invoked when the caregiver submits the form.
  final VoidCallback onSubmit;

  /// Optional developmental domain filter (`null` for all domains).
  final String? selectedDomain;

  /// Callback invoked when the caregiver selects a play domain chip.
  final ValueChanged<String?>? onDomainChanged;

  /// Optional weather guidance banner shown above the form inputs.
  final WeatherHint? weatherHint;

  /// Optional city label paired with [weatherHint] attribution.
  final String? weatherCityLabel;

  Widget? _buildSettingWeatherNote(BuildContext context, WeatherHint? hint) {
    if (hint == null || hint.isUnavailable) return null;
    final theme = Theme.of(context);
    final locationLabel =
        (weatherCityLabel != null && weatherCityLabel!.isNotEmpty)
        ? ' in $weatherCityLabel'
        : '';

    // Indoor suggested, but caregiver chose outdoor or mixed play.
    if (hint.isIndoorSuggested && selectedSetting != PlaySetting.indoor) {
      final isSevere = hint.isSevereWeather;
      final isHeat = hint.advisoryReason == WeatherHint.reasonHeat;
      final isThunderstorm =
          hint.advisoryReason == WeatherHint.reasonThunderstorm;

      final message = isSevere
          ? (isHeat
                ? 'Extreme heat is forecast$locationLabel. Consider staying indoors; we will ask you to confirm before showing outdoor ideas.'
                : 'Stormy weather is forecast$locationLabel. Indoor play is safer right now; we will ask you to confirm before showing outdoor ideas.')
          : (isHeat
                ? 'High heat is expected$locationLabel. Prefer shade, frequent water breaks, or indoor play${selectedAgeBand == '0-5m' ? ' (keep infants out of direct sun)' : ''}.'
                : (isThunderstorm
                      ? 'Storms are expected$locationLabel. Consider a covered area or indoor play.'
                      : 'Rain is expected$locationLabel. Consider a covered outdoor space or indoor play.'));

      return Padding(
        padding: const EdgeInsets.only(top: AppSpacing.space12),
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.space12),
          decoration: BoxDecoration(
            color: isSevere
                ? AppColors.surfaceError
                : AppColors.surfaceAdvisory,
            borderRadius: BorderRadius.circular(AppRadius.chip),
            border: Border.all(
              color: isSevere
                  ? AppColors.borderError
                  : AppColors.borderAdvisory,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                isSevere
                    ? Icons.warning_amber_rounded
                    : Icons.info_outline_rounded,
                size: 18,
                color: isSevere ? AppColors.textError : AppColors.textPrimary,
              ),
              const SizedBox(width: AppSpacing.space8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      message,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: isSevere
                            ? AppColors.textError
                            : AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.space4),
                    TextButton(
                      onPressed: () => onSettingChanged(PlaySetting.indoor),
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(0, 36),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text('Use indoor ideas instead'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    // Outdoor suggested (mild weather), and caregiver chose indoor play.
    if (hint.isOutdoorSuggested && selectedSetting == PlaySetting.indoor) {
      return Padding(
        padding: const EdgeInsets.only(top: AppSpacing.space12),
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.space12),
          decoration: BoxDecoration(
            color: AppColors.softGreen,
            borderRadius: BorderRadius.circular(AppRadius.chip),
            border: Border.all(color: AppColors.borderSubtle),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.wb_sunny_outlined,
                size: 18,
                color: AppColors.forest,
              ),
              const SizedBox(width: AppSpacing.space8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Weather$locationLabel looks pleasant for outdoor play today. Staying indoors is always fine whenever it suits your routine.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.space4),
                    TextButton(
                      onPressed: () => onSettingChanged(PlaySetting.outdoor),
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(0, 36),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text('Switch to outdoor ideas'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hint = weatherHint;
    final sectionLabelStyle = theme.textTheme.bodyMedium?.copyWith(
      fontWeight: FontWeight.w600,
    );

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: const BorderSide(color: AppColors.borderSubtle),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.space16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Idea helper',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: AppSpacing.space4),
            Text(
              'Find a play idea with the time and materials you have.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.space16),
            if (hint != null && !hint.isUnavailable) ...[
              WeatherHintBanner(
                hint: hint,
                cityLabel: weatherCityLabel,
                advisoryTone: true,
              ),
              const SizedBox(height: AppSpacing.space16),
            ],
            Text('How much time do you have?', style: sectionLabelStyle),
            const SizedBox(height: AppSpacing.space8),
            Wrap(
              spacing: AppSpacing.space8,
              runSpacing: AppSpacing.space8,
              children: timeOptions.map((mins) {
                return ChoiceChip(
                  label: Text('$mins min'),
                  selected: selectedTimeMinutes == mins,
                  onSelected: (selected) {
                    if (selected) onTimeChanged(mins);
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: AppSpacing.space16),
            Text('Where will you play?', style: sectionLabelStyle),
            const SizedBox(height: AppSpacing.space8),
            Wrap(
              spacing: AppSpacing.space8,
              runSpacing: AppSpacing.space8,
              children: PlaySettingOption.values.map((opt) {
                return ChoiceChip(
                  label: Text(opt.label),
                  selected: selectedSetting == opt.code,
                  onSelected: (selected) {
                    if (selected) onSettingChanged(opt.code);
                  },
                );
              }).toList(),
            ),
            ?_buildSettingWeatherNote(context, hint),
            if (onDomainChanged != null) ...[
              const SizedBox(height: AppSpacing.space16),
              Text('Kind of play', style: sectionLabelStyle),
              const SizedBox(height: AppSpacing.space8),
              Wrap(
                spacing: AppSpacing.space8,
                runSpacing: AppSpacing.space8,
                children: [
                  ChoiceChip(
                    label: const Text('All'),
                    selected: selectedDomain == null,
                    onSelected: (selected) {
                      if (selected) onDomainChanged!(null);
                    },
                  ),
                  ...developmentalDomains.map(
                    (domain) => ChoiceChip(
                      label: Text(domain.$2),
                      selected: selectedDomain == domain.$1,
                      onSelected: (selected) {
                        if (selected) onDomainChanged!(domain.$1);
                      },
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: AppSpacing.space16),
            Text('Child age range', style: sectionLabelStyle),
            const SizedBox(height: AppSpacing.space8),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: selectedAgeBand,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                contentPadding: EdgeInsets.symmetric(
                  horizontal: AppSpacing.space12,
                  vertical: AppSpacing.space8,
                ),
              ),
              items: ageBands.map((band) {
                return DropdownMenuItem<String>(
                  value: band.code,
                  child: Text(band.label),
                );
              }).toList(),
              onChanged: (val) {
                if (val != null) onAgeBandChanged(val);
              },
            ),
            const SizedBox(height: AppSpacing.space16),
            Text('Language', style: sectionLabelStyle),
            const SizedBox(height: AppSpacing.space8),
            Wrap(
              spacing: AppSpacing.space8,
              runSpacing: AppSpacing.space8,
              children: PlayLanguageOption.values.map((opt) {
                return ChoiceChip(
                  label: Text(opt.label),
                  selected: selectedLanguage == opt.code,
                  onSelected: (selected) {
                    if (selected) onLanguageChanged(opt.code);
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: AppSpacing.space16),
            Text('What do you have at home?', style: sectionLabelStyle),
            const SizedBox(height: AppSpacing.space4),
            TextFormField(
              controller: materialsController,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                hintText: 'For example: cups, spoon, towel, paper',
                helperText: 'Materials only, no names. Comma-separated.',
              ),
            ),
            const SizedBox(height: AppSpacing.space16),
            Container(
              padding: const EdgeInsets.all(AppSpacing.space12),
              decoration: BoxDecoration(
                color: AppColors.surfaceCanvas,
                borderRadius: BorderRadius.circular(AppRadius.chip),
                border: Border.all(color: AppColors.borderSubtle),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.lock_outline,
                    size: 18,
                    color: AppColors.textSecondary,
                  ),
                  const SizedBox(width: AppSpacing.space8),
                  Expanded(
                    child: Text(
                      'We send only: time, setting, materials, and age band. '
                      'Child names and notes are never sent.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.space24),
            SizedBox(
              width: double.infinity,
              height: AppSizes.touchTarget,
              child: FilledButton(
                onPressed: onSubmit,
                child: const Text('Find play ideas'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
