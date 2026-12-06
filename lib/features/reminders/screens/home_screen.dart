import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/database/app_database.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/theme/app_strings.dart';
import '../../parser/models/parsed_reminder.dart';
import '../../settings/providers/settings_provider.dart';
import '../../settings/screens/settings_screen.dart';
import '../../settings/widgets/battery_wizard_sheet.dart';
import '../../widget_launch/widget_sync_service.dart';
import '../providers/reminders_providers.dart';
import '../utils/reminder_ui_helpers.dart';
import '../widgets/confirmation_toast.dart';
import '../widgets/edit_reminder_sheet.dart';
import '../widgets/quick_text_sheet.dart';
import '../widgets/voice_capture_sheet.dart';

enum ReminderTab { today, upcoming, done }

/// Minimalist, progressive-disclosure home screen for DakGhori (ডাকঘড়ি).
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  ReminderTab _selectedTab = ReminderTab.today;
  bool _captureSheetOpen = false;
  bool _exactAlarmsGranted = true;

  @override
  void initState() {
    super.initState();
    // If the app was cold-launched from the 1-tap home-screen widget before
    // HomeScreen mounted, open VoiceCaptureSheet right after the first frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (ref.read(widgetVoiceLaunchCounterProvider) > 0) {
        unawaited(_openVoiceCapture());
      }
      unawaited(_checkExactAlarmPermission());
    });
  }

  Future<void> _checkExactAlarmPermission() async {
    try {
      final allowed = await ref
          .read(alarmServiceProvider)
          .canScheduleExactAlarms();
      if (mounted && allowed != _exactAlarmsGranted) {
        setState(() => _exactAlarmsGranted = allowed);
      }
    } catch (_) {
      // Ignore in widget tests / platforms without exact alarm channel.
    }
  }

  Future<void> _openVoiceCapture() async {
    if (_captureSheetOpen) return;
    _captureSheetOpen = true;
    try {
      final result = await showModalBottomSheet<Object?>(
        context: context,
        isScrollControlled: true,
        showDragHandle: false,
        builder: (_) => const VoiceCaptureSheet(),
      );

      if (!mounted || result == null) return;

      if (result is SwitchToKeyboardSignal) {
        _captureSheetOpen = false;
        await _openQuickTextCapture();
        return;
      }

      if (result is CapturePayload) {
        await _handleCapturePayload(result);
      }
    } finally {
      _captureSheetOpen = false;
    }
  }

  Future<void> _openQuickTextCapture() async {
    final payload = await showModalBottomSheet<CapturePayload>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const QuickTextSheet(),
    );

    if (!mounted || payload == null) return;
    await _handleCapturePayload(payload);
  }

  Future<void> _handleCapturePayload(CapturePayload payload) async {
    if (payload.items.isEmpty) return;

    var resolvedItems = payload.items;

    // When offline parser detects no time (`needsAiFallback`), optionally try
    // Gemini Flash-Lite if the user enabled AI Fallback with an API key.
    if (resolvedItems.length == 1 && resolvedItems.first.needsAiFallback) {
      final settings = ref.read(settingsProvider);
      if (settings.canUseAiFallback) {
        final aiItems = await ref
            .read(aiFallbackServiceProvider)
            .parseWithAi(
              input: resolvedItems.first.rawInput,
              now: ref.read(clockNowProvider)(),
              apiKey: settings.geminiApiKey,
            );
        if (!mounted) return;
        if (aiItems != null && aiItems.isNotEmpty) {
          resolvedItems = aiItems;
        }
      }
    }

    if (!mounted) return;

    // If still no valid time detected, skip auto-save and open Edit directly.
    if (resolvedItems.length == 1 && resolvedItems.first.needsAiFallback) {
      await _openEditForParsed(
        resolvedItems.first,
        audioFilePath: payload.audioFilePath,
      );
      return;
    }

    final outcome = await showModalBottomSheet<ConfirmationToastOutcome>(
      context: context,
      isDismissible: false,
      enableDrag: false,
      builder: (_) => ConfirmationToast(
        items: resolvedItems,
        audioFilePath: payload.audioFilePath,
      ),
    );

    if (!mounted) return;
    if (outcome == ConfirmationToastOutcome.editRequested) {
      await _openEditForParsed(
        resolvedItems.first,
        audioFilePath: payload.audioFilePath,
      );
    }
  }

  Future<void> _openEditForParsed(
    ParsedReminder parsed, {
    String? audioFilePath,
  }) async {
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => EditReminderSheet.forParsed(
        parsed,
        audioFilePath: audioFilePath,
      ),
    );
  }

  Future<void> _openEditForExisting(Reminder reminder) async {
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => EditReminderSheet.forExisting(reminder),
    );
  }

  Future<void> _openBatteryWizard() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const BatteryWizardSheet(),
    );
  }

  void _openSettings() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Open Voice Capture Sheet immediately when tapped from home-screen widget.
    ref.listen<int>(widgetVoiceLaunchCounterProvider, (previous, next) {
      if (next > (previous ?? 0)) {
        unawaited(_openVoiceCapture());
      }
    });

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final strings = ref.watch(appStringsProvider);
    final settings = ref.watch(settingsProvider);

    final remindersAsync = switch (_selectedTab) {
      ReminderTab.today => ref.watch(todayRemindersProvider),
      ReminderTab.upcoming => ref.watch(upcomingRemindersProvider),
      ReminderTab.done => ref.watch(completedRemindersProvider),
    };

    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: colorScheme.primary,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.alarm_rounded,
                size: 18,
                color: Colors.white,
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  strings.appName,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    height: 1.1,
                  ),
                ),
                Text(
                  strings.appSubtitle,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colorScheme.primary,
                    fontWeight: FontWeight.w600,
                    height: 1.1,
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            key: const Key('home_settings_button'),
            tooltip: strings.settings,
            onPressed: _openSettings,
            icon: Icon(
              Icons.settings_outlined,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<ReminderTab>(
                segments: [
                  ButtonSegment(
                    value: ReminderTab.today,
                    label: Text(strings.tabToday),
                    icon: const Icon(Icons.today_rounded, size: 18),
                  ),
                  ButtonSegment(
                    value: ReminderTab.upcoming,
                    label: Text(strings.tabUpcoming),
                    icon: const Icon(Icons.upcoming_rounded, size: 18),
                  ),
                  ButtonSegment(
                    value: ReminderTab.done,
                    label: Text(strings.tabDone),
                    icon: const Icon(
                      Icons.check_circle_outline_rounded,
                      size: 18,
                    ),
                  ),
                ],
                selected: {_selectedTab},
                onSelectionChanged: (selection) {
                  setState(() => _selectedTab = selection.first);
                },
              ),
            ),
          ),
          if (!_exactAlarmsGranted)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: _ExactAlarmPermissionBanner(
                strings: strings,
                onAllowTap: () async {
                  await ref
                      .read(alarmServiceProvider)
                      .requestExactAlarmPermission();
                  await _checkExactAlarmPermission();
                },
              ),
            )
          else if (!settings.batteryWizardDismissed)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: _BatteryReliabilityBanner(
                strings: strings,
                onSetupTap: _openBatteryWizard,
                onDismissTap: () => ref
                    .read(settingsProvider.notifier)
                    .dismissBatteryWizard(),
              ),
            ),
          Expanded(
            child: remindersAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    'Could not load reminders.\n$err',
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
              data: (reminders) {
                if (reminders.isEmpty) {
                  return _EmptyRemindersView(
                    tab: _selectedTab,
                    strings: strings,
                  );
                }

                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 120),
                  itemCount: reminders.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final reminder = reminders[index];
                    return _ReminderCardTile(
                      reminder: reminder,
                      strings: strings,
                      allowSwipeComplete: _selectedTab != ReminderTab.done,
                      onTap: () => _openEditForExisting(reminder),
                      onComplete: () async {
                        await ref
                            .read(reminderActionsProvider)
                            .completeReminder(reminder);
                      },
                      onDelete: () async {
                        await ref
                            .read(reminderActionsProvider)
                            .deleteReminder(reminder);
                      },
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: _BottomCaptureBar(
        strings: strings,
        onMicTap: _openVoiceCapture,
        onKeyboardTap: _openQuickTextCapture,
      ),
    );
  }
}

