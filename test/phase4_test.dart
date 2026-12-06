import 'dart:convert';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import 'package:dakghori/core/database/app_database.dart';
import 'package:dakghori/core/services/ai_fallback_service.dart';
import 'package:dakghori/core/services/alarm_service.dart';
import 'package:dakghori/core/services/audio_service.dart';
import 'package:dakghori/core/services/stt_service.dart';
import 'package:dakghori/core/theme/app_strings.dart';
import 'package:dakghori/features/parser/banglish_parser.dart';
import 'package:dakghori/features/parser/models/parsed_reminder.dart';
import 'package:dakghori/features/parser/models/time_anchor_config.dart';
import 'package:dakghori/features/reminders/providers/reminders_providers.dart';
import 'package:dakghori/features/reminders/utils/reminder_ui_helpers.dart';
import 'package:dakghori/features/settings/models/bangladesh_district.dart';
import 'package:dakghori/features/settings/providers/settings_provider.dart';
import 'package:dakghori/features/widget_launch/widget_sync_service.dart';

class _ScheduledCall {
  const _ScheduledCall({
    required this.id,
    required this.scheduledDate,
    required this.payload,
  });

  final int id;
  final tz.TZDateTime scheduledDate;
  final String payload;
}

/// Runs the REAL [AlarmService.scheduleReminder] / [AlarmService.cancelReminder]
/// Nag Mode logic while capturing low-level notification calls in memory.
class _RecordingAlarmService extends AlarmService {
  _RecordingAlarmService({required super.remindersDao});

  final List<_ScheduledCall> scheduled = [];
  final List<int> cancelled = [];

  @override
  Future<void> initialize({
    DidReceiveNotificationResponseCallback? onNotificationResponse,
  }) async {
    tz_data.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation(AlarmService.defaultTimezone));
  }

  @override
  Future<bool> canScheduleExactAlarms() async => true;

  @override
  Future<void> scheduleNotificationPlatform({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime scheduledDate,
    required NotificationDetails notificationDetails,
    required AndroidScheduleMode androidScheduleMode,
    required String payload,
    required DateTimeComponents? matchDateTimeComponents,
  }) async {
    scheduled.add(
      _ScheduledCall(id: id, scheduledDate: scheduledDate, payload: payload),
    );
  }

  @override
  Future<void> cancelNotificationPlatform(int id) async {
    cancelled.add(id);
  }
}

class _NoOpAudioService implements AudioService {
  @override
  Future<String?> startRecording() async => null;

  @override
  Future<String?> stopRecording() async => null;

  @override
  Future<bool> isRecording() async => false;

  @override
  Future<void> deleteClip(String path) async {}

  @override
  Future<void> playReminderAudio({
    String? audioFilePath,
    required String fallbackTitle,
  }) async {}

  @override
  Future<void> stopPlayback() async {}

  @override
  Future<void> dispose() async {}
}

