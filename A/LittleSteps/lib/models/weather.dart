import 'package:flutter/foundation.dart';

import '../utils/domain_labels.dart';

/// A Philippine city location used for optional Open-Meteo weather hints.
@immutable
class WeatherLocation {
  /// Creates a [WeatherLocation] with display [name] and city coordinates.
  const WeatherLocation({
    required this.name,
    required this.latitude,
    required this.longitude,
  });

  /// Display name of the city.
  final String name;

  /// Approximate city-center latitude in decimal degrees.
  final double latitude;

  /// Approximate city-center longitude in decimal degrees.
  final double longitude;

  /// Default city location for Iloilo City.
  static const WeatherLocation iloiloCity = WeatherLocation(
    name: 'Iloilo City',
    latitude: 10.7202,
    longitude: 122.5621,
  );

  /// Supported Philippine cities for optional play-weather guidance.
  static const List<WeatherLocation> philippinesCities = [
    WeatherLocation(name: 'Manila', latitude: 14.5995, longitude: 120.9842),
    iloiloCity,
    WeatherLocation(name: 'Cebu City', latitude: 10.3157, longitude: 123.8854),
    WeatherLocation(name: 'Davao City', latitude: 7.1907, longitude: 125.4553),
    WeatherLocation(name: 'Baguio', latitude: 16.4023, longitude: 120.5960),
  ];

  /// Returns the matching city from [philippinesCities], or `null` if unknown.
  static WeatherLocation? byName(String? name) {
    if (name == null || name.isEmpty) return null;
    final lower = name.toLowerCase();
    for (final city in philippinesCities) {
      if (city.name.toLowerCase() == lower) {
        return city;
      }
    }
    return null;
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is WeatherLocation &&
        other.name == name &&
        other.latitude == latitude &&
        other.longitude == longitude;
  }

  @override
  int get hashCode => Object.hash(name, latitude, longitude);
}

/// A weather advisory hint for indoor or outdoor play planning.
@immutable
class WeatherHint {
  /// Creates a [WeatherHint] describing current play-weather guidance.
  const WeatherHint({
    required this.condition,
    required this.rainChance,
    required this.heatFlag,
    required this.suggestedSetting,
    this.hint,
    required this.attribution,
    this.advisoryLevel = advisoryNone,
    this.advisoryReason = reasonNone,
    this.apparentTempC,
  });

  /// Creates a [WeatherHint] from a JSON map returned by the catalog API.
  factory WeatherHint.fromJson(Map<String, dynamic> json) {
    final provenance = json['provenance'] as Map<String, dynamic>?;
    final condition = json['condition'] as String? ?? 'unavailable';
    final rainChance = (json['rainChance'] as num?)?.toInt() ?? 0;
    final heatFlag = json['heatFlag'] as bool? ?? false;
    final suggestedSetting =
        json['suggestedSetting'] as String? ?? PlaySetting.either;
    final rawLevel = json['advisoryLevel'] as String?;
    final rawReason = json['advisoryReason'] as String?;

    final derivedLevel =
        rawLevel ??
        (condition.toLowerCase() == 'thunderstorm'
            ? advisoryWarning
            : (suggestedSetting.toLowerCase() == settingIndoor
                  ? advisoryCaution
                  : advisoryNone));
    final derivedReason =
        rawReason ??
        (condition.toLowerCase() == 'thunderstorm'
            ? reasonThunderstorm
            : (heatFlag
                  ? reasonHeat
                  : (rainChance >= 50 ||
                            suggestedSetting.toLowerCase() == settingIndoor
                        ? reasonRain
                        : reasonNone)));

    return WeatherHint(
      condition: condition,
      rainChance: rainChance,
      heatFlag: heatFlag,
      suggestedSetting: suggestedSetting,
      hint: json['hint'] as String?,
      attribution:
          provenance?['attribution'] as String? ??
          'Weather data by Open-Meteo.com',
      advisoryLevel: derivedLevel,
      advisoryReason: derivedReason,
      apparentTempC: (json['apparentTempC'] as num?)?.toDouble(),
    );
  }

  /// Advisory level indicating normal conditions.
  static const String advisoryNone = 'none';

