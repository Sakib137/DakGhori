import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

import 'audio_service.dart';

/// Output of a completed voice capture session.
class SttSessionResult {
  const SttSessionResult({
    required this.transcript,
    this.audioFilePath,
  });

  final String transcript;
  final String? audioFilePath;
}

/// Offline-first Speech-to-Text service configured for `bn_BD` with an Android
/// mic-contention guard so `SpeechRecognizer` always receives clean audio.
class SttService {
  SttService({
    SpeechToText? speechToText,
    this.audioService,
  }) : _speech = speechToText ?? SpeechToText();

  static const String preferredLocaleId = 'bn_BD';

  final SpeechToText _speech;
  final AudioService? audioService;

  final StreamController<String> _transcriptController =
      StreamController<String>.broadcast();
  final StreamController<bool> _listeningController =
      StreamController<bool>.broadcast();
  final StreamController<double> _soundLevelController =
      StreamController<double>.broadcast();
  final StreamController<String?> _errorController =
      StreamController<String?>.broadcast();

  bool _initialized = false;
  bool _isListening = false;
  bool _recordingActive = false;
  String _currentTranscript = '';
  String? _resolvedLocaleId;
  String? _pendingClipPath;
  void Function(SttSessionResult result)? _onFinalResult;

  /// Live partial and final speech transcripts.
  Stream<String> get transcriptStream => _transcriptController.stream;

  /// Emits `true` while listening and `false` when stopped or idle.
  Stream<bool> get listeningStream => _listeningController.stream;

  /// Emits microphone sound levels (dB) for driving waveform animations.
  Stream<double> get soundLevelStream => _soundLevelController.stream;

  /// Emits non-fatal error messages (or `null` when cleared).
  Stream<String?> get errorStream => _errorController.stream;

  bool get isListening => _isListening;
  String get currentTranscript => _currentTranscript;
  String? get resolvedLocaleId => _resolvedLocaleId;

  /// On Android, starting `AudioRecorder` concurrently with `SpeechRecognizer`
  /// silently steals microphone audio on most devices without throwing an
  /// exception, causing `SpeechRecognizer` to receive silence and fail with
  /// `error_speech_timeout`. Keep mic exclusive to STT on Android and rely on
  /// `flutter_tts` (`bn-BD`) fallback for alarm playback.
  static bool get supportsConcurrentRecording =>
      !kIsWeb && defaultTargetPlatform != TargetPlatform.android;

  /// Requests microphone permission, initializes [SpeechToText], and resolves
  /// the `bn_BD` locale (falling back to device default if unavailable).
  Future<bool> initialize() async {
    if (_initialized) return true;

    final micStatus = await Permission.microphone.request();
    if (!micStatus.isGranted) {
      _emitError('Microphone permission is required for voice reminders.');
      return false;
    }

    final available = await _speech.initialize(
      onStatus: _handleStatus,
      onError: _handleError,
    );

    if (!available) {
      _emitError('Speech recognition is unavailable on this device.');
      return false;
    }

    try {
      final locales = await _speech.locales();
      _resolvedLocaleId = _pickPreferredLocale(locales);
    } catch (e) {
      debugPrint('SttService: failed to query locales, using default ($e)');
      _resolvedLocaleId = null;
    }

    _initialized = true;
    return true;
  }

  /// Starts live speech recognition (`bn_BD` when available).
  ///
  /// **Mic Contention Guard:** On Android, concurrent `AudioRecorder` capture is
  /// skipped so `SpeechRecognizer` keeps exclusive mic access and never starves
  /// with `error_speech_timeout`. On platforms supporting concurrent capture,
  /// any mic-busy exception is caught cleanly so STT never crashes.
  Future<bool> startListening({
    bool recordVoiceClip = true,
    void Function(SttSessionResult result)? onFinalResult,
  }) async {
    final ready = await initialize();
    if (!ready) return false;

    // Ensure any previous session is cleanly reset before starting a new one.
    if (_speech.isListening) {
      try {
        await _speech.cancel();
      } catch (_) {}
    }

    _currentTranscript = '';
    _pendingClipPath = null;
    _recordingActive = false;
    _onFinalResult = onFinalResult;
    _emitError(null);
    _emitTranscript('');
    _setListening(true);

    try {
      await _speech.listen(
        onResult: _handleResult,
        onSoundLevelChange: (level) {
          if (!_soundLevelController.isClosed) {
            _soundLevelController.add(level);
          }
        },
        listenOptions: SpeechListenOptions(
          localeId: _resolvedLocaleId,
          partialResults: true,
          cancelOnError: false,
          listenMode: ListenMode.confirmation,
          listenFor: const Duration(seconds: 30),
          pauseFor: const Duration(seconds: 5),
        ),
      );
    } catch (e) {
      debugPrint('SttService: failed to start STT ($e)');
      _setListening(false);
      _emitError('Could not start speech recognition.');
      return false;
    }

    // Mic Contention Guard: only attempt concurrent recording when safe.
    if (recordVoiceClip &&
        supportsConcurrentRecording &&
        audioService != null) {
      await _tryStartConcurrentRecording();
    }

    return true;
  }

  /// Stops listening and any concurrent voice-clip recording, returning the
  /// final transcript and saved clip path (if concurrent recording succeeded).
  Future<SttSessionResult> stopListening() async {
    _onFinalResult = null;
    if (_speech.isListening) {
      try {
        await _speech.stop();
      } catch (e) {
        debugPrint('SttService: error stopping STT ($e)');
      }
    }

    final clipPath = await _stopConcurrentRecording();
    _setListening(false);

    return SttSessionResult(
      transcript: _currentTranscript.trim(),
      audioFilePath: clipPath,
    );
  }

