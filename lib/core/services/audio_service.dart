import 'dart:io';

import 'package:flutter_tts/flutter_tts.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';

/// Handles offline voice-clip recording (`.m4a`), playback, and Bangla TTS
/// fallback (`bn-BD`).
class AudioService {
  AudioService({
    AudioRecorder? recorder,
    AudioPlayer? player,
    FlutterTts? tts,
  }) : _recorder = recorder ?? AudioRecorder(),
       _player = player ?? AudioPlayer(),
       _tts = tts ?? FlutterTts();

  static const String _clipsFolderName = 'voice_clips';
  static const String _banglaLocale = 'bn-BD';

  final AudioRecorder _recorder;
  final AudioPlayer _player;
  final FlutterTts _tts;

  bool _ttsConfigured = false;
  String? _activeRecordingPath;

  /// Requests microphone permission and starts recording an AAC-LC `.m4a` clip
  /// into `<appDocuments>/voice_clips/clip_<timestamp>.m4a`.
  ///
  /// Returns the destination file path if recording started, or `null` if
  /// microphone permission was not granted.
  Future<String?> startRecording() async {
    final status = await Permission.microphone.request();
    if (!status.isGranted) {
      return null;
    }

    if (await _recorder.isRecording()) {
      await _recorder.stop();
    }

    final docsDir = await getApplicationDocumentsDirectory();
    final clipsDir = Directory(p.join(docsDir.path, _clipsFolderName));
    if (!await clipsDir.exists()) {
      await clipsDir.create(recursive: true);
    }

    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final filePath = p.join(clipsDir.path, 'clip_$timestamp.m4a');

    await _recorder.start(
      const RecordConfig(
        encoder: AudioEncoder.aacLc,
        bitRate: 128000,
        sampleRate: 44100,
      ),
      path: filePath,
    );

    _activeRecordingPath = filePath;
    return filePath;
  }

  /// Stops the active recording session and returns the saved `.m4a` file path,
  /// or `null` if no recording was in progress.
  Future<String?> stopRecording() async {
    if (!await _recorder.isRecording()) {
      final lastPath = _activeRecordingPath;
      _activeRecordingPath = null;
      return lastPath;
    }

    final savedPath = await _recorder.stop();
    final result = savedPath ?? _activeRecordingPath;
    _activeRecordingPath = null;
    return result;
  }

  /// Returns `true` if a voice clip is currently being recorded.
  Future<bool> isRecording() => _recorder.isRecording();

  /// Deletes a locally saved voice clip file if it exists on disk.
  Future<void> deleteClip(String path) async {
    if (path.isEmpty) return;
    final file = File(path);
    if (await file.exists()) {
      await file.delete();
    }
  }

  /// Plays the reminder's recorded voice clip if [audioFilePath] exists on disk;
  /// otherwise falls back to Bangla (`bn-BD`) TTS speaking [fallbackTitle].
  Future<void> playReminderAudio({
    String? audioFilePath,
    required String fallbackTitle,
  }) async {
    await stopPlayback();

    if (audioFilePath != null && audioFilePath.isNotEmpty) {
      final clipFile = File(audioFilePath);
      if (await clipFile.exists()) {
        await _player.setFilePath(audioFilePath);
        await _player.play();
        return;
      }
    }

    await _configureTts();
    final spokenText = fallbackTitle.trim();
    if (spokenText.isNotEmpty) {
      await _tts.speak(spokenText);
    }
  }

  /// Stops any active voice-clip playback or TTS speech.
  Future<void> stopPlayback() async {
    if (_player.playing) {
      await _player.stop();
    }
    await _tts.stop();
  }

  Future<void> _configureTts() async {
    if (_ttsConfigured) return;
    await _tts.setLanguage(_banglaLocale);
    await _tts.setSpeechRate(0.48);
    await _tts.setVolume(1.0);
    await _tts.setPitch(1.0);
    _ttsConfigured = true;
  }

  /// Releases recorder, audio player, and TTS resources.
  Future<void> dispose() async {
    await stopPlayback();
    await _player.dispose();
    await _recorder.dispose();
  }
}
