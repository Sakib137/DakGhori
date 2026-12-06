import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_widget/home_widget.dart';

import '../../core/database/reminders_dao.dart';
import '../reminders/utils/reminder_ui_helpers.dart';

/// Trigger counter incremented whenever the user taps the home-screen 1-tap mic
/// widget (`dakghori://voice_capture`).
final widgetVoiceLaunchCounterProvider = StateProvider<int>((ref) => 0);

/// Provides [WidgetSyncService] to keep the Android/iOS home-screen widget
/// synchronized with the next upcoming reminder.
final widgetSyncServiceProvider = Provider<WidgetSyncService>(
  (ref) => const WidgetSyncService(),
);

/// Bridges Drift reminder updates and `dakghori://voice_capture` launch URIs
/// with the native home-screen widget via `home_widget`.
class WidgetSyncService {
  const WidgetSyncService();

  static const String launchScheme = 'dakghori';
  static const String voiceCaptureHost = 'voice_capture';
  static const String voiceCaptureUri = '$launchScheme://$voiceCaptureHost';

  static const String nextTitleKey = 'next_reminder_title';
  static const String nextTimeKey = 'next_reminder_time';
  static const String androidWidgetName = 'DakGhoriWidgetProvider';

  /// Returns `true` when [uri] matches `dakghori://voice_capture`.
  static bool isVoiceCaptureUri(Uri? uri) {
    return uri != null &&
        uri.scheme == launchScheme &&
        uri.host == voiceCaptureHost;
  }

  /// Reads the next upcoming reminder from [dao] and updates the native
  /// home-screen widget display text.
  Future<void> syncNextReminder(RemindersDao dao, {DateTime? now}) async {
    final reference = now ?? DateTime.now();
    try {
      final pending = await dao.getPendingReminders(after: reference);
      if (pending.isEmpty) {
        await HomeWidget.saveWidgetData<String>(
          nextTitleKey,
          'No upcoming reminders',
        );
        await HomeWidget.saveWidgetData<String>(
          nextTimeKey,
          'মুখে বলো, ঠিক সময়ে ডাকবে।',
        );
      } else {
        final next = pending.first;
        await HomeWidget.saveWidgetData<String>(nextTitleKey, next.title);
        await HomeWidget.saveWidgetData<String>(
          nextTimeKey,
          ReminderUiHelpers.formatSchedule(next.scheduledAt, now: reference),
        );
      }
      await HomeWidget.updateWidget(androidName: androidWidgetName);
    } on MissingPluginException {
      // Safe no-op in unit/widget tests without platform channels.
    } on PlatformException catch (e) {
      debugPrint('WidgetSyncService: widget update skipped ($e)');
    } catch (e) {
      debugPrint('WidgetSyncService: widget sync error ($e)');
    }
  }
}
