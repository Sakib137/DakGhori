import 'dart:async';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/navigation/app_navigator.dart';
import 'core/providers/core_providers.dart';
import 'core/services/alarm_service.dart';
import 'core/theme/app_theme.dart';
import 'features/reminders/providers/reminders_providers.dart';
import 'features/reminders/screens/alarm_ring_screen.dart';
import 'features/reminders/screens/home_screen.dart';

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
  @override
  void initState() {
    super.initState();
    if (widget.initializeAlarmsOnStart) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(_bootstrapAlarms());
      });
    }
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
    return MaterialApp(
      title: 'DakGhori',
      navigatorKey: appNavigatorKey,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      home: const HomeScreen(),
    );
  }
}