  /// Cancels the active listening session and discards any recorded clip.
  Future<void> cancelListening() async {
    _onFinalResult = null;
    if (_speech.isListening) {
      try {
        await _speech.cancel();
      } catch (e) {
        debugPrint('SttService: error cancelling STT ($e)');
      }
    }

    final clipPath = await _stopConcurrentRecording();
    if (clipPath != null && audioService != null) {
      try {
        await audioService!.deleteClip(clipPath);
      } catch (e) {
        debugPrint('SttService: failed deleting cancelled clip ($e)');
      }
    }

    _currentTranscript = '';
    _setListening(false);
  }

  /// Translates raw Android/iOS speech recognizer error codes into clear,
  /// human-friendly guidance.
  static String formatErrorMessage(String rawError) {
    final code = rawError.toLowerCase().trim();
    if (code.contains('speech_timeout') || code.contains('no_match')) {
      return 'No speech heard. Tap the mic and speak clearly (or type instead).';
    }
    if (code.contains('network')) {
      return 'Speech recognizer needs internet or offline Bangla voice pack.';
    }
    if (code.contains('busy')) {
      return 'Microphone is busy. Wait a moment and tap Try Again.';
    }
    if (code.contains('audio')) {
      return 'Could not access microphone audio. Please try again.';
    }
    if (code.contains('permission')) {
      return 'Microphone permission is required for voice reminders.';
    }
    return 'Could not recognize speech. Tap Try Again or type instead.';
  }

  Future<void> _tryStartConcurrentRecording() async {
    try {
      final path = await audioService?.startRecording();
      if (path != null) {
        _pendingClipPath = path;
        _recordingActive = true;
      }
    } catch (e) {
      debugPrint(
        'SttService: concurrent AudioRecorder skipped due to mic contention ($e)',
      );
      _recordingActive = false;
      _pendingClipPath = null;
    }
  }

  Future<String?> _stopConcurrentRecording() async {
    if (!_recordingActive || audioService == null) {
      _pendingClipPath = null;
      return null;
    }

    _recordingActive = false;
    try {
      final saved = await audioService!.stopRecording();
      final result = saved ?? _pendingClipPath;
      _pendingClipPath = null;
      return result;
    } catch (e) {
      debugPrint('SttService: concurrent recorder stop failed ($e)');
      _pendingClipPath = null;
      return null;
    }
  }

  void _handleResult(SpeechRecognitionResult result) {
    _currentTranscript = result.recognizedWords;
    _emitTranscript(_currentTranscript);

    if (result.finalResult) {
      unawaited(_finishOnFinalResult());
    }
  }

  Future<void> _finishOnFinalResult() async {
    final callback = _onFinalResult;
    _onFinalResult = null;
    final clipPath = await _stopConcurrentRecording();
    _setListening(false);
    callback?.call(
      SttSessionResult(
        transcript: _currentTranscript.trim(),
        audioFilePath: clipPath,
      ),
    );
  }

  void _handleStatus(String status) {
    if (status == SpeechToText.listeningStatus) {
      _setListening(true);
    } else if (status == SpeechToText.notListeningStatus) {
      // Do NOT fire `_finishOnFinalResult()` yet — on Android, `notListening`
      // often arrives milliseconds BEFORE the final `onResult(finalResult: true)`.
      _setListening(false);
    } else if (status == SpeechToText.doneStatus) {
      if (_onFinalResult != null) {
        unawaited(_finishOnFinalResult());
      } else {
        _setListening(false);
      }
    }
  }

  void _handleError(SpeechRecognitionError error) {
    debugPrint(
      'SttService error: ${error.errorMsg} (permanent: ${error.permanent})',
    );

    // If partial speech was already recognized before timeout/no-match,
    // salvage and deliver it rather than failing the user's capture!
    if (_currentTranscript.trim().isNotEmpty && _onFinalResult != null) {
      unawaited(_finishOnFinalResult());
      return;
    }

    if (error.permanent) {
      _onFinalResult = null;
      unawaited(_stopConcurrentRecording());
      _setListening(false);
      _emitError(formatErrorMessage(error.errorMsg));
    }
  }

  String? _pickPreferredLocale(List<LocaleName> locales) {
    for (final locale in locales) {
      final normalized = locale.localeId.replaceAll('-', '_').toLowerCase();
      if (normalized == 'bn_bd') return locale.localeId;
    }
    for (final locale in locales) {
      final normalized = locale.localeId.replaceAll('-', '_').toLowerCase();
      if (normalized.startsWith('bn')) return locale.localeId;
    }
    return null;
  }

  void _setListening(bool value) {
    _isListening = value;
    if (!_listeningController.isClosed) {
      _listeningController.add(value);
    }
  }

  void _emitTranscript(String text) {
    if (!_transcriptController.isClosed) {
      _transcriptController.add(text);
    }
  }

  void _emitError(String? message) {
    if (!_errorController.isClosed) {
      _errorController.add(message);
    }
  }

  Future<void> dispose() async {
    await cancelListening();
    await _transcriptController.close();
    await _listeningController.close();
    await _soundLevelController.close();
    await _errorController.close();
  }
}
