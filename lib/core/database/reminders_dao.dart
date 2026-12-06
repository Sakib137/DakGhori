import 'package:drift/drift.dart';

import 'app_database.dart';

part 'reminders_dao.g.dart';

/// Data Access Object for CRUD operations and reactive streams on [Reminders].
@DriftAccessor(tables: [Reminders])
class RemindersDao extends DatabaseAccessor<AppDatabase>
    with _$RemindersDaoMixin {
  RemindersDao(super.db);

  /// Streams active reminders scheduled for today (`00:00` to `23:59:59.999`),
  /// ordered by [Reminders.scheduledAt] ascending.
  ///
  /// Accepts an optional [now] override for deterministic testing.
  Stream<List<Reminder>> watchTodayReminders({DateTime? now}) {
    final reference = now ?? DateTime.now();
    final startOfToday = DateTime(
      reference.year,
      reference.month,
      reference.day,
    );
    final startOfTomorrow = startOfToday.add(const Duration(days: 1));

    return (select(reminders)
          ..where(
            (t) =>
                t.isCompleted.equals(false) &
                t.scheduledAt.isBiggerOrEqualValue(startOfToday) &
                t.scheduledAt.isSmallerThanValue(startOfTomorrow),
          )
          ..orderBy([(t) => OrderingTerm.asc(t.scheduledAt)]))
        .watch();
  }

  /// Streams active reminders scheduled after today (from tomorrow `00:00`
  /// onward), ordered by [Reminders.scheduledAt] ascending.
  Stream<List<Reminder>> watchUpcomingReminders({DateTime? now}) {
    final reference = now ?? DateTime.now();
    final startOfTomorrow = DateTime(
      reference.year,
      reference.month,
      reference.day,
    ).add(const Duration(days: 1));

    return (select(reminders)
          ..where(
            (t) =>
                t.isCompleted.equals(false) &
                t.scheduledAt.isBiggerOrEqualValue(startOfTomorrow),
          )
          ..orderBy([(t) => OrderingTerm.asc(t.scheduledAt)]))
        .watch();
  }

  /// Streams completed reminders ordered most-recently-scheduled first.
  Stream<List<Reminder>> watchCompletedReminders() {
    return (select(reminders)
          ..where((t) => t.isCompleted.equals(true))
          ..orderBy([(t) => OrderingTerm.desc(t.scheduledAt)]))
        .watch();
  }

  /// Fetches all uncompleted reminders (optionally only those scheduled at or
  /// after [after]), ordered chronologically. Used for boot/launch rescheduling.
  Future<List<Reminder>> getPendingReminders({DateTime? after}) {
    final query = select(reminders)
      ..where((t) {
        final active = t.isCompleted.equals(false);
        if (after == null) return active;
        return active & t.scheduledAt.isBiggerOrEqualValue(after);
      })
      ..orderBy([(t) => OrderingTerm.asc(t.scheduledAt)]);
    return query.get();
  }

  /// Fetches a single reminder by [id], or `null` if not found.
  Future<Reminder?> getReminderById(int id) {
    return (select(reminders)..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  /// Inserts a new reminder and returns its auto-generated primary key `id`.
  Future<int> insertReminder(RemindersCompanion entry) {
    return into(reminders).insert(entry);
  }

  /// Replaces an existing [reminder] row. Returns `true` if a row was updated.
  Future<bool> updateReminder(Reminder reminder) {
    return update(reminders).replace(reminder);
  }

  /// Marks the reminder with [id] as completed. Returns affected row count.
  Future<int> markCompleted(int id) {
    return (update(reminders)..where((t) => t.id.equals(id))).write(
      const RemindersCompanion(isCompleted: Value(true)),
    );
  }

  /// Reschedules the reminder with [id] to [newTime] and ensures it is active.
  Future<int> snoozeReminder(int id, DateTime newTime) {
    return (update(reminders)..where((t) => t.id.equals(id))).write(
      RemindersCompanion(
        scheduledAt: Value(newTime),
        isCompleted: const Value(false),
      ),
    );
  }

  /// Deletes the reminder with [id]. Returns deleted row count.
  Future<int> deleteReminder(int id) {
    return (delete(reminders)..where((t) => t.id.equals(id))).go();
  }
}
