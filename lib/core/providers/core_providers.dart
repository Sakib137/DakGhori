import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/app_database.dart';
import '../database/reminders_dao.dart';
import '../services/ai_fallback_service.dart';
import '../services/alarm_service.dart';
import '../services/audio_service.dart';
import '../services/stt_service.dart';

/// Provides the singleton local Drift [AppDatabase] and closes it on dispose.
final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

/// Provides [RemindersDao] backed by [databaseProvider].
final remindersDaoProvider = Provider<RemindersDao>((ref) {
  return ref.watch(databaseProvider).remindersDao;
});

/// Provides [AudioService] for offline `.m4a` voice recording, playback, and
/// Bangla TTS fallback (`bn-BD`).
final audioServiceProvider = Provider<AudioService>((ref) {
  final service = AudioService();
  ref.onDispose(() {
    service.dispose();
  });
  return service;
});

/// Provides [AlarmService] for scheduling, cancelling, and recovering Android
/// exact alarms.
final alarmServiceProvider = Provider<AlarmService>((ref) {
  final dao = ref.watch(remindersDaoProvider);
  return AlarmService(remindersDao: dao);
});

/// Provides [SttService] for offline-first `bn_BD` voice recognition with
/// mic-contention-safe voice-clip capture.
final sttServiceProvider = Provider<SttService>((ref) {
  final audio = ref.watch(audioServiceProvider);
  final service = SttService(audioService: audio);
  ref.onDispose(() {
    service.dispose();
  });
  return service;
});

/// Provides [AiFallbackService] for optional Gemini Flash-Lite parsing when
/// offline `BanglishParser` detects no time.
final aiFallbackServiceProvider = Provider<AiFallbackService>((ref) {
  final service = AiFallbackService();
  ref.onDispose(service.dispose);
  return service;
});
