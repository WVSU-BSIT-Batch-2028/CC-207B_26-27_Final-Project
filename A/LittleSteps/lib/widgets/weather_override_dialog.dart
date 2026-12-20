import 'package:flutter/material.dart';

import '../models/weather.dart';
import '../theme/app_tokens.dart';

/// Choice returned by [showWeatherOverrideDialog].
enum WeatherOverrideAction {
  /// Switch the play setting to indoor ideas before submitting.
  switchToIndoor,

  /// Continue requesting outdoor or mixed ideas despite the weather warning.
  proceedAnyway,

  /// Cancel submission and return to the form.
  cancel,
}

/// Prompts the caregiver before requesting outdoor play during severe weather.
///
/// Shown only when [weatherHint] reports a severe advisory (such as a
/// thunderstorm, heavy rain, or extreme heat) and the caregiver has chosen
/// outdoor or mixed play.
Future<WeatherOverrideAction> showWeatherOverrideDialog(
  BuildContext context, {
  required WeatherHint weatherHint,
  required String selectedAgeBand,
  String? cityLabel,
}) async {
  final locationSuffix = (cityLabel != null && cityLabel.isNotEmpty)
      ? ' in $cityLabel'
      : '';
  final isHeat = weatherHint.advisoryReason == WeatherHint.reasonHeat;
  final isThunderstorm =
      weatherHint.advisoryReason == WeatherHint.reasonThunderstorm;

  final title = isHeat
      ? 'Extreme heat alert$locationSuffix'
      : (isThunderstorm
            ? 'Thunderstorm alert$locationSuffix'
            : 'Heavy rain alert$locationSuffix');

  final baseMessage = isHeat
      ? 'Current conditions show dangerous heat levels. Young children overheat quickly outdoors, so indoor play in a shaded, ventilated space is safer right now.'
      : (isThunderstorm
            ? 'Storm conditions are forecast right now. For your child\'s safety, indoor play is recommended until the storm passes.'
            : 'Heavy rain is forecast right now. Slippery surfaces and wet weather can be unsafe for young children outdoors.');

  final infantNote = selectedAgeBand == '0-5m'
      ? '\n\nFor infants under 6 months, avoid direct sun, high heat, and wet outdoor exposure.'
      : '';

  final result = await showDialog<WeatherOverrideAction>(
    context: context,
    builder: (dialogContext) {
      return AlertDialog(
        icon: Icon(
          isHeat ? Icons.thermostat_outlined : Icons.thunderstorm_outlined,
          color: AppColors.textError,
        ),
        title: Text(title),
        content: Text('$baseMessage$infantNote'),
        actions: [
          TextButton(
            onPressed: () =>
                Navigator.of(dialogContext)
                    .pop(WeatherOverrideAction.proceedAnyway),
            child: const Text('Show outdoor ideas anyway'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext)
                    .pop(WeatherOverrideAction.switchToIndoor),
            child: const Text('Switch to indoor ideas'),
          ),
        ],
      );
    },
  );

  return result ?? WeatherOverrideAction.cancel;
}
