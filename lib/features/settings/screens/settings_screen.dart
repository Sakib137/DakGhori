import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/theme/app_strings.dart';
import '../../parser/models/time_anchor_config.dart';
import '../models/bangladesh_district.dart';
import '../providers/settings_provider.dart';
import '../widgets/battery_wizard_sheet.dart';

/// Settings screen tucking power features cleanly away from the minimalist Home
/// Screen: Bilingual toggle, Theme, Custom Time Anchors, Offline Prayer Times,
/// Battery Wizard, and optional Gemini Flash-Lite fallback.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  late final TextEditingController _apiKeyController;
  bool _obscureApiKey = true;

  @override
  void initState() {
    super.initState();
    _apiKeyController = TextEditingController(
      text: ref.read(settingsProvider).geminiApiKey,
    );
  }

  @override
  void dispose() {
    _apiKeyController.dispose();
    super.dispose();
  }

  Future<void> _pickAnchorTime(
    TimeOfDayAnchor anchor,
    ClockTime current,
  ) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: current.hour, minute: current.minute),
    );
    if (picked == null) return;
    await ref
        .read(settingsProvider.notifier)
        .setTimeAnchor(anchor, ClockTime(picked.hour, picked.minute));
  }

  String _formatClock(ClockTime clock) {
    final dt = DateTime(2026, 1, 1, clock.hour, clock.minute);
    return DateFormat('h:mm a').format(dt);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final settings = ref.watch(settingsProvider);
    final strings = ref.watch(appStringsProvider);
    final todayPrayers = ref.watch(todayPrayerTimesProvider);
    final notifier = ref.read(settingsProvider.notifier);

    return Scaffold(
      appBar: AppBar(title: Text(strings.settings)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          // 1. Language & Appearance
          _SectionHeader(title: strings.appearanceSection),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    strings.languageLabel,
                    style: theme.textTheme.labelLarge,
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<AppLanguage>(
                      segments: const [
                        ButtonSegment(
                          value: AppLanguage.en,
                          label: Text('English'),
                        ),
                        ButtonSegment(
                          value: AppLanguage.bn,
                          label: Text('বাংলা'),
                        ),
                      ],
                      selected: {settings.language},
                      onSelectionChanged: (s) => notifier.setLanguage(s.first),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(strings.themeLabel, style: theme.textTheme.labelLarge),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<ThemeMode>(
                      segments: [
                        ButtonSegment(
                          value: ThemeMode.system,
                          label: Text(strings.themeSystem),
                        ),
                        ButtonSegment(
                          value: ThemeMode.light,
                          label: Text(strings.themeLight),
                        ),
                        ButtonSegment(
                          value: ThemeMode.dark,
                          label: Text(strings.themeDark),
                        ),
                      ],
                      selected: {settings.themeMode},
                      onSelectionChanged: (s) => notifier.setThemeMode(s.first),
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 20),

          // 2. Custom Time Anchors
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _SectionHeader(title: strings.timeAnchorsSection),
              TextButton(
                onPressed: notifier.resetTimeAnchors,
                child: Text(strings.resetDefaults),
              ),
            ],
          ),
          Card(
            child: Column(
              children: [
                _AnchorTile(
                  label: strings.isBangla ? 'সকাল (Sokal)' : 'Sokal (Morning)',
                  icon: Icons.wb_sunny_outlined,
                  timeLabel: _formatClock(settings.timeAnchors.sokal),
                  onTap: () => _pickAnchorTime(
                    TimeOfDayAnchor.sokal,
                    settings.timeAnchors.sokal,
                  ),
                ),
                const Divider(height: 1),
                _AnchorTile(
                  label: strings.isBangla ? 'দুপুর (Dupur)' : 'Dupur (Noon)',
                  icon: Icons.light_mode_outlined,
                  timeLabel: _formatClock(settings.timeAnchors.dupur),
                  onTap: () => _pickAnchorTime(
                    TimeOfDayAnchor.dupur,
                    settings.timeAnchors.dupur,
                  ),
                ),
                const Divider(height: 1),
                _AnchorTile(
                  label: strings.isBangla
                      ? 'বিকাল (Bikal)'
                      : 'Bikal (Afternoon)',
                  icon: Icons.wb_twilight_rounded,
                  timeLabel: _formatClock(settings.timeAnchors.bikal),
                  onTap: () => _pickAnchorTime(
                    TimeOfDayAnchor.bikal,
                    settings.timeAnchors.bikal,
                  ),
                ),
                const Divider(height: 1),
                _AnchorTile(
                  label: strings.isBangla
                      ? 'সন্ধ্যা (Sondha)'
                      : 'Sondha (Evening)',
                  icon: Icons.nights_stay_outlined,
                  timeLabel: _formatClock(settings.timeAnchors.sondha),
                  onTap: () => _pickAnchorTime(
                    TimeOfDayAnchor.sondha,
                    settings.timeAnchors.sondha,
                  ),
                ),
                const Divider(height: 1),
                _AnchorTile(
                  label: strings.isBangla ? 'রাত (Raat)' : 'Raat (Night)',
                  icon: Icons.bedtime_outlined,
                  timeLabel: _formatClock(settings.timeAnchors.raat),
                  onTap: () => _pickAnchorTime(
                    TimeOfDayAnchor.raat,
                    settings.timeAnchors.raat,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // 3. Offline Prayer-Time Anchors
          _SectionHeader(title: strings.prayerSection),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: settings.district.id,
                    decoration: InputDecoration(
                      labelText: strings.districtLabel,
                      prefixIcon: const Icon(Icons.location_on_outlined),
                    ),
                    items: BangladeshDistricts.all
                        .map(
                          (d) => DropdownMenuItem(
                            value: d.id,
                            child: Text(
                              strings.isBangla
                                  ? '${d.nameBn} (${d.nameEn})'
                                  : '${d.nameEn} (${d.nameBn})',
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (value) {
                      if (value != null) notifier.setDistrict(value);
                    },
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _PrayerChip(
                        label: strings.isBangla ? 'ফজর' : 'Fajr',
                        time: _formatClock(todayPrayers.fajr),
                      ),
                      _PrayerChip(
                        label: strings.isBangla ? 'যোহর' : 'Dhuhr',
                        time: _formatClock(todayPrayers.dhuhr),
                      ),
                      _PrayerChip(
                        label: strings.isBangla ? 'আসর' : 'Asr',
                        time: _formatClock(todayPrayers.asr),
                      ),
                      _PrayerChip(
                        label: strings.isBangla ? 'মাগরিব' : 'Maghrib',
                        time: _formatClock(todayPrayers.maghrib),
                      ),
                      _PrayerChip(
                        label: strings.isBangla ? 'এশা' : 'Isha',
                        time: _formatClock(todayPrayers.isha),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 20),

          // 4. Alarm Reliability & Battery Optimization Wizard
          _SectionHeader(title: strings.reliabilitySection),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: Icon(
                    Icons.battery_saver_rounded,
                    color: colorScheme.primary,
                  ),
                  title: Text(strings.batteryWizardTitle),
                  subtitle: Text(strings.batteryWizardSubtitle),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    showModalBottomSheet<void>(
                      context: context,
                      isScrollControlled: true,
                      builder: (_) => const BatteryWizardSheet(),
                    );
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: Icon(
                    Icons.alarm_on_rounded,
                    color: colorScheme.primary,
                  ),
                  title: Text(
                    strings.isBangla
                        ? 'সঠিক সময়ের অ্যালার্ম অনুমতি'
                        : 'Exact Alarm Permission',
                  ),
                  subtitle: Text(
                    strings.isBangla
                        ? 'অ্যান্ড্রয়েড ১৪+ ফোনে ঠিক সময়ে অ্যালার্ম নিশ্চিত করুন'
                        : 'Grant "Alarms & reminders" access on Android 14+',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () async {
                    await ref
                        .read(alarmServiceProvider)
                        .requestExactAlarmPermission();
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: Icon(
                    Icons.notifications_active_outlined,
                    color: colorScheme.primary,
                  ),
                  title: Text(
                    strings.isBangla
                        ? 'টেস্ট নোটিফিকেশন পাঠান (এখনই)'
                        : 'Send Test Notification (Now)',
                  ),
                  subtitle: Text(
                    strings.isBangla
                        ? 'নোটিফিকেশন ব্যানার ও সাউন্ড তাৎক্ষণিক যাচাই করুন'
                        : 'Verify heads-up banner and sound immediately',
                  ),
                  trailing: const Icon(Icons.send_rounded, size: 20),
                  onTap: () async {
                    final alarmService = ref.read(alarmServiceProvider);
                    final error = await alarmService.showTestNotification();
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          error ??
                              (strings.isBangla
                                  ? 'টেস্ট নোটিফিকেশন পাঠানো হয়েছে!'
                                  : 'Test notification sent! Check your notification shade.'),
                        ),
                        behavior: SnackBarBehavior.floating,
                        action: error != null
                            ? SnackBarAction(
                                label: strings.isBangla ? 'সেটিংস' : 'Open Settings',
                                onPressed: alarmService.openNotificationSettings,
                              )
                            : null,
                      ),
                    );
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: Icon(
                    Icons.timer_outlined,
                    color: colorScheme.primary,
                  ),
                  title: Text(
                    strings.isBangla
                        ? '১০ সেকেন্ড পর টেস্ট অ্যালার্ম'
                        : 'Schedule 10s Test Alarm',
                  ),
                  subtitle: Text(
                    strings.isBangla
                        ? 'শিডিউল করা অ্যালার্ম ঠিক সময়ে বাজে কিনা যাচাই করুন'
                        : 'Verify scheduled AlarmManager delivery in 10 seconds',
                  ),
                  trailing: const Icon(Icons.play_arrow_rounded, size: 22),
                  onTap: () async {
                    final alarmService = ref.read(alarmServiceProvider);
                    final error =
                        await alarmService.scheduleTestAlarmIn10Seconds();
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          error ??
                              (strings.isBangla
                                  ? '১০ সেকেন্ড পর টেস্ট অ্যালার্ম বাজবে!'
                                  : 'Test alarm scheduled — it will fire in 10 seconds!'),
                        ),
                        behavior: SnackBarBehavior.floating,
                        action: error != null
                            ? SnackBarAction(
                                label: strings.isBangla ? 'সেটিংস' : 'Open Settings',
                                onPressed: alarmService.openNotificationSettings,
                              )
                            : null,
                      ),
                    );
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: Icon(
                    Icons.tune_rounded,
                    color: colorScheme.primary,
                  ),
                  title: Text(
                    strings.isBangla
                        ? 'সিস্টেম নোটিফিকেশন সেটিংস'
                        : 'System Notification Settings',
                  ),
                  subtitle: Text(
                    strings.isBangla
                        ? 'ব্যানার, লক-স্ক্রিন ও সাউন্ড চালু আছে কিনা দেখুন'
                        : 'Ensure Banners, Lock Screen & Sound are enabled',
                  ),
                  trailing: const Icon(Icons.open_in_new_rounded, size: 18),
                  onTap: () async {
                    await ref
                        .read(alarmServiceProvider)
                        .openNotificationSettings();
                  },
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // 5. Optional Online AI Fallback
          _SectionHeader(title: strings.aiFallbackSection),
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      strings.isBangla
                          ? 'Gemini Flash-Lite চালু করুন'
                          : 'Enable Gemini Flash-Lite Fallback',
                    ),
                    subtitle: Text(strings.aiFallbackSubtitle),
                    value: settings.aiFallbackEnabled,
                    onChanged: notifier.setAiFallbackEnabled,
                  ),
                  if (settings.aiFallbackEnabled) ...[
                    const SizedBox(height: 8),
                    TextField(
                      controller: _apiKeyController,
                      obscureText: _obscureApiKey,
                      onChanged: notifier.setGeminiApiKey,
                      decoration: InputDecoration(
                        labelText: strings.geminiApiKeyLabel,
                        hintText: 'AIza...',
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscureApiKey
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                          onPressed: () {
                            setState(() => _obscureApiKey = !_obscureApiKey);
                          },
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        title,
        style: theme.textTheme.titleSmall?.copyWith(
          color: theme.colorScheme.primary,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _AnchorTile extends StatelessWidget {
  const _AnchorTile({
    required this.label,
    required this.icon,
    required this.timeLabel,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final String timeLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon),
      title: Text(label),
      trailing: Chip(label: Text(timeLabel)),
      onTap: onTap,
    );
  }
}

class _PrayerChip extends StatelessWidget {
  const _PrayerChip({required this.label, required this.time});

  final String label;
  final String time;

  @override
  Widget build(BuildContext context) {
    return Chip(
      label: Text('$label • $time'),
      visualDensity: VisualDensity.compact,
    );
  }
}
