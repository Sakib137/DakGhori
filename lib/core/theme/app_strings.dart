import '../../features/parser/models/parsed_reminder.dart';
import '../database/app_database.dart';

/// Supported UI display languages (instant toggle, zero restart required).
enum AppLanguage { en, bn }

/// Lightweight bilingual UI string bundle for DakGhori (`EN` / `বাংলা`).
class AppStrings {
  const AppStrings(this.language);

  final AppLanguage language;

  bool get isBangla => language == AppLanguage.bn;

  String get appName => isBangla ? 'ডাকঘড়ি' : 'DakGhori';
  String get appSubtitle => isBangla ? 'DakGhori' : 'ডাকঘড়ি';
  String get tagline => isBangla
      ? 'মুখে বলো, ঠিক সময়ে ডাকবে।'
      : 'Just say it, it calls right on time.';

  // Tabs
  String get tabToday => isBangla ? 'আজ' : 'Today';
  String get tabUpcoming => isBangla ? 'আসন্ন' : 'Upcoming';
  String get tabDone => isBangla ? 'সম্পন্ন' : 'Done';

  // Empty states
  String get emptyTodayTitle =>
      isBangla ? 'আজকের কোনো রিমাইন্ডার নেই' : 'No reminders for today';
  String get emptyUpcomingTitle =>
      isBangla ? 'কোনো আসন্ন রিমাইন্ডার নেই' : 'No upcoming reminders';
  String get emptyDoneTitle =>
      isBangla ? 'এখনো কিছু সম্পন্ন হয়নি' : 'Nothing completed yet';
  String get emptyActiveSubtitle => isBangla
      ? 'মুখে বলো, ঠিক সময়ে ডাকবে।\nনিচের মাইকে ট্যাপ করে বলুন:'
      : 'মুখে বলো, ঠিক সময়ে ডাকবে।\nTap the mic below and try saying:';
  String get emptyDoneSubtitle => isBangla
      ? 'যেকোনো রিমাইন্ডার ডানে সোয়াইপ করলে সম্পন্ন হবে।'
      : 'Swipe right on any reminder to mark it Done.';

  // Common actions
  String get done => isBangla ? 'সম্পন্ন' : 'Done';
  String get delete => isBangla ? 'মুছুন' : 'Delete';
  String get edit => isBangla ? 'এডিট' : 'Edit';
  String get undo => isBangla ? 'বাতিল' : 'Undo';
  String get save => isBangla ? 'সেভ' : 'Save';
  String get saveNow => isBangla ? 'এখনই সেভ' : 'Save Now';
  String get saveReminder => isBangla ? 'রিমাইন্ডার সেভ করুন' : 'Save Reminder';
  String get callNow => isBangla ? 'কল করুন' : 'Call Now';
  String get share => isBangla ? 'শেয়ার' : 'Share';
  String get settings => isBangla ? 'সেটিংস' : 'Settings';
  String get speakReminder => isBangla ? 'মুখে বলুন' : 'Speak a reminder';
  String get typeReminder => isBangla ? 'লিখে যোগ করুন' : 'Type a Reminder';
  String get typeInstead => isBangla ? 'লিখে দিন' : 'Type Instead';
  String get stop => isBangla ? 'থামান' : 'Stop';
  String get tryAgain => isBangla ? 'আবার বলুন' : 'Try Again';
  String get listening => isBangla ? 'শুনছি…' : 'Listening…';
  String get voiceReminder => isBangla ? 'ভয়েস রিমাইন্ডার' : 'Voice Reminder';

  // Confirmation & Edit
  String get reminderScheduled =>
      isBangla ? 'রিমাইন্ডার সেট হয়েছে' : 'Reminder scheduled';
  String savingCountReminders(int count) => isBangla
      ? '$countটি রিমাইন্ডার সেভ হচ্ছে…'
      : 'Saving $count reminders…';
  String get pickTimeTitle =>
      isBangla ? 'সময় নির্বাচন করুন' : 'Pick a Time for Your Reminder';
  String get pickTimeHint => isBangla
      ? 'কোনো নির্দিষ্ট সময় পাওয়া যায়নি। নিচে তারিখ বা সময় ট্যাপ করে ঠিক করুন।'
      : 'No specific time was detected. Tap the date or time below to set it.';
  String get editReminderTitle =>
      isBangla ? 'রিমাইন্ডার এডিট করুন' : 'Edit Reminder';
  String get reviewReminderTitle =>
      isBangla ? 'রিমাইন্ডার যাচাই করুন' : 'Review Reminder';
  String get reminderTitleLabel =>
      isBangla ? 'রিমাইন্ডার শিরোনাম' : 'Reminder Title';
  String get categoryLabel => isBangla ? 'ক্যাটাগরি' : 'Category';
  String get repeatLabel => isBangla ? 'পুনরাবৃত্তি' : 'Repeat';
  String get nagModeTitle => isBangla ? 'নাগ মোড (Nag Mode)' : 'Nag Mode';
  String get nagModeSubtitle => isBangla
      ? 'সম্পন্ন না করা পর্যন্ত প্রতি ৫ মিনিটে আবার বাজবে'
      : 'Re-ring every 5 minutes until marked Done';

