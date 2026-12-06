import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_strings.dart';
import '../../parser/models/prayer_times_config.dart';
import '../../parser/models/time_anchor_config.dart';
import 'bangladesh_district.dart';

/// Persisted user preferences for DakGhori.
class AppSettings {
  const AppSettings({
    this.language = AppLanguage.en,
    this.themeMode = ThemeMode.system,
    this.timeAnchors = const TimeAnchorConfig.defaults(),
    this.districtId = 'dhaka',
    this.aiFallbackEnabled = false,
    this.geminiApiKey = '',
    this.batteryWizardDismissed = false,
  });

  final AppLanguage language;
  final ThemeMode themeMode;
  final TimeAnchorConfig timeAnchors;
  final String districtId;
  final bool aiFallbackEnabled;
  final String geminiApiKey;
  final bool batteryWizardDismissed;

  BangladeshDistrict get district => BangladeshDistricts.byId(districtId);

  PrayerTimesConfig prayerTimesFor(DateTime date) =>
      district.prayerTimesFor(date);

  bool get canUseAiFallback =>
      aiFallbackEnabled && geminiApiKey.trim().isNotEmpty;

  AppSettings copyWith({
    AppLanguage? language,
    ThemeMode? themeMode,
    TimeAnchorConfig? timeAnchors,
    String? districtId,
    bool? aiFallbackEnabled,
    String? geminiApiKey,
    bool? batteryWizardDismissed,
  }) {
    return AppSettings(
      language: language ?? this.language,
      themeMode: themeMode ?? this.themeMode,
      timeAnchors: timeAnchors ?? this.timeAnchors,
      districtId: districtId ?? this.districtId,
      aiFallbackEnabled: aiFallbackEnabled ?? this.aiFallbackEnabled,
      geminiApiKey: geminiApiKey ?? this.geminiApiKey,
      batteryWizardDismissed:
          batteryWizardDismissed ?? this.batteryWizardDismissed,
    );
  }
}
