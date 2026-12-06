import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/reminders_dao.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/services/alarm_service.dart';
import '../../../core/services/audio_service.dart';
import '../../parser/banglish_parser.dart';
import '../../parser/models/parsed_reminder.dart';
import '../utils/reminder_ui_helpers.dart';

/// Clock source overrideable in tests for deterministic time filtering/parsing.
final clockNowProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Pure-Dart offline Bangla/Banglish parser provider.
final banglishParserProvider = Provider<BanglishParser>(
  (ref) => const BanglishParser(),
);

/// Reactive stream of active reminders scheduled for today.
final todayRemindersProvider = StreamProvider<List<Reminder>>((ref) {
  final dao = ref.watch(remindersDaoProvider);
  final now = ref.watch(clockNowProvider)();
  return dao.watchTodayReminders(now: now);
});

/// Reactive stream of active upcoming reminders (tomorrow onward).
final upcomingRemindersProvider = StreamProvider<List<Reminder>>((ref) {
  final dao = ref.watch(remindersDaoProvider);
  final now = ref.watch(clockNowProvider)();
  return dao.watchUpcomingReminders(now: now);
});

/// Reactive stream of completed reminders.
final completedRemindersProvider = StreamProvider<List<Reminder>>((ref) {
  final dao = ref.watch(remindersDaoProvider);
  return dao.watchCompletedReminders();
});

/// Coordinates Drift persistence, exact alarm scheduling, and voice-clip cleanup.
final reminderActionsProvider = Provider<ReminderActions>((ref) {
  return ReminderActions(
    dao: ref.watch(remindersDaoProvider),
    alarmService: ref.watch(alarmServiceProvider),
    audioService: ref.watch(audioServiceProvider),
  );
});

class ReminderActions {
  const ReminderActions({
    required this.dao,
    required this.alarmService,
    required this.audioService,
  });

  final RemindersDao dao;
  final AlarmService alarmService;
  final AudioService audioService;

  /// Persists a single [ParsedReminder] into Drift and schedules its exact alarm.
  Future<Reminder> saveParsedReminder(
    ParsedReminder parsed, {
    DateTime? overrideScheduledAt,
    String? overrideTitle,
    ReminderCategory? overrideCategory,
    String? overrideRecurrenceRule,
    int? overrideRecurrenceInterval,
    String? audioFilePath,
    bool nagMode = false,
  }) async {
    final scheduledAt =
        overrideScheduledAt ??
        parsed.scheduledAt ??
        DateTime.now().add(const Duration(hours: 1));
    final recurrenceRule =
        overrideRecurrenceRule ??
        RecurrenceRuleStorage.fromRule(parsed.recurrence);
    final recurrenceInterval =
        overrideRecurrenceInterval ?? parsed.recurrence?.interval ?? 1;

    final id = await dao.insertReminder(
      RemindersCompanion.insert(
        title: (overrideTitle ?? parsed.title).trim(),
        scheduledAt: scheduledAt,
        category: Value(overrideCategory ?? parsed.category),
        recurrenceRule: Value(
          recurrenceRule == RecurrenceRuleStorage.none ? null : recurrenceRule,
        ),
        recurrenceInterval: Value(recurrenceInterval),
        audioFilePath: Value(audioFilePath),
        nagMode: Value(nagMode),
      ),
    );

    final saved = (await dao.getReminderById(id))!;
    await alarmService.scheduleReminder(saved);
    return saved;
  }

  /// Persists and schedules a batch of parsed reminders (e.g., from multi-task
  /// voice splitting).
  Future<List<Reminder>> saveParsedBatch(
    List<ParsedReminder> items, {
    String? audioFilePath,
  }) async {
    final saved = <Reminder>[];
    for (final item in items) {
      saved.add(
        await saveParsedReminder(item, audioFilePath: audioFilePath),
      );
    }
    return saved;
  }

  /// Updates an existing [reminder] and reschedules (or cancels) its alarm.
  Future<void> updateReminder(Reminder reminder) async {
    await dao.updateReminder(reminder);
    if (reminder.isCompleted) {
      await alarmService.cancelReminder(reminder.id);
    } else {
      await alarmService.scheduleReminder(reminder);
    }
  }

  /// Marks [reminder] as completed, cancels its pending alarm, and if recurring,
  /// inserts & schedules the next occurrence automatically.
  Future<void> completeReminder(Reminder reminder) async {
    await alarmService.cancelReminder(reminder.id);
    await dao.markCompleted(reminder.id);

    final nextTime = ReminderUiHelpers.computeNextOccurrence(reminder);
    if (nextTime != null) {
      final nextId = await dao.insertReminder(
        RemindersCompanion.insert(
          title: reminder.title,
          scheduledAt: nextTime,
          category: Value(reminder.category),
          recurrenceRule: Value(reminder.recurrenceRule),
          recurrenceInterval: Value(reminder.recurrenceInterval),
          audioFilePath: Value(reminder.audioFilePath),
          nagMode: Value(reminder.nagMode),
        ),
      );
      final nextReminder = await dao.getReminderById(nextId);
      if (nextReminder != null) {
        await alarmService.scheduleReminder(nextReminder);
      }
    }
  }

  /// Snoozes [reminder] to [newTime] and reschedules its exact alarm.
  Future<void> snoozeReminder(Reminder reminder, DateTime newTime) async {
    await alarmService.cancelReminder(reminder.id);
    await dao.snoozeReminder(reminder.id, newTime);
    final updated = await dao.getReminderById(reminder.id);
    if (updated != null) {
      await alarmService.scheduleReminder(updated);
    }
  }

  /// Deletes [reminder], cancels its alarm, and removes any saved `.m4a` clip.
  Future<void> deleteReminder(Reminder reminder) async {
    await alarmService.cancelReminder(reminder.id);
    final path = reminder.audioFilePath;
    if (path != null && path.isNotEmpty) {
      await audioService.deleteClip(path);
    }
    await dao.deleteReminder(reminder.id);
  }
}