  // Alarm Ring Smart Snooze
  String get smartSnooze => isBangla ? 'স্মার্ট স্নুজ' : 'Smart Snooze';
  String get snooze15m => isBangla ? '+১৫ মি.' : '+15 min';
  String get snooze1h => isBangla ? '+১ ঘণ্টা' : '+1 hr';
  String get snoozeTonight => isBangla ? 'আজ রাতে' : 'Tonight';
  String get snoozeTomorrowMorning =>
      isBangla ? 'কাল সকালে' : 'Tomorrow Morning';

  // Categories
  String categoryName(ReminderCategory category) {
    return switch (category) {
      ReminderCategory.bills => isBangla ? 'বিল' : 'Bills',
      ReminderCategory.medicine => isBangla ? 'ওষুধ' : 'Medicine',
      ReminderCategory.bazar => isBangla ? 'বাজার' : 'Bazar',
      ReminderCategory.calls => isBangla ? 'ফোন কল' : 'Calls',
      ReminderCategory.general => isBangla ? 'সাধারণ' : 'General',
    };
  }

  // Recurrence
  String? recurrenceName(String? rule, int interval) {
    return switch (rule) {
      RecurrenceRuleStorage.daily => isBangla ? 'প্রতিদিন' : 'Daily',
      RecurrenceRuleStorage.weekly => isBangla ? 'প্রতি সপ্তাহে' : 'Weekly',
      RecurrenceRuleStorage.monthly => isBangla ? 'প্রতি মাসে' : 'Monthly',
      RecurrenceRuleStorage.intervalDays =>
        isBangla ? 'প্রতি $interval দিন পর পর' : 'Every $interval days',
      _ => null,
    };
  }

  // Settings sections
  String get appearanceSection =>
      isBangla ? 'ভাষা ও থিম' : 'Language & Appearance';
  String get languageLabel => isBangla ? 'অ্যাপের ভাষা' : 'App Language';
  String get themeLabel => isBangla ? 'থিম মোড' : 'Theme Mode';
  String get themeSystem => isBangla ? 'সিস্টেম' : 'System';
  String get themeLight => isBangla ? 'লাইট' : 'Light';
  String get themeDark => isBangla ? 'ডার্ক' : 'Dark';

  String get timeAnchorsSection =>
      isBangla ? 'সময়ের অ্যানকর (Time Anchors)' : 'Custom Time Anchors';
  String get timeAnchorsHint => isBangla
      ? 'সকাল, দুপুর, বিকাল, সন্ধ্যা ও রাতের ডিফল্ট সময় ঠিক করুন।'
      : 'Customize default clock times for sokal, dupur, bikal, sondha, and raat.';
  String get resetDefaults => isBangla ? 'ডিফল্ট রিসেট' : 'Reset Defaults';

  String get prayerSection =>
      isBangla ? 'অফলাইন নামাজের সময়' : 'Offline Prayer-Time Anchors';
  String get districtLabel => isBangla ? 'জেলা নির্বাচন করুন' : 'District';

  String get reliabilitySection =>
      isBangla ? 'অ্যালার্ম নির্ভরযোগ্যতা' : 'Alarm Reliability';
  String get batteryWizardTitle =>
      isBangla ? 'ব্যাটারি অপটিমাইজেশন গাইড' : 'Battery Optimization Wizard';
  String get batteryWizardSubtitle => isBangla
      ? 'Xiaomi, Realme, Vivo, Honor ও Samsung ফোনে অ্যালার্ম বন্ধ হওয়া ঠেকান'
      : 'Prevent Xiaomi, Realme, Vivo, Honor & Samsung from killing alarms';
  String get batteryBannerText => isBangla
      ? 'অ্যালার্ম ঠিক সময়ে বাজাতে ব্যাটারি অপটিমাইজেশন বন্ধ করুন।'
      : 'Whitelist DakGhori from battery saver so alarms never miss.';
  String get setupNow => isBangla ? 'সেটআপ' : 'Fix Now';

  String get aiFallbackSection =>
      isBangla ? 'ঐচ্ছিক অনলাইন AI ফলব্যাক' : 'Optional Online AI Fallback';
  String get aiFallbackSubtitle => isBangla
      ? 'শুধুমাত্র অফলাইন পার্সার সময় না বুঝলে Gemini Flash-Lite ব্যবহার করবে'
      : 'Uses Gemini Flash-Lite only when offline parser cannot detect a time';
  String get geminiApiKeyLabel =>
      isBangla ? 'Gemini API Key (স্থানীয়ভাবে সংরক্ষিত)' : 'Gemini API Key';
}