class _ExactAlarmPermissionBanner extends StatelessWidget {
  const _ExactAlarmPermissionBanner({
    required this.strings,
    required this.onAllowTap,
  });

  final AppStrings strings;
  final VoidCallback onAllowTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      decoration: BoxDecoration(
        color: colorScheme.primaryContainer.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colorScheme.primary.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(Icons.alarm_add_rounded, size: 18, color: colorScheme.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              strings.isBangla
                  ? 'ঠিক সময়ে অ্যালার্ম বাজাতে "Alarms & reminders" অনুমতি দিন।'
                  : 'Allow "Alarms & reminders" so notifications ring right on time.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onPrimaryContainer,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          TextButton(
            onPressed: onAllowTap,
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            child: Text(strings.isBangla ? 'অনুমতি দিন' : 'Allow'),
          ),
        ],
      ),
    );
  }
}

class _BatteryReliabilityBanner extends StatelessWidget {
  const _BatteryReliabilityBanner({
    required this.strings,
    required this.onSetupTap,
    required this.onDismissTap,
  });

  final AppStrings strings;
  final VoidCallback onSetupTap;
  final VoidCallback onDismissTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      decoration: BoxDecoration(
        color: colorScheme.secondaryContainer.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppColors.accent.withValues(alpha: 0.4),
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.battery_saver_rounded,
            size: 18,
            color: AppColors.accentDark,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              strings.batteryBannerText,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSecondaryContainer,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          TextButton(
            onPressed: onSetupTap,
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            child: Text(strings.setupNow),
          ),
          IconButton(
            onPressed: onDismissTap,
            visualDensity: VisualDensity.compact,
            iconSize: 18,
            icon: Icon(
              Icons.close_rounded,
              color: colorScheme.onSecondaryContainer,
            ),
          ),
        ],
      ),
    );
  }
}

