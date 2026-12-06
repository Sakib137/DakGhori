import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../database/app_database.dart';
import '../database/reminders_dao.dart';

/// Top-level background callback for notification action buttons (`Done` and
/// `Snooze +15m`) when the app is terminated or in the background.
@pragma('vm:entry-point')
Future<void> onBackgroundNotificationAction(
  NotificationResponse response,
) async {
  final id = int.tryParse(response.payload ?? '');
  if (id == null) return;

  final db = AppDatabase();
  try {
    final dao = db.remindersDao;
    final alarmService = AlarmService(remindersDao: dao);
    await alarmService.initialize();

    if (response.actionId == AlarmService.actionDone) {
      await dao.markCompleted(id);
      await alarmService.cancelReminder(id);
    } else if (response.actionId == AlarmService.actionSnooze15m) {
      final newTime = DateTime.now().add(const Duration(minutes: 15));
      await dao.snoozeReminder(id, newTime);
      final updated = await dao.getReminderById(id);
      if (updated != null) {
        await alarmService.scheduleReminder(updated);
      }
    }
  } finally {
    await db.close();
  }
}

/// Manages reliable offline exact alarms, Nag Mode follow-up retries, and
/// notification channels for DakGhori.
class AlarmService {
  AlarmService({
    required this.remindersDao,
    FlutterLocalNotificationsPlugin? plugin,
  }) : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static const String alarmChannelId = 'dakghori_alarms';
  static const String alarmChannelName = 'DakGhori Alarms';
  static const String alarmChannelDescription =
      'High-priority voice and TTS reminder alarms from DakGhori.';
  static const String actionDone = 'dakghori_action_done';
  static const String actionSnooze15m = 'dakghori_action_snooze_15m';
  static const String defaultTimezone = 'Asia/Dhaka';

  /// Nag Mode re-rings every 5 minutes up to 6 retries until marked Done or
  /// snoozed.
  static const int maxNagRetries = 6;
  static const Duration nagRetryInterval = Duration(minutes: 5);
  static const int _nagIdBaseOffset = 100000;
  static const int _nagIdStride = 10;

  /// Deterministic notification ID for a Nag Mode follow-up retry (`1..6`).
  static int nagNotificationId(int reminderId, int retryIndex) =>
      _nagIdBaseOffset + (reminderId * _nagIdStride) + retryIndex;

  final RemindersDao remindersDao;
  final FlutterLocalNotificationsPlugin _plugin;

  bool _initialized = false;

