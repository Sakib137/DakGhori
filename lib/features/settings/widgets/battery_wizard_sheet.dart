import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../core/constants/app_colors.dart';
import '../providers/settings_provider.dart';

/// Play-Store-compliant OEM Battery Optimization Wizard.
///
/// Opens Android's standard Battery Optimization Settings and App Info settings
/// directly without declaring the restricted `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`
/// manifest permission.
class BatteryWizardSheet extends ConsumerWidget {
  const BatteryWizardSheet({super.key});

  static const MethodChannel _systemSettingsChannel = MethodChannel(
    'com.dakghori.app/system_settings',
  );

  Future<void> _openBatteryOptimizationSettings() async {
    try {
      final opened = await _systemSettingsChannel.invokeMethod<bool>(
        'openBatteryOptimizationSettings',
      );
      if (opened == true) return;
    } on MissingPluginException {
      // Fall through to app settings on non-Android platforms.
    } on PlatformException {
      // Fall through to app settings if device lacks the settings activity.
    }
    await openAppSettings();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final strings = ref.watch(appStringsProvider);
    final isBn = strings.isBangla;

    final oemTips = <(String, String)>[
      (
        'Xiaomi / Redmi / POCO (MIUI / HyperOS)',
        isBn
            ? 'App Info → Battery saver → "No restrictions" চালু করুন এবং Autostart অন করুন।'
            : 'App Info → Battery saver → set to "No restrictions" and enable Autostart.',
      ),
      (
        'Realme / OPPO / OnePlus',
        isBn
            ? 'Battery → App Battery Management → "Allow background activity" ও "Allow auto-launch" চালু করুন।'
            : 'Battery → App Battery Management → enable "Allow background activity" and "Auto-launch".',
      ),
      (
        'Vivo / iQOO',
        isBn
            ? 'Battery → High background power consumption → DakGhori চালু করুন।'
            : 'Battery → High background power consumption → enable DakGhori.',
      ),
      (
        'Honor / Huawei',
        isBn
            ? 'Battery → App launch → DakGhori-এর জন্য "Manage manually" চালু করুন।'
            : 'Battery → App launch → toggle DakGhori to "Manage manually" (keep all 3 enabled).',
      ),
      (
        'Samsung (One UI)',
        isBn
            ? 'App Info → Battery → "Unrestricted" নির্বাচন করুন এবং Sleeping apps থেকে বাদ দিন।'
            : 'App Info → Battery → select "Unrestricted" and remove from Sleeping apps.',
      ),
    ];

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: SingleChildScrollView(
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
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: AppColors.accent.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.battery_saver_rounded,
                      color: AppColors.accentDark,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          strings.batteryWizardTitle,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          isBn
                              ? 'অ্যালার্ম কখনো মিস না করতে নিচের ধাপ অনুসরণ করুন'
                              : 'Keep alarms reliable when the screen is off',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                isBn
                    ? 'অনেক অ্যান্ড্রয়েড ফোন ব্যাটারি বাঁচাতে ব্যাকগ্রাউন্ডে থাকা অ্যালার্ম অ্যাপ বন্ধ করে দেয়। নিচের বাটনে ট্যাপ করে ডাকঘড়ি-কে "Unrestricted" বা "No restrictions" করে দিন।'
                    : 'Many Android phones aggressively stop background apps to save battery, which can silence scheduled alarms. Whitelist DakGhori in your battery settings so reminders always ring right on time.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 14),
              ...oemTips.map(
                (tip) => Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ExpansionTile(
                    shape: const Border(),
                    collapsedShape: const Border(),
                    tilePadding: const EdgeInsets.symmetric(horizontal: 14),
                    childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                    title: Text(
                      tip.$1,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          tip.$2,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _openBatteryOptimizationSettings,
                icon: const Icon(Icons.bolt_rounded),
                label: Text(
                  isBn
                      ? 'ব্যাটারি অপটিমাইজেশন সেটিংস খুলুন'
                      : 'Open Battery Optimization Settings',
                ),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: openAppSettings,
                icon: const Icon(Icons.settings_applications_outlined),
                label: Text(
                  isBn ? 'অ্যাপ ইনফো সেটিংস খুলুন' : 'Open App Info Settings',
                ),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              TextButton(
                onPressed: () async {
                  await ref
                      .read(settingsProvider.notifier)
                      .dismissBatteryWizard();
                  if (context.mounted) {
                    Navigator.of(context).pop();
                  }
                },
                child: Text(isBn ? 'বুঝেছি, বন্ধ করুন' : "Got it, don't show again"),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
