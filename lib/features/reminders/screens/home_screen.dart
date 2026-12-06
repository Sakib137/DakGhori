import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/database/app_database.dart';
import '../../parser/models/parsed_reminder.dart';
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

  Future<void> _openVoiceCapture() async {
    final result = await showModalBottomSheet<Object?>(
      context: context,
      isScrollControlled: true,
      showDragHandle: false,
      builder: (_) => const VoiceCaptureSheet(),
    );

    if (!mounted || result == null) return;

    if (result is SwitchToKeyboardSignal) {
      await _openQuickTextCapture();
      return;
    }

    if (result is CapturePayload) {
      await _handleCapturePayload(result);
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

    // If the offline parser couldn't detect a time, open Edit directly so the
    // user can pick a time with 1 tap instead of auto-saving.
    if (payload.items.length == 1 && payload.items.first.needsAiFallback) {
      await _openEditForParsed(
        payload.items.first,
        audioFilePath: payload.audioFilePath,
      );
      return;
    }

    final outcome = await showModalBottomSheet<ConfirmationToastOutcome>(
      context: context,
      isDismissible: false,
      enableDrag: false,
      builder: (_) => ConfirmationToast(
        items: payload.items,
        audioFilePath: payload.audioFilePath,
      ),
    );

    if (!mounted) return;
    if (outcome == ConfirmationToastOutcome.editRequested) {
      await _openEditForParsed(
        payload.items.first,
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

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
                  'DakGhori',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    height: 1.1,
                  ),
                ),
                Text(
                  'ডাকঘড়ি',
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
            tooltip: 'Settings',
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Settings & custom anchors coming in Phase 4.'),
                  behavior: SnackBarBehavior.floating,
                  duration: Duration(seconds: 2),
                ),
              );
            },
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
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<ReminderTab>(
                segments: const [
                  ButtonSegment(
                    value: ReminderTab.today,
                    label: Text('Today'),
                    icon: Icon(Icons.today_rounded, size: 18),
                  ),
                  ButtonSegment(
                    value: ReminderTab.upcoming,
                    label: Text('Upcoming'),
                    icon: Icon(Icons.upcoming_rounded, size: 18),
                  ),
                  ButtonSegment(
                    value: ReminderTab.done,
                    label: Text('Done'),
                    icon: Icon(Icons.check_circle_outline_rounded, size: 18),
                  ),
                ],
                selected: {_selectedTab},
                onSelectionChanged: (selection) {
                  setState(() => _selectedTab = selection.first);
                },
              ),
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
                  return _EmptyRemindersView(tab: _selectedTab);
                }

                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 120),
                  itemCount: reminders.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final reminder = reminders[index];
                    return _ReminderCardTile(
                      reminder: reminder,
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
        onMicTap: _openVoiceCapture,
        onKeyboardTap: _openQuickTextCapture,
      ),
    );
  }
}

class _BottomCaptureBar extends StatelessWidget {
  const _BottomCaptureBar({
    required this.onMicTap,
    required this.onKeyboardTap,
  });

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
          // Spacer balances the secondary keyboard button so the Mic FAB stays
          // visually centered for effortless thumb reach.
          const SizedBox(width: 56),
          SizedBox(
            width: 68,
            height: 68,
            child: FloatingActionButton.large(
              key: const Key('home_mic_fab'),
              heroTag: 'dakghori_mic_fab',
              tooltip: 'Speak a reminder',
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
              tooltip: 'Type a reminder',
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
    required this.allowSwipeComplete,
    required this.onTap,
    required this.onComplete,
    required this.onDelete,
  });

  final Reminder reminder;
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
    final recurrenceLabel = ReminderUiHelpers.recurrenceLabel(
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
        child: const Row(
          children: [
            Icon(Icons.check_rounded, color: Colors.white),
            SizedBox(width: 8),
            Text(
              'Done',
              style: TextStyle(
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
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Text(
              'Delete',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
            SizedBox(width: 8),
            Icon(Icons.delete_outline_rounded, color: Colors.white),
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
            padding: const EdgeInsets.all(14),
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
                        ],
                      ),
                    ],
                  ),
                ),
                if (reminder.audioFilePath != null &&
                    reminder.audioFilePath!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: Icon(
                      Icons.graphic_eq_rounded,
                      size: 18,
                      color: AppColors.accentDark,
                    ),
                  ),
                if (reminder.nagMode)
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: Icon(
                      Icons.notifications_active_rounded,
                      size: 18,
                      color: colorScheme.primary,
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
  const _EmptyRemindersView({required this.tab});

  final ReminderTab tab;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final title = switch (tab) {
      ReminderTab.today => 'No reminders for today',
      ReminderTab.upcoming => 'No upcoming reminders',
      ReminderTab.done => 'Nothing completed yet',
    };

    final subtitle = switch (tab) {
      ReminderTab.done => 'Swipe right on any reminder to mark it Done.',
      _ => 'মুখে বলো, ঠিক সময়ে ডাকবে।\nTap the mic below and try saying:',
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