  /// Initializes timezone data, local timezone (`flutter_timezone` with
  /// `Asia/Dhaka` fallback), notification plugin, and the high-importance
  /// Android alarm channel.
  Future<void> initialize({
    DidReceiveNotificationResponseCallback? onNotificationResponse,
  }) async {
    if (_initialized) return;

    await _configureLocalTimezone();

    const androidSettings = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );
    const darwinSettings = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );

    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: darwinSettings,
    );

    await _plugin.initialize(
      settings: initSettings,
      onDidReceiveNotificationResponse:
          onNotificationResponse ?? _handleForegroundAction,
      onDidReceiveBackgroundNotificationResponse:
          onBackgroundNotificationAction,
    );

    final androidPlugin = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (androidPlugin != null) {
      await androidPlugin.createNotificationChannel(
        const AndroidNotificationChannel(
          alarmChannelId,
          alarmChannelName,
          description: alarmChannelDescription,
          importance: Importance.max,
          playSound: true,
          enableVibration: true,
          audioAttributesUsage: AudioAttributesUsage.alarm,
        ),
      );
    }

    _initialized = true;
  }

  /// Requests Android 13+ `POST_NOTIFICATIONS` permission at runtime.
  Future<bool> requestNotificationPermission() async {
    final androidPlugin = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (androidPlugin == null) return true;
    return await androidPlugin.requestNotificationsPermission() ?? false;
  }

  /// Requests Android 13+/14+ `SCHEDULE_EXACT_ALARM` special access via system
  /// settings (Play Store compliant for reminder apps).
  Future<bool> requestExactAlarmPermission() async {
    final androidPlugin = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (androidPlugin == null) return true;
    return await androidPlugin.requestExactAlarmsPermission() ?? false;
  }

  /// Returns whether exact alarms are currently permitted on Android.
  Future<bool> canScheduleExactAlarms() async {
    final androidPlugin = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (androidPlugin == null) return true;
    return await androidPlugin.canScheduleExactNotifications() ?? false;
  }

  /// Schedules an alarm notification for [reminder] using
  /// [AndroidScheduleMode.exactAllowWhileIdle] when exact alarm access is
  /// granted, gracefully falling back to
  /// [AndroidScheduleMode.inexactAllowWhileIdle] if denied on Android 14+.
  ///
  /// When `reminder.nagMode == true`, also schedules up to [maxNagRetries]
  /// follow-up exact alarms every 5 minutes until cancelled on Done/Snooze.
  Future<void> scheduleReminder(Reminder reminder, {DateTime? now}) async {
    if (!_initialized) {
      await initialize();
    }

    if (reminder.isCompleted) return;

    // Clear any stale Nag Mode retries before scheduling fresh ones.
    await cancelNagRetries(reminder.id);

    final scheduledTz = tz.TZDateTime.from(reminder.scheduledAt, tz.local);
    final nowTz = now != null
        ? tz.TZDateTime.from(now, tz.local)
        : tz.TZDateTime.now(tz.local);
    final matchComponents = _mapRecurrence(reminder.recurrenceRule);

    if (matchComponents == null && !scheduledTz.isAfter(nowTz)) {
      return;
    }

    final exactAllowed = await canScheduleExactAlarms();
    final scheduleMode = exactAllowed
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;

    final details = _buildNotificationDetails();

    await scheduleNotificationPlatform(
      id: reminder.id,
      title: 'DakGhori',
      body: reminder.title,
      scheduledDate: scheduledTz,
      notificationDetails: details,
      androidScheduleMode: scheduleMode,
      payload: reminder.id.toString(),
      matchDateTimeComponents: matchComponents,
    );

    if (reminder.nagMode) {
      for (var i = 1; i <= maxNagRetries; i++) {
        final retryTime = reminder.scheduledAt.add(nagRetryInterval * i);
        final retryTz = tz.TZDateTime.from(retryTime, tz.local);
        if (!retryTz.isAfter(nowTz)) continue;

        await scheduleNotificationPlatform(
          id: nagNotificationId(reminder.id, i),
          title: 'DakGhori • Reminder',
          body: reminder.title,
          scheduledDate: retryTz,
          notificationDetails: details,
          androidScheduleMode: scheduleMode,
          payload: reminder.id.toString(),
          matchDateTimeComponents: null,
        );
      }
    }
  }

  /// Low-level platform scheduling hook (overridable in unit tests).
  @protected
  Future<void> scheduleNotificationPlatform({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime scheduledDate,
    required NotificationDetails notificationDetails,
    required AndroidScheduleMode androidScheduleMode,
    required String payload,
    required DateTimeComponents? matchDateTimeComponents,
  }) {
    return _plugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      scheduledDate: scheduledDate,
      notificationDetails: notificationDetails,
      androidScheduleMode: androidScheduleMode,
      payload: payload,
      matchDateTimeComponents: matchDateTimeComponents,
    );
  }

  /// Low-level platform cancel hook (overridable in unit tests).
  @protected
  Future<void> cancelNotificationPlatform(int id) {
    return _plugin.cancel(id: id);
  }

  /// Returns the reminder ID if the app was cold-launched by tapping or
  /// triggering a DakGhori alarm notification, or `null` otherwise.
  Future<int?> getLaunchReminderId() async {
    final details = await _plugin.getNotificationAppLaunchDetails();
    if (details == null || !details.didNotificationLaunchApp) {
      return null;
    }
    return int.tryParse(details.notificationResponse?.payload ?? '');
  }

  /// Cancels the primary alarm notification AND all pending Nag Mode retries
  /// for the reminder with [id].
  Future<void> cancelReminder(int id) async {
    await cancelNotificationPlatform(id);
    await cancelNagRetries(id);
  }

  /// Cancels all 6 pending Nag Mode follow-up alarms for [reminderId].
  Future<void> cancelNagRetries(int reminderId) async {
    for (var i = 1; i <= maxNagRetries; i++) {
      await cancelNotificationPlatform(nagNotificationId(reminderId, i));
    }
  }

  /// Reloads all pending uncompleted reminders from Drift and reschedules them.
  /// Intended for app launch and post-reboot recovery.
  Future<void> rescheduleAllPending() async {
    if (!_initialized) {
      await initialize();
    }

    final pending = await remindersDao.getPendingReminders(
      after: DateTime.now(),
    );
    for (final reminder in pending) {
      await scheduleReminder(reminder);
    }
  }

  NotificationDetails _buildNotificationDetails() {
    return NotificationDetails(
      android: AndroidNotificationDetails(
        alarmChannelId,
        alarmChannelName,
        channelDescription: alarmChannelDescription,
        importance: Importance.max,
        priority: Priority.max,
        category: AndroidNotificationCategory.alarm,
        fullScreenIntent: true,
        visibility: NotificationVisibility.public,
        audioAttributesUsage: AudioAttributesUsage.alarm,
        autoCancel: false,
        actions: const [
          AndroidNotificationAction(
            actionDone,
            'Done',
            showsUserInterface: false,
            cancelNotification: true,
          ),
          AndroidNotificationAction(
            actionSnooze15m,
            'Snooze +15m',
            showsUserInterface: false,
            cancelNotification: true,
          ),
        ],
      ),
      iOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentSound: true,
        interruptionLevel: InterruptionLevel.timeSensitive,
      ),
    );
  }

  Future<void> _configureLocalTimezone() async {
    tz_data.initializeTimeZones();
    try {
      final timezoneInfo = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(timezoneInfo.identifier));
    } catch (e) {
      debugPrint(
        'AlarmService: falling back to $defaultTimezone timezone ($e)',
      );
      tz.setLocalLocation(tz.getLocation(defaultTimezone));
    }
  }

  Future<void> _handleForegroundAction(NotificationResponse response) async {
    final id = int.tryParse(response.payload ?? '');
    if (id == null) return;

    if (response.actionId == actionDone) {
      await remindersDao.markCompleted(id);
      await cancelReminder(id);
    } else if (response.actionId == actionSnooze15m) {
      final newTime = DateTime.now().add(const Duration(minutes: 15));
      await remindersDao.snoozeReminder(id, newTime);
      final updated = await remindersDao.getReminderById(id);
      if (updated != null) {
        await scheduleReminder(updated);
      }
    }
  }

  DateTimeComponents? _mapRecurrence(String? rule) {
    return switch (rule) {
      RecurrenceRuleStorage.daily => DateTimeComponents.time,
      RecurrenceRuleStorage.weekly => DateTimeComponents.dayOfWeekAndTime,
      RecurrenceRuleStorage.monthly => DateTimeComponents.dayOfMonthAndTime,
      _ => null,
    };
  }
}
