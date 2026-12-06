import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/services/stt_service.dart';
import '../../settings/providers/settings_provider.dart';
import '../providers/reminders_providers.dart';
import 'quick_text_sheet.dart';

/// Sentinel result returned when the user chooses to switch to keyboard input
/// from the Voice Capture Sheet.
class SwitchToKeyboardSignal {
  const SwitchToKeyboardSignal();
}

/// Instant-listening (`bn_BD`) voice capture modal with animated waveform pulse
/// and live partial transcript display.
class VoiceCaptureSheet extends ConsumerStatefulWidget {
  const VoiceCaptureSheet({super.key});

  @override
  ConsumerState<VoiceCaptureSheet> createState() => _VoiceCaptureSheetState();
}

class _VoiceCaptureSheetState extends ConsumerState<VoiceCaptureSheet>
    with SingleTickerProviderStateMixin {
  late final SttService _sttService;
  late final AnimationController _pulseController;
  StreamSubscription<String>? _transcriptSub;
  StreamSubscription<bool>? _listeningSub;
  StreamSubscription<double>? _soundLevelSub;
  StreamSubscription<String?>? _errorSub;

  String _transcript = '';
  bool _isListening = false;
  double _soundLevel = 0.0;
  String? _errorMessage;
  bool _completed = false;

  @override
  void initState() {
    super.initState();
    _sttService = ref.read(sttServiceProvider);
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_beginListening());
    });
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _transcriptSub?.cancel();
    _listeningSub?.cancel();
    _soundLevelSub?.cancel();
    _errorSub?.cancel();
    if (!_completed) {
      unawaited(_sttService.cancelListening());
    }
    super.dispose();
  }

  Future<void> _beginListening() async {
    final stt = ref.read(sttServiceProvider);

    _transcriptSub?.cancel();
    _listeningSub?.cancel();
    _soundLevelSub?.cancel();
    _errorSub?.cancel();

    _transcriptSub = stt.transcriptStream.listen((text) {
      if (mounted) setState(() => _transcript = text);
    });
    _listeningSub = stt.listeningStream.listen((listening) {
      if (mounted) setState(() => _isListening = listening);
    });
    _soundLevelSub = stt.soundLevelStream.listen((level) {
      if (mounted) {
        setState(() {
          _soundLevel = level.clamp(0.0, 10.0);
        });
      }
    });
    _errorSub = stt.errorStream.listen((err) {
      if (mounted) setState(() => _errorMessage = err);
    });

    setState(() {
      _errorMessage = null;
      _transcript = '';
    });

    await stt.startListening(
      recordVoiceClip: SttService.supportsConcurrentRecording,
      onFinalResult: _handleSessionComplete,
    );
  }

  Future<void> _stopManually() async {
    if (_completed) return;
    final stt = ref.read(sttServiceProvider);
    final result = await stt.stopListening();
    _handleSessionComplete(result);
  }

  void _handleSessionComplete(SttSessionResult result) {
    if (_completed || !mounted) return;
    final text = result.transcript.trim();
    if (text.isEmpty) {
      setState(() {
        _isListening = false;
        _errorMessage =
            'Didn\'t catch that. Tap the mic to try again or type instead.';
      });
      return;
    }

    _completed = true;
    final parser = ref.read(banglishParserProvider);
    final now = ref.read(clockNowProvider)();
    final anchors = ref.read(timeAnchorConfigProvider);
    final prayerTimes = ref.read(todayPrayerTimesProvider);
    final parsed = parser.parse(
      text,
      now: now,
      anchors: anchors,
      prayerTimes: prayerTimes,
    );

    Navigator.of(context).pop(
      CapturePayload(
        items: parsed,
        audioFilePath: result.audioFilePath,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final stt = ref.watch(sttServiceProvider);
    final strings = ref.watch(appStringsProvider);

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: colorScheme.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  _isListening ? strings.listening : strings.voiceReminder,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    stt.resolvedLocaleId ?? SttService.preferredLocaleId,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colorScheme.onPrimaryContainer,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            AnimatedBuilder(
              animation: _pulseController,
              builder: (context, child) {
                final boost = _isListening
                    ? (_pulseController.value * 0.16) + (_soundLevel * 0.02)
                    : 0.0;
                return Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(
                      width: 112 * (1 + boost),
                      height: 112 * (1 + boost),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.accent.withValues(
                          alpha: _isListening ? 0.16 : 0.06,
                        ),
                      ),
                    ),
                    Container(
                      width: 84 * (1 + boost * 0.6),
                      height: 84 * (1 + boost * 0.6),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.accent.withValues(
                          alpha: _isListening ? 0.28 : 0.12,
                        ),
                      ),
                    ),
                    child!,
                  ],
                );
              },
              child: GestureDetector(
                onTap: _isListening ? _stopManually : _beginListening,
                child: Container(
                  width: 68,
                  height: 68,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.accent,
                  ),
                  child: Icon(
                    _isListening ? Icons.stop_rounded : Icons.mic_rounded,
                    size: 32,
                    color: const Color(0xFF1E1B08),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52),
              child: Center(
                child: Text(
                  _transcript.isNotEmpty
                      ? _transcript
                      : (_errorMessage ??
                            'মুখে বলুন — e.g. "kal sokale gas bill dite hobe"'),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: _transcript.isNotEmpty
                        ? colorScheme.onSurface
                        : colorScheme.onSurfaceVariant,
                    fontWeight: _transcript.isNotEmpty
                        ? FontWeight.w600
                        : FontWeight.w400,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                TextButton.icon(
                  onPressed: () {
                    _completed = true;
                    unawaited(ref.read(sttServiceProvider).cancelListening());
                    Navigator.of(context).pop(const SwitchToKeyboardSignal());
                  },
                  icon: const Icon(Icons.keyboard_rounded, size: 18),
                  label: Text(strings.typeInstead),
                ),
                const SizedBox(width: 12),
                FilledButton.icon(
                  onPressed: _isListening ? _stopManually : _beginListening,
                  icon: Icon(
                    _isListening ? Icons.stop_rounded : Icons.mic_rounded,
                    size: 18,
                  ),
                  label: Text(_isListening ? strings.stop : strings.tryAgain),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