void main() {
  final fixedNow = DateTime(2026, 6, 14, 9, 0);

  group('1. Custom TimeAnchorConfig & Offline Adhan Prayer-Time Anchors', () {
    test('persists custom time anchors and resolves BanglishParser accurately', () async {
      final storage = InMemorySettingsStorage();
      final notifier = SettingsNotifier(storage, autoLoad: false);

      await notifier.setTimeAnchor(
        TimeOfDayAnchor.sokal,
        const ClockTime(6, 45),
      );
      await notifier.setTimeAnchor(
        TimeOfDayAnchor.raat,
        const ClockTime(22, 15),
      );
      await notifier.setLanguage(AppLanguage.bn);

      // Reload into a fresh notifier to confirm persistence round-trip.
      final reloaded = SettingsNotifier(storage, autoLoad: false);
      await reloaded.load();

      expect(reloaded.state.language, AppLanguage.bn);
      expect(reloaded.state.timeAnchors.sokal, const ClockTime(6, 45));
      expect(reloaded.state.timeAnchors.raat, const ClockTime(22, 15));

      const parser = BanglishParser();
      final morning = parser
          .parse(
            'kal sokale gas bill dite hobe',
            now: fixedNow,
            anchors: reloaded.state.timeAnchors,
          )
          .single;
      final night = parser
          .parse(
            'aaj rate oshudh khabo',
            now: fixedNow,
            anchors: reloaded.state.timeAnchors,
          )
          .single;

      expect(morning.scheduledAt, DateTime(2026, 6, 15, 6, 45));
      expect(night.scheduledAt, DateTime(2026, 6, 14, 22, 15));
    });

    test('computes offline adhan prayer times per Bangladesh district and resolves prayer anchors', () {
      final dhaka = BangladeshDistricts.byId('dhaka');
      final sylhet = BangladeshDistricts.byId('sylhet');

      final dhakaPrayers = dhaka.prayerTimesFor(fixedNow);
      final sylhetPrayers = sylhet.prayerTimesFor(fixedNow);

      // Verify realistic chronological prayer ordering in Dhaka (June, UTC+6).
      expect(dhakaPrayers.fajr.hour, inInclusiveRange(3, 5));
      expect(dhakaPrayers.dhuhr.hour, inInclusiveRange(11, 13));
      expect(dhakaPrayers.asr.hour, inInclusiveRange(15, 18));
      expect(dhakaPrayers.maghrib.hour, inInclusiveRange(18, 19));
      expect(dhakaPrayers.isha.hour, inInclusiveRange(19, 21));

      // Sylhet is east of Dhaka, so Maghrib arrives earlier there.
      final dhakaMaghribMin =
          dhakaPrayers.maghrib.hour * 60 + dhakaPrayers.maghrib.minute;
      final sylhetMaghribMin =
          sylhetPrayers.maghrib.hour * 60 + sylhetPrayers.maghrib.minute;
      expect(sylhetMaghribMin, lessThan(dhakaMaghribMin));

      // Resolve "Maghrib er por" using Dhaka's offline adhan prayer config.
      const parser = BanglishParser();
      final result = parser
          .parse(
            'Maghrib er por baba ke phone dibo',
            now: fixedNow,
            prayerTimes: dhakaPrayers,
          )
          .single;

      final expectedClock = dhakaPrayers.maghrib.addMinutes(
        dhakaPrayers.defaultAfterOffsetMinutes,
      );
      expect(result.scheduledAt, expectedClock.onDate(fixedNow));
      expect(result.category, ReminderCategory.calls);
      expect(result.needsAiFallback, isFalse);
    });
  });

  group('2. Nag Mode Persistent Retry Scheduling & Cancellation', () {
    late AppDatabase db;
    late _RecordingAlarmService alarmService;
    late ReminderActions actions;

    setUp(() async {
      db = AppDatabase(NativeDatabase.memory());
      alarmService = _RecordingAlarmService(remindersDao: db.remindersDao);
      await alarmService.initialize();
      actions = ReminderActions(
        dao: db.remindersDao,
        alarmService: alarmService,
        audioService: _NoOpAudioService(),
        nowProvider: () => fixedNow,
      );
    });

    tearDown(() async {
      await db.close();
    });

    test('schedules 1 primary alarm + 6 Nag Mode follow-up retries every 5 minutes', () async {
      final id = await db.remindersDao.insertReminder(
        RemindersCompanion.insert(
          title: 'Urgent medicine',
          scheduledAt: DateTime(2026, 6, 14, 14, 0),
          category: const Value(ReminderCategory.medicine),
          nagMode: const Value(true),
        ),
      );
      final reminder = (await db.remindersDao.getReminderById(id))!;

      await alarmService.scheduleReminder(reminder, now: fixedNow);

      // 1 primary alarm + 6 nag retries = 7 scheduled notifications.
      expect(alarmService.scheduled, hasLength(7));
      expect(alarmService.scheduled.first.id, id);
      expect(alarmService.scheduled.first.payload, '$id');

      for (var i = 1; i <= AlarmService.maxNagRetries; i++) {
        final call = alarmService.scheduled[i];
        expect(call.id, AlarmService.nagNotificationId(id, i));
        expect(call.payload, '$id');
        expect(
          call.scheduledDate.difference(alarmService.scheduled.first.scheduledDate),
          Duration(minutes: 5 * i),
        );
      }
    });

    test('schedules only 1 alarm when nagMode is false', () async {
      final id = await db.remindersDao.insertReminder(
        RemindersCompanion.insert(
          title: 'Normal reminder',
          scheduledAt: DateTime(2026, 6, 14, 15, 0),
          nagMode: const Value(false),
        ),
      );
      final reminder = (await db.remindersDao.getReminderById(id))!;

      await alarmService.scheduleReminder(reminder, now: fixedNow);

      expect(alarmService.scheduled, hasLength(1));
      expect(alarmService.scheduled.single.id, id);
    });

    test('cancels primary alarm AND all 6 Nag Mode retries immediately on Done', () async {
      final id = await db.remindersDao.insertReminder(
        RemindersCompanion.insert(
          title: 'Pay electricity bill',
          scheduledAt: DateTime(2026, 6, 14, 16, 0),
          category: const Value(ReminderCategory.bills),
          nagMode: const Value(true),
        ),
      );
      final reminder = (await db.remindersDao.getReminderById(id))!;

      await alarmService.scheduleReminder(reminder, now: fixedNow);
      alarmService.cancelled.clear();

      await actions.completeReminder(reminder);

      expect(alarmService.cancelled, contains(id));
      for (var i = 1; i <= AlarmService.maxNagRetries; i++) {
        expect(
          alarmService.cancelled,
          contains(AlarmService.nagNotificationId(id, i)),
        );
      }

      final completed = (await db.remindersDao.getReminderById(id))!;
      expect(completed.isCompleted, isTrue);
    });
  });

  group('3. Optional AI Fallback JSON Parsing (Mocked HTTP)', () {
    test('parses valid Gemini Flash-Lite JSON response with multiple tasks', () async {
      final mockResponse = jsonEncode({
        'candidates': [
          {
            'content': {
              'parts': [
                {
                  'text': '''```json
{
  "tasks": [
    {
      "title": "Gas bill dite hobe",
      "iso_datetime": "2026-06-15T09:00:00",
      "recurrence": "monthly",
      "category": "bills"
    },
    {
      "title": "Baba ke phone dibo",
      "iso_datetime": "2026-06-15T18:30:00",
      "recurrence": "none",
      "category": "calls"
    }
  ]
}
```''',
                },
              ],
            },
          },
        ],
      });

      final client = MockClient((request) async {
        expect(request.headers['x-goog-api-key'], 'test-api-key');
        return http.Response(mockResponse, 200);
      });

      final service = AiFallbackService(client: client);
      final results = await service.parseWithAi(
        input: 'gas bill ar baba ke phone',
        now: fixedNow,
        apiKey: 'test-api-key',
      );

      expect(results, isNotNull);
      expect(results, hasLength(2));

      expect(results![0].title, 'Gas bill dite hobe');
      expect(results[0].scheduledAt, DateTime(2026, 6, 15, 9, 0));
      expect(results[0].category, ReminderCategory.bills);
      expect(results[0].recurrence, const RecurrenceRule.monthly(dayOfMonth: 15));
      expect(results[0].needsAiFallback, isFalse);

      expect(results[1].title, 'Baba ke phone dibo');
      expect(results[1].scheduledAt, DateTime(2026, 6, 15, 18, 30));
      expect(results[1].category, ReminderCategory.calls);
      expect(results[1].recurrence, isNull);
    });

    test('falls back cleanly (returns null) on HTTP error, timeout, or empty key', () async {
      // HTTP 500 error
      final errorService = AiFallbackService(
        client: MockClient((_) async => http.Response('Server error', 500)),
      );
      expect(
        await errorService.parseWithAi(
          input: 'passport renew',
          now: fixedNow,
          apiKey: 'key',
        ),
        isNull,
      );

      // Timeout
      final slowService = AiFallbackService(
        client: MockClient((_) async {
          await Future<void>.delayed(const Duration(milliseconds: 200));
          return http.Response('{}', 200);
        }),
      );
      expect(
        await slowService.parseWithAi(
          input: 'passport renew',
          now: fixedNow,
          apiKey: 'key',
          timeout: const Duration(milliseconds: 30),
        ),
        isNull,
      );

      // Empty API key skips network completely
      var called = false;
      final noKeyService = AiFallbackService(
        client: MockClient((_) async {
          called = true;
          return http.Response('{}', 200);
        }),
      );
      expect(
        await noKeyService.parseWithAi(
          input: 'passport renew',
          now: fixedNow,
          apiKey: '   ',
        ),
        isNull,
      );
      expect(called, isFalse);
    });
  });

  group('4. Widget URI & Share Formatting', () {
    test('recognizes dakghori://voice_capture launch URI and formats share card', () {
      expect(
        WidgetSyncService.isVoiceCaptureUri(
          Uri.parse('dakghori://voice_capture'),
        ),
        isTrue,
      );
      expect(
        WidgetSyncService.isVoiceCaptureUri(Uri.parse('https://example.com')),
        isFalse,
      );

      final reminder = Reminder(
        id: 1,
        title: 'Gas bill dite hobe',
        scheduledAt: DateTime(2026, 6, 15, 8, 0),
        category: ReminderCategory.bills,
        recurrenceRule: null,
        recurrenceInterval: 1,
        audioFilePath: null,
        nagMode: false,
        isCompleted: false,
        createdAt: fixedNow,
      );

      final shareBn = ReminderUiHelpers.formatShareText(
        reminder,
        strings: const AppStrings(AppLanguage.bn),
        now: fixedNow,
      );
      expect(shareBn, contains('ডাকঘড়ি রিমাইন্ডার'));
      expect(shareBn, contains('Gas bill dite hobe'));
      expect(shareBn, contains('Tomorrow, 8:00 AM'));
    });

    test('disables concurrent AudioRecorder on Android to prevent error_speech_timeout', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      try {
        expect(SttService.supportsConcurrentRecording, isFalse);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }

      expect(
        SttService.formatErrorMessage('error_speech_timeout'),
        contains('No speech heard'),
      );
      expect(
        SttService.formatErrorMessage('error_network'),
        contains('internet'),
      );
    });
  });
}
