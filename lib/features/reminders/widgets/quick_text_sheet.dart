import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_colors.dart';
import '../../parser/models/parsed_reminder.dart';
import '../../settings/providers/settings_provider.dart';
import '../providers/reminders_providers.dart';
import '../utils/reminder_ui_helpers.dart';

/// Shared payload passed from [QuickTextSheet] or [VoiceCaptureSheet] to the
/// confirmation flow.
class CapturePayload {
  const CapturePayload({
    required this.items,
    this.audioFilePath,
  });

  final List<ParsedReminder> items;
  final String? audioFilePath;
}

/// Noisy-environment keyboard fallback sheet using the exact same offline
/// `BanglishParser` with live parsed-time preview chips.
class QuickTextSheet extends ConsumerStatefulWidget {
  const QuickTextSheet({super.key});

  @override
  ConsumerState<QuickTextSheet> createState() => _QuickTextSheetState();
}

class _QuickTextSheetState extends ConsumerState<QuickTextSheet> {
  final TextEditingController _controller = TextEditingController();
  List<ParsedReminder> _preview = const [];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    final parser = ref.read(banglishParserProvider);
    final now = ref.read(clockNowProvider)();
    final anchors = ref.read(timeAnchorConfigProvider);
    final prayerTimes = ref.read(todayPrayerTimesProvider);
    setState(() {
      _preview = parser.parse(
        value,
        now: now,
        anchors: anchors,
        prayerTimes: prayerTimes,
      );
    });
  }

  void _submit() {
    final trimmed = _controller.text.trim();
    if (trimmed.isEmpty) return;

    final parser = ref.read(banglishParserProvider);
    final now = ref.read(clockNowProvider)();
    final anchors = ref.read(timeAnchorConfigProvider);
    final prayerTimes = ref.read(todayPrayerTimesProvider);
    final parsed = parser.parse(
      trimmed,
      now: now,
      anchors: anchors,
      prayerTimes: prayerTimes,
    );
    if (parsed.isEmpty) return;

    Navigator.of(context).pop(CapturePayload(items: parsed));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final now = ref.watch(clockNowProvider)();
    final strings = ref.watch(appStringsProvider);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 12, 20, bottomInset + 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 14),
              decoration: BoxDecoration(
                color: colorScheme.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          Row(
            children: [
              Icon(Icons.keyboard_rounded, color: colorScheme.primary),
              const SizedBox(width: 8),
              Text(
                strings.typeReminder,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('quick_text_input'),
            controller: _controller,
            autofocus: true,
            textInputAction: TextInputAction.done,
            onChanged: _onChanged,
            onSubmitted: (_) => _submit(),
            decoration: const InputDecoration(
              hintText: 'e.g. "kal sokale gas bill dite hobe" or "৫টায় ফোন"',
              prefixIcon: Icon(Icons.edit_note_rounded),
            ),
          ),
          const SizedBox(height: 12),
          if (_preview.isNotEmpty)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _preview.map((item) {
                final catColor = ReminderUiHelpers.categoryColor(item.category);
                final label = item.needsAiFallback || item.scheduledAt == null
                    ? '${item.title} • Pick time'
                    : '${item.title} • ${ReminderUiHelpers.formatSchedule(item.scheduledAt!, now: now)}';
                return Chip(
                  avatar: Icon(
                    item.needsAiFallback
                        ? Icons.schedule_rounded
                        : ReminderUiHelpers.categoryIcon(item.category),
                    size: 16,
                    color: item.needsAiFallback
                        ? AppColors.accentDark
                        : catColor,
                  ),
                  label: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                );
              }).toList(),
            )
          else
            Text(
              'Live Bangla & Banglish time detection works 100% offline.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          const SizedBox(height: 16),
          FilledButton.icon(
            key: const Key('quick_text_save_button'),
            onPressed: _preview.isEmpty ? null : _submit,
            icon: const Icon(Icons.check_rounded),
            label: Text(
              _preview.length > 1
                  ? 'Save ${_preview.length} Reminders'
                  : 'Save',
            ),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
