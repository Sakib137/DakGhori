import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/database/app_database.dart';
import '../../parser/models/parsed_reminder.dart';
import '../../settings/providers/settings_provider.dart';
import '../providers/reminders_providers.dart';
import '../utils/reminder_ui_helpers.dart';

/// Modal bottom sheet to tweak a newly parsed reminder or edit an existing one.
class EditReminderSheet extends ConsumerStatefulWidget {
  const EditReminderSheet._({
    this.existingReminder,
    this.parsedReminder,
    this.audioFilePath,
    this.needsTimeAttention = false,
  });

  factory EditReminderSheet.forExisting(Reminder reminder) {
    return EditReminderSheet._(existingReminder: reminder);
  }

  factory EditReminderSheet.forParsed(
    ParsedReminder parsed, {
    String? audioFilePath,
  }) {
    return EditReminderSheet._(
      parsedReminder: parsed,
      audioFilePath: audioFilePath,
      needsTimeAttention: parsed.needsAiFallback,
    );
  }

  final Reminder? existingReminder;
  final ParsedReminder? parsedReminder;
  final String? audioFilePath;
  final bool needsTimeAttention;

  @override
  ConsumerState<EditReminderSheet> createState() => _EditReminderSheetState();
}

class _EditReminderSheetState extends ConsumerState<EditReminderSheet> {
  late final TextEditingController _titleController;
  late DateTime _scheduledAt;
  late ReminderCategory _category;
  late String _recurrenceRule;
  late int _recurrenceInterval;
  late bool _nagMode;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final now = ref.read(clockNowProvider)();
    final existing = widget.existingReminder;
    final parsed = widget.parsedReminder;

    if (existing != null) {
      _titleController = TextEditingController(text: existing.title);
      _scheduledAt = existing.scheduledAt;
      _category = existing.category;
      _recurrenceRule = existing.recurrenceRule ?? RecurrenceRuleStorage.none;
      _recurrenceInterval = existing.recurrenceInterval;
      _nagMode = existing.nagMode;
    } else if (parsed != null) {
      _titleController = TextEditingController(text: parsed.title);
      _scheduledAt = parsed.scheduledAt ?? now.add(const Duration(hours: 1));
      _category = parsed.category;
      _recurrenceRule = RecurrenceRuleStorage.fromRule(parsed.recurrence);
      _recurrenceInterval = parsed.recurrence?.interval ?? 1;
      _nagMode = false;
    } else {
      _titleController = TextEditingController();
      _scheduledAt = now.add(const Duration(hours: 1));
      _category = ReminderCategory.general;
      _recurrenceRule = RecurrenceRuleStorage.none;
      _recurrenceInterval = 1;
      _nagMode = false;
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = ref.read(clockNowProvider)();
    final picked = await showDatePicker(
      context: context,
      initialDate: _scheduledAt,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 5),
    );
    if (picked == null) return;
    setState(() {
      _scheduledAt = DateTime(
        picked.year,
        picked.month,
        picked.day,
        _scheduledAt.hour,
        _scheduledAt.minute,
      );
    });
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_scheduledAt),
    );
    if (picked == null) return;
    setState(() {
      _scheduledAt = DateTime(
        _scheduledAt.year,
        _scheduledAt.month,
        _scheduledAt.day,
        picked.hour,
        picked.minute,
      );
    });
  }

  Future<void> _save() async {
    final title = _titleController.text.trim();
    if (title.isEmpty || _saving) return;

    setState(() => _saving = true);
    final actions = ref.read(reminderActionsProvider);

    try {
      final existing = widget.existingReminder;
      if (existing != null) {
        final updated = existing.copyWith(
          title: title,
          scheduledAt: _scheduledAt,
          category: _category,
          recurrenceRule: Value(
            _recurrenceRule == RecurrenceRuleStorage.none
                ? null
                : _recurrenceRule,
          ),
          recurrenceInterval: _recurrenceInterval,
          nagMode: _nagMode,
        );
        await actions.updateReminder(updated);
      } else {
        final parsed =
            widget.parsedReminder ??
            ParsedReminder(
              title: title,
              rawInput: title,
              scheduledAt: _scheduledAt,
              category: _category,
            );
        await actions.saveParsedReminder(
          parsed,
          overrideTitle: title,
          overrideScheduledAt: _scheduledAt,
          overrideCategory: _category,
          overrideRecurrenceRule: _recurrenceRule,
          overrideRecurrenceInterval: _recurrenceInterval,
          audioFilePath: widget.audioFilePath,
          nagMode: _nagMode,
        );
      }

      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final strings = ref.watch(appStringsProvider);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 12, 20, bottomInset + 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Text(
              widget.needsTimeAttention
                  ? strings.pickTimeTitle
                  : (widget.existingReminder != null
                        ? strings.editReminderTitle
                        : strings.reviewReminderTitle),
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            if (widget.needsTimeAttention) ...[
              const SizedBox(height: 4),
              Text(
                strings.pickTimeHint,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 16),
            TextField(
              controller: _titleController,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: strings.reminderTitleLabel,
                hintText: 'What should DakGhori remind you?',
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _pickDate,
                    icon: const Icon(Icons.calendar_today_rounded, size: 18),
                    label: Text(DateFormat('EEE, d MMM').format(_scheduledAt)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _pickTime,
                    icon: const Icon(Icons.access_time_rounded, size: 18),
                    label: Text(DateFormat('h:mm a').format(_scheduledAt)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              strings.categoryLabel,
              style: theme.textTheme.labelLarge?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: ReminderCategory.values.map((category) {
                final selected = category == _category;
                return ChoiceChip(
                  selected: selected,
                  avatar: Icon(
                    ReminderUiHelpers.categoryIcon(category),
                    size: 16,
                    color: selected
                        ? colorScheme.onPrimaryContainer
                        : ReminderUiHelpers.categoryColor(category),
                  ),
                  label: Text(strings.categoryName(category)),
                  onSelected: (_) => setState(() => _category = category),
                );
              }).toList(),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: _recurrenceRule,
              decoration: InputDecoration(
                labelText: strings.repeatLabel,
                prefixIcon: const Icon(Icons.repeat_rounded),
              ),
              items: const [
                DropdownMenuItem(
                  value: RecurrenceRuleStorage.none,
                  child: Text('Does not repeat'),
                ),
                DropdownMenuItem(
                  value: RecurrenceRuleStorage.daily,
                  child: Text('Daily (প্রতিদিন)'),
                ),
                DropdownMenuItem(
                  value: RecurrenceRuleStorage.weekly,
                  child: Text('Weekly (প্রতি সপ্তাহে)'),
                ),
                DropdownMenuItem(
                  value: RecurrenceRuleStorage.monthly,
                  child: Text('Monthly (প্রতি মাসে)'),
                ),
                DropdownMenuItem(
                  value: RecurrenceRuleStorage.intervalDays,
                  child: Text('Every N days (দিন পর পর)'),
                ),
              ],
              onChanged: (value) {
                if (value == null) return;
                setState(() {
                  _recurrenceRule = value;
                  if (value == RecurrenceRuleStorage.intervalDays &&
                      _recurrenceInterval < 2) {
                    _recurrenceInterval = 2;
                  }
                });
              },
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(strings.nagModeTitle),
              subtitle: Text(strings.nagModeSubtitle),
              secondary: const Icon(Icons.notifications_active_outlined),
              value: _nagMode,
              onChanged: (value) => setState(() => _nagMode = value),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _saving ? null : _save,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: _saving
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(strings.saveReminder),
            ),
          ],
        ),
      ),
    );
  }
}
