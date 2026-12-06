import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/database/app_database.dart';
import '../../../core/providers/core_providers.dart';
import '../../parser/models/parsed_reminder.dart';
import '../../settings/providers/settings_provider.dart';
import '../providers/reminders_providers.dart';
import '../utils/reminder_ui_helpers.dart';

/// Outcome returned by [ConfirmationToast] so the caller can open
/// [EditReminderSheet] when the user taps Edit or when `needsAiFallback` is set.
enum ConfirmationToastOutcome { autoSaved, editRequested, cancelled }

/// Compact bottom toast with a visible 3-second countdown bar that auto-saves
/// parsed reminders into Drift and schedules exact alarms unless the user taps
/// **Edit** or **Undo**.
class ConfirmationToast extends ConsumerStatefulWidget {
  const ConfirmationToast({
    super.key,
    required this.items,
    this.audioFilePath,
    this.autoSaveDuration = const Duration(seconds: 3),
  });

  final List<ParsedReminder> items;
  final String? audioFilePath;
  final Duration autoSaveDuration;

  @override
  ConsumerState<ConfirmationToast> createState() => _ConfirmationToastState();
}

class _ConfirmationToastState extends ConsumerState<ConfirmationToast>
    with SingleTickerProviderStateMixin {
  late final AnimationController _countdownController;
  bool _handled = false;

  bool get _requiresTimePicker =>
      widget.items.length == 1 && widget.items.first.needsAiFallback;

  @override
  void initState() {
    super.initState();
    _countdownController = AnimationController(
      vsync: this,
      duration: widget.autoSaveDuration,
    );

    if (_requiresTimePicker) {
      // Pause auto-save and hand off immediately to EditReminderSheet so the
      // user can pick a time with 1 tap.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_handled) {
          _handled = true;
          Navigator.of(context).pop(ConfirmationToastOutcome.editRequested);
        }
      });
    } else {
      _countdownController.addStatusListener((status) {
        if (status == AnimationStatus.completed && !_handled) {
          unawaited(_autoSave());
        }
      });
      _countdownController.forward();
    }
  }

  @override
  void dispose() {
    _countdownController.dispose();
    super.dispose();
  }

  Future<void> _autoSave() async {
    if (_handled) return;
    _handled = true;

    final actions = ref.read(reminderActionsProvider);
    await actions.saveParsedBatch(
      widget.items,
      audioFilePath: widget.audioFilePath,
    );

    if (mounted) {
      Navigator.of(context).pop(ConfirmationToastOutcome.autoSaved);
    }
  }

  void _onEditTap() {
    if (_handled) return;
    _handled = true;
    _countdownController.stop();
    Navigator.of(context).pop(ConfirmationToastOutcome.editRequested);
  }

  Future<void> _onUndoTap() async {
    if (_handled) return;
    _handled = true;
    _countdownController.stop();

    final clipPath = widget.audioFilePath;
    if (clipPath != null && clipPath.isNotEmpty) {
      await ref.read(audioServiceProvider).deleteClip(clipPath);
    }

    if (mounted) {
      Navigator.of(context).pop(ConfirmationToastOutcome.cancelled);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final now = ref.watch(clockNowProvider)();
    final strings = ref.watch(appStringsProvider);
    final isBatch = widget.items.length > 1;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.alarm_on_rounded,
                  color: colorScheme.primary,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    isBatch
                        ? strings.savingCountReminders(widget.items.length)
                        : strings.reminderScheduled,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: colorScheme.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (widget.audioFilePath != null)
                  Icon(
                    Icons.graphic_eq_rounded,
                    size: 18,
                    color: AppColors.accentDark,
                  ),
              ],
            ),
            const SizedBox(height: 10),
            AnimatedBuilder(
              animation: _countdownController,
              builder: (context, _) {
                return ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: 1.0 - _countdownController.value,
                    minHeight: 4,
                    backgroundColor: colorScheme.surfaceContainerHigh,
                    valueColor: const AlwaysStoppedAnimation<Color>(
                      AppColors.accent,
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 12),
            ...widget.items.map((item) {
              final catColor = ReminderUiHelpers.categoryColor(item.category);
              final timeText = item.scheduledAt != null
                  ? ReminderUiHelpers.formatSchedule(item.scheduledAt!, now: now)
                  : 'Time needed';
              final recurrenceText = strings.recurrenceName(
                RecurrenceRuleStorage.fromRule(item.recurrence),
                item.recurrence?.interval ?? 1,
              );

              return Padding(
                padding: EdgeInsets.only(bottom: isBatch ? 8 : 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: catColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        ReminderUiHelpers.categoryIcon(item.category),
                        color: catColor,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              Text(
                                timeText,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              if (recurrenceText != null) ...[
                                const SizedBox(width: 8),
                                Text(
                                  '• $recurrenceText',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colorScheme.primary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: _onUndoTap,
                  child: Text(strings.undo),
                ),
                if (!isBatch) ...[
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: _onEditTap,
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: Text(strings.edit),
                  ),
                ],
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _autoSave,
                  child: Text(strings.saveNow),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
