import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_widget/home_widget.dart';
import 'package:material_ui/material_ui.dart';

import 'core/navigation/app_navigator.dart';
import 'core/providers/core_providers.dart';
import 'core/services/alarm_service.dart';
import 'core/theme/app_theme.dart';
import 'features/reminders/providers/reminders_providers.dart';
import 'features/reminders/screens/alarm_ring_screen.dart';
import 'features/reminders/screens/home_screen.dart';
import 'features/settings/providers/settings_provider.dart';
import 'features/widget_launch/widget_sync_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProviderScope(child: DakGhoriApp()));
}

class DakGhoriApp extends ConsumerStatefulWidget {
  const DakGhoriApp({super.key, this.initializeAlarmsOnStart = true});

  /// Allows widget tests to skip platform plugin initialization cleanly.
  final bool initializeAlarmsOnStart;

  @override
  ConsumerState<DakGhoriApp> createState() => _DakGhoriAppState();
}

class _DakGhoriAppState extends ConsumerState<DakGhoriApp> {
  StreamSubscription<Uri?>? _widgetClickSub;

  @override
  void initState() {
    super.initState();
    if (widget.initializeAlarmsOnStart) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(_bootstrapServices());
      });
    }
  }

  @override
  void dispose() {
    _widgetClickSub?.cancel();
    super.dispose();
  }

  Future<void> _bootstrapServices() async {
    await _bootstrapAlarms();
    await _bootstrapHomeWidget();
  }

  Future<void> _bootstrapAlarms() async {
    final alarmService = ref.read(alarmServiceProvider);
    await alarmService.initialize(
      onNotificationResponse: _handleNotificationResponse,
    );
    await alarmService.rescheduleAllPending();

    final launchReminderId = await alarmService.getLaunchReminderId();
    if (launchReminderId != null) {
      await _openAlarmRingForId(launchReminderId);
    }
  }

  Future<void> _bootstrapHomeWidget() async {
    try {
      final dao = ref.read(remindersDaoProvider);
      await ref.read(widgetSyncServiceProvider).syncNextReminder(dao);

      final initialUri = await HomeWidget.initiallyLaunchedFromHomeWidget();
      if (WidgetSyncService.isVoiceCaptureUri(initialUri) && mounted) {
        ref.read(widgetVoiceLaunchCounterProvider.notifier).state++;
      }

      _widgetClickSub = HomeWidget.widgetClicked.listen((uri) {
        if (WidgetSyncService.isVoiceCaptureUri(uri) && mounted) {
          ref.read(widgetVoiceLaunchCounterProvider.notifier).state++;
        }
      });
    } on MissingPluginException {
      // Safe no-op in non-mobile/test environments.
    } catch (_) {
      // Never block app startup if widget channel fails.
    }
  }

  Future<void> _handleNotificationResponse(
    NotificationResponse response,
  ) async {
    final id = int.tryParse(response.payload ?? '');
    if (id == null) return;

    final dao = ref.read(remindersDaoProvider);
    final reminder = await dao.getReminderById(id);
    if (reminder == null) return;

    final actions = ref.read(reminderActionsProvider);
    if (response.actionId == AlarmService.actionDone) {
      await actions.completeReminder(reminder);
      return;
    }
    if (response.actionId == AlarmService.actionSnooze15m) {
      final newTime = ref.read(clockNowProvider)().add(
        const Duration(minutes: 15),
      );
      await actions.snoozeReminder(reminder, newTime);
      return;
    }

    await _openAlarmRingForId(id);
  }

  Future<void> _openAlarmRingForId(int reminderId) async {
    final reminder = await ref
        .read(remindersDaoProvider)
        .getReminderById(reminderId);
    if (reminder == null) return;

    final navigator = appNavigatorKey.currentState;
    if (navigator == null) return;

    await navigator.push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => AlarmRingScreen(reminder: reminder),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);

    return MaterialApp(
      title: 'DakGhori',
      navigatorKey: appNavigatorKey,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: settings.themeMode,
      home: const HomeScreen(),
    );
  }
}