class _BottomCaptureBar extends StatelessWidget {
  const _BottomCaptureBar({
    required this.strings,
    required this.onMicTap,
    required this.onKeyboardTap,
  });

  final AppStrings strings;
  final VoidCallback onMicTap;
  final VoidCallback onKeyboardTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(width: 56),
          SizedBox(
            width: 68,
            height: 68,
            child: FloatingActionButton.large(
              key: const Key('home_mic_fab'),
              heroTag: 'dakghori_mic_fab',
              tooltip: strings.speakReminder,
              backgroundColor: AppColors.accent,
              foregroundColor: const Color(0xFF1E1B08),
              shape: const CircleBorder(),
              onPressed: onMicTap,
              child: const Icon(Icons.mic_rounded, size: 32),
            ),
          ),
          const SizedBox(width: 12),
          Material(
            color: colorScheme.surfaceContainerHigh,
            shape: const CircleBorder(),
            elevation: 2,
            child: IconButton(
              key: const Key('home_keyboard_button'),
              tooltip: strings.typeReminder,
              onPressed: onKeyboardTap,
              icon: Icon(
                Icons.keyboard_rounded,
                color: colorScheme.onSurfaceVariant,
              ),
              padding: const EdgeInsets.all(12),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReminderCardTile extends ConsumerWidget {
  const _ReminderCardTile({
    required this.reminder,
    required this.strings,
    required this.allowSwipeComplete,
    required this.onTap,
    required this.onComplete,
    required this.onDelete,
  });

  final Reminder reminder;
  final AppStrings strings;
  final bool allowSwipeComplete;
  final VoidCallback onTap;
  final Future<void> Function() onComplete;
  final Future<void> Function() onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final now = ref.watch(clockNowProvider)();
    final catColor = ReminderUiHelpers.categoryColor(reminder.category);
    final timeLabel = ReminderUiHelpers.formatSchedule(
      reminder.scheduledAt,
      now: now,
    );
    final recurrenceLabel = strings.recurrenceName(
      reminder.recurrenceRule,
      reminder.recurrenceInterval,
    );

    return Dismissible(
      key: ValueKey('reminder_${reminder.id}'),
      direction: allowSwipeComplete
          ? DismissDirection.horizontal
          : DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        decoration: BoxDecoration(
          color: AppColors.success,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            const Icon(Icons.check_rounded, color: Colors.white),
            const SizedBox(width: 8),
            Text(
              strings.done,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
      secondaryBackground: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        decoration: BoxDecoration(
          color: colorScheme.error,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Text(
              strings.delete,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(width: 8),
            const Icon(Icons.delete_outline_rounded, color: Colors.white),
          ],
        ),
      ),
      confirmDismiss: (direction) async {
        if (direction == DismissDirection.startToEnd) {
          await onComplete();
          return true;
        }
        await onDelete();
        return true;
      },
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: catColor.withValues(alpha: 0.13),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    ReminderUiHelpers.categoryIcon(reminder.category),
                    color: catColor,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        reminder.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          decoration: reminder.isCompleted
                              ? TextDecoration.lineThrough
                              : null,
                          color: reminder.isCompleted
                              ? colorScheme.onSurfaceVariant
                              : colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.schedule_rounded,
                                size: 14,
                                color: colorScheme.onSurfaceVariant,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                timeLabel,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                          if (recurrenceLabel != null)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: colorScheme.primaryContainer,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.repeat_rounded,
                                    size: 12,
                                    color: colorScheme.onPrimaryContainer,
                                  ),
                                  const SizedBox(width: 3),
                                  Text(
                                    recurrenceLabel,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: colorScheme.onPrimaryContainer,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          if (reminder.audioFilePath != null &&
                              reminder.audioFilePath!.isNotEmpty)
                            const Icon(
                              Icons.graphic_eq_rounded,
                              size: 15,
                              color: AppColors.accentDark,
                            ),
                          if (reminder.nagMode)
                            Icon(
                              Icons.notifications_active_rounded,
                              size: 15,
                              color: colorScheme.primary,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (reminder.category == ReminderCategory.calls)
                  IconButton(
                    tooltip: strings.callNow,
                    visualDensity: VisualDensity.compact,
                    onPressed: ReminderUiHelpers.openDialer,
                    icon: Icon(
                      Icons.call_rounded,
                      size: 20,
                      color: colorScheme.primary,
                    ),
                  ),
                IconButton(
                  tooltip: strings.share,
                  visualDensity: VisualDensity.compact,
                  onPressed: () => ReminderUiHelpers.shareReminder(
                    reminder,
                    strings: strings,
                    now: now,
                  ),
                  icon: Icon(
                    Icons.share_outlined,
                    size: 19,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyRemindersView extends StatelessWidget {
  const _EmptyRemindersView({required this.tab, required this.strings});

  final ReminderTab tab;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final title = switch (tab) {
      ReminderTab.today => strings.emptyTodayTitle,
      ReminderTab.upcoming => strings.emptyUpcomingTitle,
      ReminderTab.done => strings.emptyDoneTitle,
    };

    final subtitle = switch (tab) {
      ReminderTab.done => strings.emptyDoneSubtitle,
      _ => strings.emptyActiveSubtitle,
    };

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(28, 16, 28, 120),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                color: colorScheme.primaryContainer.withValues(alpha: 0.65),
                shape: BoxShape.circle,
              ),
              child: Icon(
                tab == ReminderTab.done
                    ? Icons.task_alt_rounded
                    : Icons.mic_none_rounded,
                size: 34,
                color: colorScheme.primary,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            if (tab != ReminderTab.done) ...[
              const SizedBox(height: 18),
              const _ExamplePhrasePill(text: '"kal sokale gas bill dite hobe"'),
              const SizedBox(height: 8),
              const _ExamplePhrasePill(
                text: '"sare 5 tay baba ke phone dibo"',
              ),
              const SizedBox(height: 8),
              const _ExamplePhrasePill(text: '"মাগরিবের পর ওষুধ খাবো"'),
            ],
          ],
        ),
      ),
    );
  }
}

class _ExamplePhrasePill extends StatelessWidget {
  const _ExamplePhrasePill({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Text(
        text,
        style: theme.textTheme.bodySmall?.copyWith(
          color: colorScheme.onSurface,
          fontStyle: FontStyle.italic,
        ),
      ),
    );
  }
}
