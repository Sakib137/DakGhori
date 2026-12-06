import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import '../../features/parser/models/parsed_reminder.dart';
import 'reminders_dao.dart';

part 'app_database.g.dart';

/// Canonical string constants stored in [Reminders.recurrenceRule].
abstract final class RecurrenceRuleStorage {
  static const String none = 'none';
  static const String daily = 'daily';
  static const String weekly = 'weekly';
  static const String monthly = 'monthly';
  static const String intervalDays = 'interval_days';

  /// Converts a parser [RecurrenceRule] into its stored string key.
  static String fromRule(RecurrenceRule? rule) {
    if (rule == null) return none;
    return switch (rule.frequency) {
      RecurrenceFrequency.daily => daily,
      RecurrenceFrequency.weekly => weekly,
      RecurrenceFrequency.monthly => monthly,
      RecurrenceFrequency.intervalDays => intervalDays,
    };
  }
}

/// Drift table definition for persisted DakGhori reminders.
@DataClassName('Reminder')
class Reminders extends Table {
  IntColumn get id => integer().autoIncrement()();

  TextColumn get title => text()();

  DateTimeColumn get scheduledAt => dateTime()();

  TextColumn get category => textEnum<ReminderCategory>().withDefault(
    Constant(ReminderCategory.general.name),
  )();

  /// Nullable recurrence key: `none`, `daily`, `weekly`, `monthly`, or `interval_days`.
  TextColumn get recurrenceRule => text().nullable()();

  IntColumn get recurrenceInterval => integer().withDefault(const Constant(1))();

  /// Local path to the user's recorded `.m4a` voice clip, if any.
  TextColumn get audioFilePath => text().nullable()();

  BoolColumn get nagMode => boolean().withDefault(const Constant(false))();

  BoolColumn get isCompleted => boolean().withDefault(const Constant(false))();

  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

/// Local SQLite database backed by Drift.
///
/// Pass a custom [QueryExecutor] (such as `NativeDatabase.memory()`) in tests.
@DriftDatabase(tables: [Reminders], daos: [RemindersDao])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
    : super(executor ?? _openConnection());

  @override
  int get schemaVersion => 1;

  static QueryExecutor _openConnection() {
    return driftDatabase(name: 'dakghori_db');
  }
}
