import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/database/app_database.dart';
import '../../parser/models/parsed_reminder.dart';

/// Shared UI helpers for categories, time formatting, recurrence labels,
/// smart snooze targets, and Play-Store-safe dialer launching.
abstract final class ReminderUiHelpers {
  static const MethodChannel _dialerChannel = MethodChannel(
    'com.dakghori.app/dialer',
  );

  static IconData categoryIcon(ReminderCategory category) {
    return switch (category) {
      ReminderCategory.bills => Icons.receipt_long_rounded,
      ReminderCategory.medicine => Icons.medication_rounded,
      ReminderCategory.bazar => Icons.shopping_basket_rounded,
      ReminderCategory.calls => Icons.call_rounded,
      ReminderCategory.general => Icons.notifications_active_rounded,
    };
  }

  static String categoryLabel(ReminderCategory category) {
    return switch (category) {
      ReminderCategory.bills => 'Bills',
      ReminderCategory.medicine => 'Medicine',
      ReminderCategory.bazar => 'Bazar',
      ReminderCategory.calls => 'Calls',
      ReminderCategory.general => 'General',
    };
  }

  static Color categoryColor(ReminderCategory category) {
    return switch (category) {
      ReminderCategory.bills => const Color(0xFF0284C7),
      ReminderCategory.medicine => const Color(0xFFDC2626),
      ReminderCategory.bazar => const Color(0xFF16A34A),
      ReminderCategory.calls => AppColors.primary,
      ReminderCategory.general => AppColors.accentDark,
    };
  }

  static String? recurrenceLabel(String? rule, int interval) {
    return switch (rule) {
      RecurrenceRuleStorage.daily => 'Daily',
      RecurrenceRuleStorage.weekly => 'Weekly',
      RecurrenceRuleStorage.monthly => 'Monthly',
      RecurrenceRuleStorage.intervalDays => 'Every $interval days',
      _ => null,
    };
  }

  /// Formats a reminder timestamp concisely relative to [now]
  /// (e.g., `Today, 5:30 PM`, `Tomorrow, 8:00 AM`, `Fri, 19 Jun • 1:15 PM`).
  static String formatSchedule(DateTime scheduledAt, {DateTime? now}) {
    final ref = now ?? DateTime.now();
    final today = DateTime(ref.year, ref.month, ref.day);
    final tomorrow = today.add(const Duration(days: 1));
    final targetDay = DateTime(
      scheduledAt.year,
      scheduledAt.month,
      scheduledAt.day,
    );
    final timeStr = DateFormat('h:mm a').format(scheduledAt);

    if (targetDay == today) {
      return 'Today, $timeStr';
    }
    if (targetDay == tomorrow) {
      return 'Tomorrow, $timeStr';
    }
    final dateStr = DateFormat('EEE, d MMM').format(scheduledAt);
    return '$dateStr • $timeStr';
  }

  /// Computes the target time for the four 1-tap Smart Snooze chips.
  static DateTime computeSmartSnooze(SmartSnoozeOption option, DateTime now) {
    return switch (option) {
      SmartSnoozeOption.plus15Min => now.add(const Duration(minutes: 15)),
      SmartSnoozeOption.plus1Hr => now.add(const Duration(hours: 1)),
      SmartSnoozeOption.tonight => _nextClock(now, hour: 21, minute: 0),
      SmartSnoozeOption.tomorrowMorning => DateTime(
        now.year,
        now.month,
        now.day,
        8,
        0,
      ).add(const Duration(days: 1)),
    };
  }

  static DateTime _nextClock(
    DateTime now, {
    required int hour,
    required int minute,
  }) {
    final todayTarget = DateTime(now.year, now.month, now.day, hour, minute);
    if (todayTarget.isAfter(now)) return todayTarget;
    return todayTarget.add(const Duration(days: 1));
  }

  /// Computes the next scheduled [DateTime] when a recurring reminder is
  /// marked Done. Returns `null` for non-recurring reminders.
  static DateTime? computeNextOccurrence(Reminder reminder) {
    final current = reminder.scheduledAt;
    final interval = reminder.recurrenceInterval <= 0
        ? 1
        : reminder.recurrenceInterval;

    return switch (reminder.recurrenceRule) {
      RecurrenceRuleStorage.daily => current.add(Duration(days: interval)),
      RecurrenceRuleStorage.weekly => current.add(Duration(days: 7 * interval)),
      RecurrenceRuleStorage.monthly => _addMonths(current, interval),
      RecurrenceRuleStorage.intervalDays => current.add(
        Duration(days: interval),
      ),
      _ => null,
    };
  }

  static DateTime _addMonths(DateTime dt, int months) {
    final totalMonths = dt.year * 12 + (dt.month - 1) + months;
    final year = totalMonths ~/ 12;
    final month = (totalMonths % 12) + 1;
    final lastDay = DateTime(year, month + 1, 0).day;
    return DateTime(
      year,
      month,
      dt.day.clamp(1, lastDay),
      dt.hour,
      dt.minute,
      dt.second,
    );
  }

  /// Opens the device dialer using `ACTION_DIAL` (no `CALL_PHONE` permission
  /// required — Play Store compliant).
  static Future<bool> openDialer({String phoneNumber = ''}) async {
    try {
      final result = await _dialerChannel.invokeMethod<bool>(
        'openDialer',
        {'number': phoneNumber},
      );
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}

enum SmartSnoozeOption { plus15Min, plus1Hr, tonight, tomorrowMorning }
