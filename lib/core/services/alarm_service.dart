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

  /// Fresh v2 channel with `Importance.max` and standard notification audio
  /// attributes so heads-up banners, sound, and vibration work reliably across
  /// Honor, Xiaomi, Samsung, Vivo, Realme, and Pixel devices.
  static const String alarmChannelId = 'dakghori_alarms_v2';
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

    const androidSettings = AndroidInitializationSettings('ic_stat_dakghori');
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
          enableLights: true,
          showBadge: true,
        ),
      );
    }

    _initialized = true;
  }

  /// Returns whether notifications are currently enabled at the OS level.
  Future<bool> areNotificationsEnabled() async {
    final androidPlugin = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (androidPlugin == null) return true;
    return await androidPlugin.areNotificationsEnabled() ?? false;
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

  /// Opens the OS notification settings page for DakGhori.
  Future<void> openNotificationSettings() async {
    try {
      await _plugin.openAppNotificationSettings();
    } catch (e) {
      debugPrint('AlarmService: failed opening notification settings ($e)');
    }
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

  /// Fires an immediate heads-up test notification so the user can verify
  /// sound, banner, and permissions in 1 tap.
  ///
  /// Returns `null` on success, or an actionable error message if notifications
  /// are disabled or failed.
  Future<String?> showTestNotification() async {
    try {
      if (!_initialized) {
        await initialize();
      }
      var enabled = await areNotificationsEnabled();
      if (!enabled) {
        await requestNotificationPermission();
        enabled = await areNotificationsEnabled();
      }
      if (!enabled) {
        return 'Notifications are blocked in Android Settings. Tap "Open Settings" to allow DakGhori.';
      }

      await _plugin.show(
        id: 999999,
        title: 'DakGhori • ডাকঘড়ি',
        body: 'Notifications are working! ঠিক সময়ে ডাকবে।',
        notificationDetails: _buildNotificationDetails(
          fullScreenIntent: false,
          autoCancel: true,
          includeActions: false,
        ),
      );
      return null;
    } catch (e) {
      debugPrint('AlarmService: showTestNotification failed ($e)');
      return 'Failed to send notification: $e';
    }
  }

  /// Schedules a real test alarm 10 seconds from now to verify `AlarmManager`
  /// and `ScheduledNotificationReceiver` delivery end-to-end.
  ///
  /// Returns `null` on success, or an error message if scheduling failed.
  Future<String?> scheduleTestAlarmIn10Seconds() async {
    try {
      if (!_initialized) {
        await initialize();
      }
      var enabled = await areNotificationsEnabled();
      if (!enabled) {
        await requestNotificationPermission();
        enabled = await areNotificationsEnabled();
      }
      if (!enabled) {
        return 'Notifications are blocked in Android Settings.';
      }

      final target = tz.TZDateTime.now(
        tz.local,
      ).add(const Duration(seconds: 10));
      final details = _buildNotificationDetails(
        fullScreenIntent: true,
        autoCancel: true,
        includeActions: false,
      );

      await _scheduleWithSafeFallback(
        id: 999998,
        title: 'DakGhori Test Alarm • ডাকঘড়ি',
        body: '10-second scheduled alarm fired right on time!',
        scheduledDate: target,
        notificationDetails: details,
        payload: '',
        matchDateTimeComponents: null,
      );
      return null;
    } catch (e) {
      debugPrint('AlarmService: scheduleTestAlarmIn10Seconds failed ($e)');
      return 'Failed to schedule test alarm: $e';
    }
  }

  /// Schedules an alarm notification for [reminder] using Android's Doze-proof
  /// `alarmClock` mode when exact alarms are permitted, with safe fallback to
  /// `exactAllowWhileIdle` and `inexactAllowWhileIdle`.
  ///
  /// When `reminder.nagMode == true`, also schedules up to [maxNagRetries]
  /// follow-up alarms every 5 minutes until cancelled on Done/Snooze.
  Future<void> scheduleReminder(Reminder reminder, {DateTime? now}) async {
    if (!_initialized) {
      await initialize();
    }

    if (reminder.isCompleted) return;

    // Clear any stale Nag Mode retries before scheduling fresh ones.
    await cancelNagRetries(reminder.id);

    var scheduledTz = tz.TZDateTime.from(reminder.scheduledAt, tz.local);
    final nowTz = now != null
        ? tz.TZDateTime.from(now, tz.local)
        : tz.TZDateTime.now(tz.local);
    final matchComponents = _mapRecurrence(reminder.recurrenceRule);

    if (matchComponents == null && !scheduledTz.isAfter(nowTz)) {
      // Grace window: if the reminder just slipped a few seconds behind during
      // the 3-second confirmation countdown, fire it in 2 seconds rather than
      // silently dropping it.
      if (nowTz.difference(scheduledTz) <= const Duration(seconds: 15)) {
        scheduledTz = nowTz.add(const Duration(seconds: 2));
      } else {
        return;
      }
    }

    final details = _buildNotificationDetails();

    await _scheduleWithSafeFallback(
      id: reminder.id,
      title: 'DakGhori',
      body: reminder.title,
      scheduledDate: scheduledTz,
      notificationDetails: details,
      payload: reminder.id.toString(),
      matchDateTimeComponents: matchComponents,
    );

    if (reminder.nagMode) {
      for (var i = 1; i <= maxNagRetries; i++) {
        final retryTime = reminder.scheduledAt.add(nagRetryInterval * i);
        final retryTz = tz.TZDateTime.from(retryTime, tz.local);
        if (!retryTz.isAfter(nowTz)) continue;

        await _scheduleWithSafeFallback(
          id: nagNotificationId(reminder.id, i),
          title: 'DakGhori • Reminder',
          body: reminder.title,
          scheduledDate: retryTz,
          notificationDetails: details,
          payload: reminder.id.toString(),
          matchDateTimeComponents: null,
        );
      }
    }
  }

  Future<void> _scheduleWithSafeFallback({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime scheduledDate,
    required NotificationDetails notificationDetails,
    required String payload,
    required DateTimeComponents? matchDateTimeComponents,
  }) async {
    final exactAllowed = await canScheduleExactAlarms();
    final preferredModes = exactAllowed
        ? const [
            AndroidScheduleMode.alarmClock,
            AndroidScheduleMode.exactAllowWhileIdle,
            AndroidScheduleMode.inexactAllowWhileIdle,
          ]
        : const [AndroidScheduleMode.inexactAllowWhileIdle];

    Object? lastError;
    for (final mode in preferredModes) {
      try {
        await scheduleNotificationPlatform(
          id: id,
          title: title,
          body: body,
          scheduledDate: scheduledDate,
          notificationDetails: notificationDetails,
          androidScheduleMode: mode,
          payload: payload,
          matchDateTimeComponents: matchDateTimeComponents,
        );
        return;
      } catch (e) {
        lastError = e;
        debugPrint(
          'AlarmService: schedule mode $mode failed for id=$id ($e), trying fallback',
        );
      }
    }

    if (lastError != null) {
      debugPrint('AlarmService: all schedule modes failed for id=$id ($lastError)');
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

  NotificationDetails _buildNotificationDetails({
    bool fullScreenIntent = true,
    bool autoCancel = false,
    bool includeActions = true,
  }) {
    return NotificationDetails(
      android: AndroidNotificationDetails(
        alarmChannelId,
        alarmChannelName,
        channelDescription: alarmChannelDescription,
        icon: 'ic_stat_dakghori',
        importance: Importance.max,
        priority: Priority.max,
        ticker: 'DakGhori Reminder',
        category: AndroidNotificationCategory.alarm,
        fullScreenIntent: fullScreenIntent,
        visibility: NotificationVisibility.public,
        playSound: true,
        enableVibration: true,
        enableLights: true,
        autoCancel: autoCancel,
        actions: includeActions
            ? const [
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
              ]
            : null,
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
