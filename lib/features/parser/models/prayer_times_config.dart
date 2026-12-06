import 'package:adhan/adhan.dart';

import '../../../core/constants/banglish_lexicon.dart';
import 'time_anchor_config.dart';

/// Supported prayer anchors for offline prayer-time scheduling.
enum PrayerAnchor { fajr, dhuhr, asr, maghrib, isha, jumma }

/// Prayer times configuration used by `BanglishParser`.
///
/// Supports both fixed clock times (ideal for deterministic unit tests and user
/// overrides) and offline local calculation via the `adhan` package.
class PrayerTimesConfig {
  const PrayerTimesConfig({
    required this.fajr,
    required this.dhuhr,
    required this.asr,
    required this.maghrib,
    required this.isha,
    ClockTime? jumma,
    this.defaultAfterOffsetMinutes = 15,
    this.defaultBeforeOffsetMinutes = 15,
  }) : jumma = jumma ?? dhuhr;

  /// Computes offline prayer times using `adhan` for the given coordinates and
  /// calendar [date]. Defaults to Karachi method + Hanafi madhab (standard in
  /// Bangladesh).
  factory PrayerTimesConfig.fromCoordinates({
    required double latitude,
    required double longitude,
    required DateTime date,
    CalculationParameters? parameters,
    ClockTime? jummaOverride,
    int defaultAfterOffsetMinutes = 15,
    int defaultBeforeOffsetMinutes = 15,
    Duration? utcOffset,
  }) {
    final params = parameters ??
        (CalculationMethod.karachi.getParameters()..madhab = Madhab.hanafi);
    final coordinates = Coordinates(latitude, longitude);
    final dateComponents = DateComponents(date.year, date.month, date.day);
    final times = PrayerTimes(
      coordinates,
      dateComponents,
      params,
      utcOffset: utcOffset,
    );

    ClockTime toClock(DateTime dt) => ClockTime(dt.hour, dt.minute);

    return PrayerTimesConfig(
      fajr: toClock(times.fajr),
      dhuhr: toClock(times.dhuhr),
      asr: toClock(times.asr),
      maghrib: toClock(times.maghrib),
      isha: toClock(times.isha),
      jumma: jummaOverride ?? toClock(times.dhuhr).addMinutes(45),
      defaultAfterOffsetMinutes: defaultAfterOffsetMinutes,
      defaultBeforeOffsetMinutes: defaultBeforeOffsetMinutes,
    );
  }

  /// Offline prayer times calculated for Dhaka, Bangladesh (UTC+6).
  factory PrayerTimesConfig.dhaka(
    DateTime date, {
    int defaultAfterOffsetMinutes = 15,
    int defaultBeforeOffsetMinutes = 15,
  }) {
    return PrayerTimesConfig.fromCoordinates(
      latitude: BanglishLexicon.defaultLatitude,
      longitude: BanglishLexicon.defaultLongitude,
      date: date,
      defaultAfterOffsetMinutes: defaultAfterOffsetMinutes,
      defaultBeforeOffsetMinutes: defaultBeforeOffsetMinutes,
      utcOffset: const Duration(hours: 6),
    );
  }

  final ClockTime fajr;
  final ClockTime dhuhr;
  final ClockTime asr;
  final ClockTime maghrib;
  final ClockTime isha;
  final ClockTime jumma;

  /// Default offset added for phrases like *"Fajr er por"* or *"Maghrib er por"*.
  final int defaultAfterOffsetMinutes;

  /// Default offset subtracted for phrases like *"Maghrib er age"*.
  final int defaultBeforeOffsetMinutes;

  ClockTime forPrayer(PrayerAnchor prayer) {
    return switch (prayer) {
      PrayerAnchor.fajr => fajr,
      PrayerAnchor.dhuhr => dhuhr,
      PrayerAnchor.asr => asr,
      PrayerAnchor.maghrib => maghrib,
      PrayerAnchor.isha => isha,
      PrayerAnchor.jumma => jumma,
    };
  }
}
