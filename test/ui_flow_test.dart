import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:dakghori/core/database/app_database.dart';
import 'package:dakghori/core/providers/core_providers.dart';
import 'package:dakghori/core/services/alarm_service.dart';
import 'package:dakghori/core/services/audio_service.dart';
import 'package:dakghori/core/theme/app_theme.dart';
import 'package:dakghori/features/parser/models/parsed_reminder.dart';
import 'package:dakghori/features/reminders/providers/reminders_providers.dart';
import 'package:dakghori/features/reminders/screens/alarm_ring_screen.dart';
import 'package:dakghori/features/reminders/screens/home_screen.dart';
import 'package:dakghori/features/settings/providers/settings_provider.dart';

class _FakeAlarmService extends AlarmService {
  _FakeAlarmService({required super.remindersDao});

  final List<Reminder> scheduledReminders = [];
  final List<int> cancelledIds = [];

  @override
  Future<void> initialize({
    DidReceiveNotificationResponseCallback? onNotificationResponse,
  }) async {}

  @override
  Future<bool> areNotificationsEnabled() async => true;

  @override
  Future<bool> requestNotificationPermission() async => true;

  @override
  Future<bool> canScheduleExactAlarms() async => true;

  @override
  Future<void> scheduleReminder(Reminder reminder, {DateTime? now}) async {
    scheduledReminders.add(reminder);
  }

  @override
  Future<void> cancelReminder(int id) async {
    cancelledIds.add(id);
  }

  @override
  Future<void> rescheduleAllPending() async {}
}

class _FakeAudioService implements AudioService {
  final List<String> playedTitles = [];
  final List<String> deletedPaths = [];
  int stopCount = 0;

  @override
  Future<String?> startRecording() async => null;

  @override
  Future<String?> stopRecording() async => null;

  @override
  Future<bool> isRecording() async => false;

  @override
  Future<void> deleteClip(String path) async {
    deletedPaths.add(path);
  }

  @override
  Future<void> playReminderAudio({
    String? audioFilePath,
    required String fallbackTitle,
  }) async {
    playedTitles.add(fallbackTitle);
  }

  @override
  Future<void> stopPlayback() async {
    stopCount++;
  }

  @override
  Future<void> dispose() async {}
}