  /// Advisory level indicating moderate rain or heat caution.
  static const String advisoryCaution = 'caution';

  /// Advisory level indicating severe storm or extreme heat conditions.
  static const String advisoryWarning = 'warning';

  /// Advisory reason when no weather hazard is present.
  static const String reasonNone = 'none';

  /// Advisory reason for rain or showers.
  static const String reasonRain = 'rain';

  /// Advisory reason for active thunderstorms.
  static const String reasonThunderstorm = 'thunderstorm';

  /// Advisory reason for elevated or extreme heat.
  static const String reasonHeat = 'heat';

  /// Canonical API wire value for indoor play guidance.
  static const String settingIndoor = PlaySetting.indoor;

  /// Canonical API wire value for outdoor play guidance.
  static const String settingOutdoor = PlaySetting.outdoor;

  /// Canonical API wire value when either setting is suitable.
  static const String settingEither = PlaySetting.either;

  /// Normalized weather condition label from the forecast service.
  final String condition;

  /// Estimated percentage probability of rain (0 to 100).
  final int rainChance;

  /// Whether elevated heat makes indoor play preferable.
  final bool heatFlag;

  /// Suggested play setting ([settingIndoor], [settingOutdoor], or
  /// [settingEither]).
  final String suggestedSetting;

  /// Short caregiver-facing weather hint, or `null` when neutral.
  final String? hint;

  /// Required data-source attribution string.
  final String attribution;

  /// Severity tier (`none`, `caution`, or `warning`).
  final String advisoryLevel;

  /// Primary advisory trigger (`none`, `rain`, `thunderstorm`, or `heat`).
  final String advisoryReason;

  /// Current apparent temperature in degrees Celsius when reported.
  final double? apparentTempC;

  /// Whether current weather data is unavailable.
  bool get isUnavailable => condition == 'unavailable' || hint == null;

  /// Whether current conditions carry a severe weather warning.
  bool get isSevereWeather => advisoryLevel == advisoryWarning;

  /// Whether current conditions carry a moderate caution advisory.
  bool get isCautionWeather => advisoryLevel == advisoryCaution;

  /// Whether [suggestedSetting] recommends indoor play.
  bool get isIndoorSuggested => suggestedSetting.toLowerCase() == settingIndoor;

  /// Whether [suggestedSetting] recommends outdoor play.
  bool get isOutdoorSuggested =>
      suggestedSetting.toLowerCase() == settingOutdoor;

  /// Whether the forecast indicates rain, showers, or storms.
  bool get isRainy {
    const rainyConditions = {
      'rain',
      'rainy',
      'showers',
      'drizzle',
      'thunderstorm',
    };
    return rainyConditions.contains(condition.toLowerCase()) ||
        rainChance >= 50;
  }

  /// Returns a standardized caregiver-facing weather message.
  ///
  /// When [stripActionSuffix] is `true`, strips trailing `· Indoor ideas` or
  /// `· Outdoor ideas` suffixes so banners with an explicit action button do
  /// not repeat the call to action.
  String displayMessage({bool stripActionSuffix = false}) {
    final raw = (hint != null && hint!.trim().isNotEmpty)
        ? hint!.trim()
        : _defaultMessage();
    if (!stripActionSuffix) return raw;
    return raw.replaceFirst(
      RegExp(r'\s*·\s*(Indoor|Outdoor)\s+ideas$', caseSensitive: false),
      '',
    );
  }

  String _defaultMessage() {
    if (isIndoorSuggested) {
      if (isRainy) return 'Rainy weather · Indoor play suggested';
      if (heatFlag) return 'Warm weather · Indoor play suggested';
      return 'Indoor play suggested';
    }
    if (isOutdoorSuggested) {
      return 'Clear weather · Outdoor play suggested';
    }
    return 'Indoor or outdoor play works well today';
  }

  /// Serializes this [WeatherHint] to a JSON map.
  Map<String, dynamic> toJson() {
    return {
      'condition': condition,
      'rainChance': rainChance,
      'heatFlag': heatFlag,
      'suggestedSetting': suggestedSetting,
      'hint': hint,
      'provenance': {
        'source': 'Open-Meteo',
        'attribution': attribution,
        'license': 'CC BY 4.0',
      },
    };
  }
}
