import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/database/app_database.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/services/audio_service.dart';
import '../../parser/models/parsed_reminder.dart';
import '../../settings/providers/settings_provider.dart';
import '../providers/reminders_providers.dart';
import '../utils/reminder_ui_helpers.dart';

/// High-contrast full-screen alarm ring view triggered by notification tap or
/// Android Full-Screen Intent.
class AlarmRingScreen extends ConsumerStatefulWidget {
  const AlarmRingScreen({
    super.key,
    required this.reminder,
    this.autoPlayAudio = true,
    this.onCallTap,
  });

  final Reminder reminder;

  /// Automatically plays voice clip / Bangla TTS on open. Can be toggled off in
  /// unit/widget tests that do not mock platform audio channels.
  final bool autoPlayAudio;

  /// Optional override for the 1-tap Call shortcut when `category == calls`.
  final VoidCallback? onCallTap;

  @override
  ConsumerState<AlarmRingScreen> createState() => _AlarmRingScreenState();
}

class _AlarmRingScreenState extends ConsumerState<AlarmRingScreen> {
  late final AudioService _audioService;
  Timer? _repeatAudioTimer;
  bool _acting = false;

  @override
  void initState() {
    super.initState();
    _audioService = ref.read(audioServiceProvider);
    if (widget.autoPlayAudio) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(_playAudioOnce());
        _repeatAudioTimer = Timer.periodic(
          const Duration(seconds: 10),
          (_) => unawaited(_playAudioOnce()),
        );
      });
    }
  }

  @override
  void dispose() {
    _repeatAudioTimer?.cancel();
    if (widget.autoPlayAudio) {
      unawaited(_audioService.stopPlayback());
    }
    super.dispose();
  }

  Future<void> _playAudioOnce() async {
    try {
      await _audioService.playReminderAudio(
        audioFilePath: widget.reminder.audioFilePath,
        fallbackTitle: widget.reminder.title,
      );
    } catch (_) {
      // Never crash the alarm ring UI if platform audio playback is unavailable.
    }
  }

  Future<void> _stopAudioSafely() async {
    _repeatAudioTimer?.cancel();
    if (!widget.autoPlayAudio) return;
    try {
      await _audioService.stopPlayback();
    } catch (_) {
      // Ignore audio teardown errors on dismissal.
    }
  }

  Future<void> _markDone() async {
    if (_acting) return;
    setState(() => _acting = true);
    await _stopAudioSafely();
    await ref.read(reminderActionsProvider).completeReminder(widget.reminder);
    if (mounted) {
      Navigator.of(context).maybePop(true);
    }
  }

  Future<void> _snooze(SmartSnoozeOption option) async {
    if (_acting) return;
    setState(() => _acting = true);
    await _stopAudioSafely();

    final now = ref.read(clockNowProvider)();
    final target = ReminderUiHelpers.computeSmartSnooze(option, now);
    await ref
        .read(reminderActionsProvider)
        .snoozeReminder(widget.reminder, target);

    if (mounted) {
      Navigator.of(context).maybePop(true);
    }
  }

  Future<void> _launchCall() async {
    if (widget.onCallTap != null) {
      widget.onCallTap!();
      return;
    }
    await _stopAudioSafely();
    await ReminderUiHelpers.openDialer();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = ref.watch(clockNowProvider)();
    final strings = ref.watch(appStringsProvider);
    final timeStr = DateFormat('h:mm').format(now);
    final periodStr = DateFormat('a').format(now);

    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [AppColors.primaryDark, AppColors.darkBackground],
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 28),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            ReminderUiHelpers.categoryIcon(
                              widget.reminder.category,
                            ),
                            size: 16,
                            color: AppColors.accentLight,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            strings.categoryName(widget.reminder.category),
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      timeStr,
                      style: theme.textTheme.displayLarge?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 64,
                        letterSpacing: -1.5,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      periodStr,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        color: AppColors.accentLight,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Text(
                  widget.reminder.title,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    height: 1.3,
                  ),
                ),
                if (widget.reminder.category == ReminderCategory.calls) ...[
                  const SizedBox(height: 20),
                  FilledButton.tonalIcon(
                    key: const Key('alarm_call_shortcut_button'),
                    onPressed: _acting ? null : _launchCall,
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white.withValues(alpha: 0.16),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 12,
                      ),
                    ),
                    icon: const Icon(Icons.call_rounded),
                    label: Text(strings.callNow),
                  ),
                ],
                const Spacer(),
                Text(
                  strings.smartSnooze,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: Colors.white70,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  alignment: WrapAlignment.center,
                  children: [
                    _SnoozeChip(
                      key: const Key('snooze_15m_chip'),
                      label: strings.snooze15m,
                      onPressed: _acting
                          ? null
                          : () => _snooze(SmartSnoozeOption.plus15Min),
                    ),
                    _SnoozeChip(
                      key: const Key('snooze_1h_chip'),
                      label: strings.snooze1h,
                      onPressed: _acting
                          ? null
                          : () => _snooze(SmartSnoozeOption.plus1Hr),
                    ),
                    _SnoozeChip(
                      key: const Key('snooze_tonight_chip'),
                      label: strings.snoozeTonight,
                      onPressed: _acting
                          ? null
                          : () => _snooze(SmartSnoozeOption.tonight),
                    ),
                    _SnoozeChip(
                      key: const Key('snooze_tomorrow_chip'),
                      label: strings.snoozeTomorrowMorning,
                      onPressed: _acting
                          ? null
                          : () => _snooze(SmartSnoozeOption.tomorrowMorning),
                    ),
                  ],
                ),
                const SizedBox(height: 28),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    key: const Key('alarm_done_button'),
                    onPressed: _acting ? null : _markDone,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.accent,
                      foregroundColor: const Color(0xFF1E1B08),
                      padding: const EdgeInsets.symmetric(vertical: 18),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                    ),
                    icon: const Icon(Icons.check_rounded, size: 24),
                    label: Text(
                      strings.done,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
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

class _SnoozeChip extends StatelessWidget {
  const _SnoozeChip({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return ActionChip(
      onPressed: onPressed,
      backgroundColor: Colors.white.withValues(alpha: 0.12),
      side: BorderSide(color: Colors.white.withValues(alpha: 0.28)),
      labelStyle: const TextStyle(
        color: Colors.white,
        fontWeight: FontWeight.w600,
      ),
      avatar: const Icon(
        Icons.snooze_rounded,
        size: 16,
        color: AppColors.accentLight,
      ),
      label: Text(label),
    );
  }
}
