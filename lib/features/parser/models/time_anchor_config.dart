/// Pure-Dart 24-hour clock time (`hour`: 0–23, `minute`: 0–59).
class ClockTime {
  const ClockTime(this.hour, this.minute)
    : assert(hour >= 0 && hour <= 23, 'hour must be 0..23'),
      assert(minute >= 0 && minute <= 59, 'minute must be 0..59');

  final int hour;
  final int minute;

  /// Returns a [DateTime] combining [date]'s calendar day with this clock time.
  DateTime onDate(DateTime date) =>
      DateTime(date.year, date.month, date.day, hour, minute);

  /// Returns a [ClockTime] shifted by [deltaMinutes], wrapping cleanly within
  /// 24 hours.
  ClockTime addMinutes(int deltaMinutes) {
    final total = (hour * 60 + minute + deltaMinutes) % (24 * 60);
    final normalized = total < 0 ? total + (24 * 60) : total;
    return ClockTime(normalized ~/ 60, normalized % 60);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ClockTime && hour == other.hour && minute == other.minute;

  @override
  int get hashCode => Object.hash(hour, minute);

  @override
  String toString() =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
}

/// Named Bangla/Banglish time-of-day periods.
enum TimeOfDayAnchor { sokal, dupur, bikal, sondha, raat }

/// User-configurable default clock times for Bangla/Banglish time-of-day anchors.
class TimeAnchorConfig {
  const TimeAnchorConfig({
    this.sokal = const ClockTime(8, 0),
    this.dupur = const ClockTime(13, 30),
    this.bikal = const ClockTime(16, 30),
    this.sondha = const ClockTime(18, 30),
    this.raat = const ClockTime(21, 0),
  });

  const TimeAnchorConfig.defaults() : this();

  final ClockTime sokal;
  final ClockTime dupur;
  final ClockTime bikal;
  final ClockTime sondha;
  final ClockTime raat;

  ClockTime forAnchor(TimeOfDayAnchor anchor) {
    return switch (anchor) {
      TimeOfDayAnchor.sokal => sokal,
      TimeOfDayAnchor.dupur => dupur,
      TimeOfDayAnchor.bikal => bikal,
      TimeOfDayAnchor.sondha => sondha,
      TimeOfDayAnchor.raat => raat,
    };
  }

  /// Ordered anchors from earliest to latest in a day.
  List<ClockTime> get orderedTimes => [sokal, dupur, bikal, sondha, raat];

  TimeAnchorConfig copyWith({
    ClockTime? sokal,
    ClockTime? dupur,
    ClockTime? bikal,
    ClockTime? sondha,
    ClockTime? raat,
  }) {
    return TimeAnchorConfig(
      sokal: sokal ?? this.sokal,
      dupur: dupur ?? this.dupur,
      bikal: bikal ?? this.bikal,
      sondha: sondha ?? this.sondha,
      raat: raat ?? this.raat,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TimeAnchorConfig &&
          sokal == other.sokal &&
          dupur == other.dupur &&
          bikal == other.bikal &&
          sondha == other.sondha &&
          raat == other.raat;

  @override
  int get hashCode => Object.hash(sokal, dupur, bikal, sondha, raat);
}
