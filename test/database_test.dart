import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dakghori/core/database/app_database.dart';
import 'package:dakghori/core/database/reminders_dao.dart';
import 'package:dakghori/core/providers/core_providers.dart';
import 'package:dakghori/features/parser/models/parsed_reminder.dart';

void main() {
  late AppDatabase db;
  late RemindersDao dao;

  final fixedNow = DateTime(2026, 6, 14, 9, 0);

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    dao = db.remindersDao;
  });

  tearDown(() async {
    await db.close();
  });

  group('RemindersDao CRUD', () {
    test('inserts and retrieves a reminder with defaults and optional fields', () async {
      final id = await dao.insertReminder(
        RemindersCompanion.insert(
          title: 'Gas bill dite hobe',
          scheduledAt: DateTime(2026, 6, 14, 17, 30),
          category: const Value(ReminderCategory.bills),
          recurrenceRule: const Value(RecurrenceRuleStorage.monthly),
          recurrenceInterval: const Value(1),
          audioFilePath: const Value('/docs/voice_clips/clip_123.m4a'),
          nagMode: const Value(true),
        ),
      );

      final fetched = await dao.getReminderById(id);
      expect(fetched, isNotNull);
      expect(fetched!.id, id);
      expect(fetched.title, 'Gas bill dite hobe');
      expect(fetched.scheduledAt, DateTime(2026, 6, 14, 17, 30));
      expect(fetched.category, ReminderCategory.bills);
      expect(fetched.recurrenceRule, RecurrenceRuleStorage.monthly);
      expect(fetched.recurrenceInterval, 1);
      expect(fetched.audioFilePath, '/docs/voice_clips/clip_123.m4a');
      expect(fetched.nagMode, isTrue);
      expect(fetched.isCompleted, isFalse);
    });

    test('updates an existing reminder', () async {
      final id = await dao.insertReminder(
        RemindersCompanion.insert(
          title: 'Baba ke phone dibo',
          scheduledAt: DateTime(2026, 6, 14, 18, 0),
          category: const Value(ReminderCategory.calls),
        ),
      );

      final original = (await dao.getReminderById(id))!;
      final updated = await dao.updateReminder(
        original.copyWith(
          title: 'Baba ke phone kore gas bill jiggesh korbo',
          nagMode: true,
        ),
      );

      expect(updated, isTrue);
      final after = (await dao.getReminderById(id))!;
      expect(after.title, 'Baba ke phone kore gas bill jiggesh korbo');
      expect(after.nagMode, isTrue);
    });

    test('deletes a reminder by id', () async {
      final id = await dao.insertReminder(
        RemindersCompanion.insert(
          title: 'Alu peyaj kinbo',
          scheduledAt: DateTime(2026, 6, 14, 19, 0),
          category: const Value(ReminderCategory.bazar),
        ),
      );

      final deletedCount = await dao.deleteReminder(id);
      expect(deletedCount, 1);
      expect(await dao.getReminderById(id), isNull);
    });
  });

  group('Reactive streams, snooze & completion', () {
    test('watchTodayReminders emits only active today reminders sorted ascending', () async {
      // Yesterday (excluded)
      await dao.insertReminder(
        RemindersCompanion.insert(
          title: 'Yesterday task',
          scheduledAt: DateTime(2026, 6, 13, 22, 0),
        ),
      );
      // Today evening
      await dao.insertReminder(
        RemindersCompanion.insert(
          title: 'Evening medicine',
          scheduledAt: DateTime(2026, 6, 14, 21, 0),
          category: const Value(ReminderCategory.medicine),
        ),
      );
      // Today afternoon
      await dao.insertReminder(
        RemindersCompanion.insert(
          title: 'Afternoon call',
          scheduledAt: DateTime(2026, 6, 14, 14, 30),
          category: const Value(ReminderCategory.calls),
        ),
      );
      // Today already completed (excluded)
      await dao.insertReminder(
        RemindersCompanion.insert(
          title: 'Done morning task',
          scheduledAt: DateTime(2026, 6, 14, 8, 0),
          isCompleted: const Value(true),
        ),
      );
      // Tomorrow (excluded from today)
      await dao.insertReminder(
        RemindersCompanion.insert(
          title: 'Tomorrow gas bill',
          scheduledAt: DateTime(2026, 6, 15, 8, 0),
          category: const Value(ReminderCategory.bills),
        ),
      );

      final todayList = await dao.watchTodayReminders(now: fixedNow).first;
      expect(todayList.map((r) => r.title), ['Afternoon call', 'Evening medicine']);

      final upcomingList = await dao.watchUpcomingReminders(now: fixedNow).first;
      expect(upcomingList.map((r) => r.title), ['Tomorrow gas bill']);

      final completedList = await dao.watchCompletedReminders().first;
      expect(completedList.map((r) => r.title), ['Done morning task']);
    });

    test('markCompleted moves reminder out of today stream into completed stream', () async {
      final id = await dao.insertReminder(
        RemindersCompanion.insert(
          title: 'Oshudh khabo',
          scheduledAt: DateTime(2026, 6, 14, 13, 30),
          category: const Value(ReminderCategory.medicine),
        ),
      );

      expect(
        (await dao.watchTodayReminders(now: fixedNow).first).map((r) => r.id),
        [id],
      );

      final rows = await dao.markCompleted(id);
      expect(rows, 1);

      expect(await dao.watchTodayReminders(now: fixedNow).first, isEmpty);
      final completed = await dao.watchCompletedReminders().first;
      expect(completed.single.id, id);
      expect(completed.single.isCompleted, isTrue);
    });

    test('snoozeReminder updates scheduledAt, re-activates completed item, and moves streams', () async {
      final id = await dao.insertReminder(
        RemindersCompanion.insert(
          title: 'WiFi bill dite hobe',
          scheduledAt: DateTime(2026, 6, 14, 10, 0),
          category: const Value(ReminderCategory.bills),
        ),
      );

      // Snooze +15 min within today
      final snoozedToday = DateTime(2026, 6, 14, 10, 15);
      await dao.snoozeReminder(id, snoozedToday);
      final afterShortSnooze = (await dao.getReminderById(id))!;
      expect(afterShortSnooze.scheduledAt, snoozedToday);
      expect(afterShortSnooze.isCompleted, isFalse);

      // Snooze to tomorrow morning -> moves from today stream to upcoming stream
      final tomorrowMorning = DateTime(2026, 6, 15, 8, 0);
      await dao.snoozeReminder(id, tomorrowMorning);

      expect(await dao.watchTodayReminders(now: fixedNow).first, isEmpty);
      final upcoming = await dao.watchUpcomingReminders(now: fixedNow).first;
      expect(upcoming.single.id, id);
      expect(upcoming.single.scheduledAt, tomorrowMorning);
    });

    test('getPendingReminders returns only active future reminders for rescheduling', () async {
      await dao.insertReminder(
        RemindersCompanion.insert(
          title: 'Past uncompleted',
          scheduledAt: DateTime(2026, 6, 14, 8, 0),
        ),
      );
      await dao.insertReminder(
        RemindersCompanion.insert(
          title: 'Future completed',
          scheduledAt: DateTime(2026, 6, 14, 15, 0),
          isCompleted: const Value(true),
        ),
      );
      await dao.insertReminder(
        RemindersCompanion.insert(
          title: 'Future active 1',
          scheduledAt: DateTime(2026, 6, 14, 16, 30),
        ),
      );
      await dao.insertReminder(
        RemindersCompanion.insert(
          title: 'Future active 2',
          scheduledAt: DateTime(2026, 6, 15, 8, 0),
        ),
      );

      final pending = await dao.getPendingReminders(after: fixedNow);
      expect(pending.map((r) => r.title), ['Future active 1', 'Future active 2']);
    });

    test('Riverpod providers wire databaseProvider -> remindersDaoProvider cleanly', () async {
      final container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
        ],
      );
      addTearDown(container.dispose);

      final providedDao = container.read(remindersDaoProvider);
      final id = await providedDao.insertReminder(
        RemindersCompanion.insert(
          title: 'Provider smoke test',
          scheduledAt: DateTime(2026, 6, 14, 12, 0),
        ),
      );

      expect((await providedDao.getReminderById(id))?.title, 'Provider smoke test');
    });
  });
}
