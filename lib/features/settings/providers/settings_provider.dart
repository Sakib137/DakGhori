import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/theme/app_strings.dart';
import '../../parser/models/prayer_times_config.dart';
import '../../parser/models/time_anchor_config.dart';
import '../../reminders/providers/reminders_providers.dart';
import '../models/app_settings.dart';

/// Storage abstraction over [SharedPreferencesAsync] so unit/widget tests can
/// run without platform channels.
abstract class SettingsStorage {
  Future<String?> getString(String key);
  Future<bool?> getBool(String key);
  Future<void> setString(String key, String value);
  Future<void> setBool(String key, bool value);
}

class SharedPrefsSettingsStorage implements SettingsStorage {
  SharedPrefsSettingsStorage([SharedPreferencesAsync? prefs])
    : _prefs = prefs ?? SharedPreferencesAsync();

  final SharedPreferencesAsync _prefs;

  @override
  Future<String?> getString(String key) => _prefs.getString(key);

  @override
  Future<bool?> getBool(String key) => _prefs.getBool(key);

  @override
  Future<void> setString(String key, String value) =>
      _prefs.setString(key, value);

  @override
  Future<void> setBool(String key, bool value) => _prefs.setBool(key, value);
}

class InMemorySettingsStorage implements SettingsStorage {
  final Map<String, Object> _store = {};

  @override
  Future<String?> getString(String key) async => _store[key] as String?;

  @override
  Future<bool?> getBool(String key) async => _store[key] as bool?;

  @override
  Future<void> setString(String key, String value) async {
    _store[key] = value;
  }

  @override
  Future<void> setBool(String key, bool value) async {
    _store[key] = value;
  }
}

final settingsStorageProvider = Provider<SettingsStorage>(
  (ref) => SharedPrefsSettingsStorage(),
);

final settingsProvider = StateNotifierProvider<SettingsNotifier, AppSettings>(
  (ref) => SettingsNotifier(ref.watch(settingsStorageProvider)),
);

final appStringsProvider = Provider<AppStrings>(
  (ref) => AppStrings(ref.watch(settingsProvider).language),
);

final timeAnchorConfigProvider = Provider<TimeAnchorConfig>(
  (ref) => ref.watch(settingsProvider).timeAnchors,
);

final todayPrayerTimesProvider = Provider<PrayerTimesConfig>((ref) {
  final settings = ref.watch(settingsProvider);
  final now = ref.watch(clockNowProvider)();
  return settings.prayerTimesFor(now);
});

class SettingsNotifier extends StateNotifier<AppSettings> {
  SettingsNotifier(this._storage, {bool autoLoad = true})
    : super(const AppSettings()) {
    if (autoLoad) {
      unawaited(load());
    }
  }

  static const String _kLanguage = 'dakghori_language';
  static const String _kThemeMode = 'dakghori_theme_mode';
  static const String _kDistrict = 'dakghori_district';
  static const String _kSokal = 'dakghori_anchor_sokal';
  static const String _kDupur = 'dakghori_anchor_dupur';
  static const String _kBikal = 'dakghori_anchor_bikal';
  static const String _kSondha = 'dakghori_anchor_sondha';
  static const String _kRaat = 'dakghori_anchor_raat';
  static const String _kAiEnabled = 'dakghori_ai_enabled';
  static const String _kGeminiKey = 'dakghori_gemini_api_key';
  static const String _kBatteryDismissed = 'dakghori_battery_wizard_dismissed';

  final SettingsStorage _storage;