void main() {
  final fixedNow = DateTime(2026, 6, 14, 9, 0);

  late AppDatabase db;
  late _FakeAlarmService fakeAlarms;
  late _FakeAudioService fakeAudio;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    fakeAlarms = _FakeAlarmService(remindersDao: db.remindersDao);
    fakeAudio = _FakeAudioService();
  });

  tearDown(() async {
    await db.close();
  });

  Future<void> unmountAndFlushTimers(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  }

  Widget buildTestApp(Widget home) {
    return ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        alarmServiceProvider.overrideWithValue(fakeAlarms),
        audioServiceProvider.overrideWithValue(fakeAudio),
        clockNowProvider.overrideWithValue(() => fixedNow),
        settingsStorageProvider.overrideWithValue(InMemorySettingsStorage()),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        home: home,
      ),
    );
  }

  testWidgets(
    '1. HomeScreen renders empty state and updates reactively on Drift insert',
    (tester) async {
      await tester.pumpWidget(buildTestApp(const HomeScreen()));
      await tester.pumpAndSettle();

      // Bilingual empty state with spoken examples
      expect(find.text('No reminders for today'), findsOneWidget);
      expect(find.text('"kal sokale gas bill dite hobe"'), findsOneWidget);

      // Insert a reminder scheduled for today -> UI updates reactively
      await db.remindersDao.insertReminder(
        RemindersCompanion.insert(
          title: 'Baba ke phone dibo',
          scheduledAt: DateTime(2026, 6, 14, 17, 30),
          category: const Value(ReminderCategory.calls),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('No reminders for today'), findsNothing);
      expect(find.text('Baba ke phone dibo'), findsOneWidget);
      expect(find.text('Today, 5:30 PM'), findsOneWidget);

      await unmountAndFlushTimers(tester);
    },
  );

  testWidgets(
    '2. Keyboard fallback parses "kal sokale gas bill dite hobe", shows ConfirmationToast, and auto-saves',
    (tester) async {
      await tester.pumpWidget(buildTestApp(const HomeScreen()));
      await tester.pumpAndSettle();

      // Open keyboard fallback sheet
      await tester.tap(find.byKey(const Key('home_keyboard_button')));
      await tester.pumpAndSettle();

      // Enter Banglish phrase and verify live preview
      await tester.enterText(
        find.byKey(const Key('quick_text_input')),
        'kal sokale gas bill dite hobe',
      );
      await tester.pump();

      expect(
        find.text('gas bill dite hobe • Tomorrow, 8:00 AM'),
        findsOneWidget,
      );

      // Tap Save -> opens ConfirmationToast with 3s countdown visible
      await tester.tap(find.byKey(const Key('quick_text_save_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('Reminder scheduled'), findsOneWidget);
      expect(find.text('gas bill dite hobe'), findsOneWidget);
      expect(find.text('Tomorrow, 8:00 AM'), findsOneWidget);

      // Complete the 3-second auto-save countdown
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();

      // Verify persisted in Drift and scheduled via AlarmService
      final upcoming = await db.remindersDao.getPendingReminders(
        after: fixedNow,
      );
      expect(upcoming, hasLength(1));
      expect(upcoming.single.title, 'gas bill dite hobe');
      expect(upcoming.single.scheduledAt, DateTime(2026, 6, 15, 8, 0));
      expect(upcoming.single.category, ReminderCategory.bills);
      expect(fakeAlarms.scheduledReminders, hasLength(1));
      expect(fakeAlarms.scheduledReminders.single.id, upcoming.single.id);

      await unmountAndFlushTimers(tester);
    },
  );

  testWidgets(
    '3. Keyboard fallback opens EditReminderSheet directly when no time is detected (needsAiFallback)',
    (tester) async {
      await tester.pumpWidget(buildTestApp(const HomeScreen()));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('home_keyboard_button')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('quick_text_input')),
        'gas bill dite hobe',
      );
      await tester.pump();

      await tester.tap(find.byKey(const Key('quick_text_save_button')));
      await tester.pumpAndSettle();

      // Skipped ConfirmationToast auto-save and opened EditReminderSheet directly
      expect(find.text('Pick a Time for Your Reminder'), findsOneWidget);
      expect(find.text('Save Reminder'), findsOneWidget);

      await unmountAndFlushTimers(tester);
    },
  );

  testWidgets(
    '4. AlarmRingScreen triggers Done action, stops audio, marks completed, and schedules next recurring instance',
    (tester) async {
      final id = await db.remindersDao.insertReminder(
        RemindersCompanion.insert(
          title: 'Oshudh khabo',
          scheduledAt: DateTime(2026, 6, 14, 9, 0),
          category: const Value(ReminderCategory.medicine),
          recurrenceRule: const Value(RecurrenceRuleStorage.daily),
          recurrenceInterval: const Value(1),
        ),
      );
      final reminder = (await db.remindersDao.getReminderById(id))!;

      await tester.pumpWidget(
        buildTestApp(AlarmRingScreen(reminder: reminder)),
      );
      await tester.pump();

      expect(find.text('Oshudh khabo'), findsOneWidget);
      expect(fakeAudio.playedTitles, ['Oshudh khabo']);

      await tester.tap(find.byKey(const Key('alarm_done_button')));
      await tester.pumpAndSettle();

      final completed = (await db.remindersDao.getReminderById(id))!;
      expect(completed.isCompleted, isTrue);
      expect(fakeAudio.stopCount, greaterThanOrEqualTo(1));
      expect(fakeAlarms.cancelledIds, contains(id));

      // Daily recurrence should automatically schedule tomorrow's occurrence
      final upcoming = await db.remindersDao.getPendingReminders(
        after: fixedNow,
      );
      expect(upcoming, hasLength(1));
      expect(upcoming.single.title, 'Oshudh khabo');
      expect(upcoming.single.scheduledAt, DateTime(2026, 6, 15, 9, 0));
      expect(fakeAlarms.scheduledReminders, hasLength(1));

      await unmountAndFlushTimers(tester);
    },
  );

  testWidgets(
    '5. AlarmRingScreen triggers +15 min Smart Snooze and displays Call button for calls category',
    (tester) async {
      var callTapped = false;
      final id = await db.remindersDao.insertReminder(
        RemindersCompanion.insert(
          title: 'Baba ke phone dibo',
          scheduledAt: DateTime(2026, 6, 14, 9, 0),
          category: const Value(ReminderCategory.calls),
        ),
      );
      final reminder = (await db.remindersDao.getReminderById(id))!;

      await tester.pumpWidget(
        buildTestApp(
          AlarmRingScreen(
            reminder: reminder,
            onCallTap: () => callTapped = true,
          ),
        ),
      );
      await tester.pump();

      // Verify 1-tap Call button appears for calls category
      expect(
        find.byKey(const Key('alarm_call_shortcut_button')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('alarm_call_shortcut_button')));
      await tester.pump();
      expect(callTapped, isTrue);

      // Tap +15 min Smart Snooze chip
      await tester.tap(find.byKey(const Key('snooze_15m_chip')));
      await tester.pumpAndSettle();

      final snoozed = (await db.remindersDao.getReminderById(id))!;
      expect(snoozed.isCompleted, isFalse);
      expect(snoozed.scheduledAt, DateTime(2026, 6, 14, 9, 15));
      expect(fakeAudio.stopCount, greaterThanOrEqualTo(1));
      expect(
        fakeAlarms.scheduledReminders.last.scheduledAt,
        DateTime(2026, 6, 14, 9, 15),
      );

      await unmountAndFlushTimers(tester);
    },
  );
}
