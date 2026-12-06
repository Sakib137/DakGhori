/// Auto-assigned reminder categories.
enum ReminderCategory { bills, medicine, bazar, calls, general }

/// Supported recurring schedule frequencies.
enum RecurrenceFrequency { daily, weekly, monthly, intervalDays }

/// Immutable recurrence definition extracted from natural language input.
class RecurrenceRule {
  const RecurrenceRule({
    required this.frequency,
    this.interval = 1,
    this.weekday,
    this.dayOfMonth,
  });

  const RecurrenceRule.daily()
    : frequency = RecurrenceFrequency.daily,
      interval = 1,
      weekday = null,
      dayOfMonth = null;

  const RecurrenceRule.weekly({this.weekday, this.interval = 1})
    : frequency = RecurrenceFrequency.weekly,
      dayOfMonth = null;

  const RecurrenceRule.monthly({required int this.dayOfMonth, this.interval = 1})
    : frequency = RecurrenceFrequency.monthly,
      weekday = null;

  const RecurrenceRule.intervalDays(this.interval)
    : frequency = RecurrenceFrequency.intervalDays,
      weekday = null,
      dayOfMonth = null;

  final RecurrenceFrequency frequency;
  final int interval;

  /// ISO weekday (`DateTime.monday` = 1 .. `DateTime.sunday` = 7) when
  /// [frequency] is [RecurrenceFrequency.weekly].
  final int? weekday;

  /// Day of month (`1..31`) when [frequency] is [RecurrenceFrequency.monthly].
  final int? dayOfMonth;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RecurrenceRule &&
          frequency == other.frequency &&
          interval == other.interval &&
          weekday == other.weekday &&
          dayOfMonth == other.dayOfMonth;

  @override
  int get hashCode => Object.hash(frequency, interval, weekday, dayOfMonth);

  @override
  String toString() =>
      'RecurrenceRule(frequency: $frequency, interval: $interval, '
      'weekday: $weekday, dayOfMonth: $dayOfMonth)';
}

/// Result produced by `BanglishParser.parse`.
class ParsedReminder {
  const ParsedReminder({
    required this.title,
    required this.rawInput,
    required this.scheduledAt,
    required this.category,
    this.recurrence,
    this.needsAiFallback = false,
  });

  /// Cleaned task description with matched date/time/recurrence tokens removed.
  final String title;

  /// Original input (or split clause) this reminder was parsed from.
  final String rawInput;

  /// Resolved local date and time, or `null` when no time could be inferred.
  final DateTime? scheduledAt;

  /// Auto-detected category (`bills`, `medicine`, `bazar`, `calls`, `general`).
  final ReminderCategory category;

  /// Optional recurrence rule if a repeating pattern was detected.
  final RecurrenceRule? recurrence;

  /// `true` when the offline parser could not detect a time/date expression and
  /// an optional online AI fallback may be invoked.
  final bool needsAiFallback;

  ParsedReminder copyWith({
    String? title,
    String? rawInput,
    DateTime? scheduledAt,
    bool clearScheduledAt = false,
    ReminderCategory? category,
    RecurrenceRule? recurrence,
    bool clearRecurrence = false,
    bool? needsAiFallback,
  }) {
    return ParsedReminder(
      title: title ?? this.title,
      rawInput: rawInput ?? this.rawInput,
      scheduledAt: clearScheduledAt ? null : (scheduledAt ?? this.scheduledAt),
      category: category ?? this.category,
      recurrence: clearRecurrence ? null : (recurrence ?? this.recurrence),
      needsAiFallback: needsAiFallback ?? this.needsAiFallback,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ParsedReminder &&
          title == other.title &&
          rawInput == other.rawInput &&
          scheduledAt == other.scheduledAt &&
          category == other.category &&
          recurrence == other.recurrence &&
          needsAiFallback == other.needsAiFallback;

  @override
  int get hashCode => Object.hash(
    title,
    rawInput,
    scheduledAt,
    category,
    recurrence,
    needsAiFallback,
  );

  @override
  String toString() =>
      'ParsedReminder(title: "$title", scheduledAt: $scheduledAt, '
      'category: $category, recurrence: $recurrence, '
      'needsAiFallback: $needsAiFallback)';
}