  Future<void> load() async {
    try {
      final langRaw = await _storage.getString(_kLanguage);
      final themeRaw = await _storage.getString(_kThemeMode);
      final districtId = await _storage.getString(_kDistrict);
      final sokal = _decodeClock(await _storage.getString(_kSokal));
      final dupur = _decodeClock(await _storage.getString(_kDupur));
      final bikal = _decodeClock(await _storage.getString(_kBikal));
      final sondha = _decodeClock(await _storage.getString(_kSondha));
      final raat = _decodeClock(await _storage.getString(_kRaat));
      final aiEnabled = await _storage.getBool(_kAiEnabled);
      final geminiKey = await _storage.getString(_kGeminiKey);
      final batteryDismissed = await _storage.getBool(_kBatteryDismissed);

      if (!mounted) return;
      state = state.copyWith(
        language: langRaw == 'bn' ? AppLanguage.bn : AppLanguage.en,
        themeMode: _decodeTheme(themeRaw),
        districtId: districtId ?? state.districtId,
        timeAnchors: state.timeAnchors.copyWith(
          sokal: sokal,
          dupur: dupur,
          bikal: bikal,
          sondha: sondha,
          raat: raat,
        ),
        aiFallbackEnabled: aiEnabled ?? state.aiFallbackEnabled,
        geminiApiKey: geminiKey ?? state.geminiApiKey,
        batteryWizardDismissed:
            batteryDismissed ?? state.batteryWizardDismissed,
      );
    } catch (_) {
      // Keep safe defaults if platform storage is unavailable (e.g. unit tests).
    }
  }

  Future<void> setLanguage(AppLanguage language) async {
    state = state.copyWith(language: language);
    await _safeWrite(() => _storage.setString(_kLanguage, language.name));
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    state = state.copyWith(themeMode: mode);
    await _safeWrite(() => _storage.setString(_kThemeMode, mode.name));
  }

  Future<void> setDistrict(String districtId) async {
    state = state.copyWith(districtId: districtId);
    await _safeWrite(() => _storage.setString(_kDistrict, districtId));
  }

  Future<void> setTimeAnchor(TimeOfDayAnchor anchor, ClockTime time) async {
    final updated = switch (anchor) {
      TimeOfDayAnchor.sokal => state.timeAnchors.copyWith(sokal: time),
      TimeOfDayAnchor.dupur => state.timeAnchors.copyWith(dupur: time),
      TimeOfDayAnchor.bikal => state.timeAnchors.copyWith(bikal: time),
      TimeOfDayAnchor.sondha => state.timeAnchors.copyWith(sondha: time),
      TimeOfDayAnchor.raat => state.timeAnchors.copyWith(raat: time),
    };
    state = state.copyWith(timeAnchors: updated);

    final key = switch (anchor) {
      TimeOfDayAnchor.sokal => _kSokal,
      TimeOfDayAnchor.dupur => _kDupur,
      TimeOfDayAnchor.bikal => _kBikal,
      TimeOfDayAnchor.sondha => _kSondha,
      TimeOfDayAnchor.raat => _kRaat,
    };
    await _safeWrite(() => _storage.setString(key, _encodeClock(time)));
  }

  Future<void> resetTimeAnchors() async {
    const defaults = TimeAnchorConfig.defaults();
    state = state.copyWith(timeAnchors: defaults);
    await _safeWrite(() async {
      await _storage.setString(_kSokal, _encodeClock(defaults.sokal));
      await _storage.setString(_kDupur, _encodeClock(defaults.dupur));
      await _storage.setString(_kBikal, _encodeClock(defaults.bikal));
      await _storage.setString(_kSondha, _encodeClock(defaults.sondha));
      await _storage.setString(_kRaat, _encodeClock(defaults.raat));
    });
  }

  Future<void> setAiFallbackEnabled(bool enabled) async {
    state = state.copyWith(aiFallbackEnabled: enabled);
    await _safeWrite(() => _storage.setBool(_kAiEnabled, enabled));
  }

  Future<void> setGeminiApiKey(String apiKey) async {
    state = state.copyWith(geminiApiKey: apiKey.trim());
    await _safeWrite(() => _storage.setString(_kGeminiKey, apiKey.trim()));
  }

  Future<void> dismissBatteryWizard() async {
    state = state.copyWith(batteryWizardDismissed: true);
    await _safeWrite(() => _storage.setBool(_kBatteryDismissed, true));
  }

  Future<void> _safeWrite(Future<void> Function() action) async {
    try {
      await action();
    } catch (_) {
      // Ignore storage persistence errors in non-platform test environments.
    }
  }

  String _encodeClock(ClockTime time) => '${time.hour}:${time.minute}';

  ClockTime? _decodeClock(String? raw) {
    if (raw == null || !raw.contains(':')) return null;
    final parts = raw.split(':');
    if (parts.length != 2) return null;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) {
      return null;
    }
    return ClockTime(h, m);
  }

  ThemeMode _decodeTheme(String? raw) {
    return switch (raw) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }
}
