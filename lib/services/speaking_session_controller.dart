import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:record/record.dart';

import '../utils/speech_grader.dart';
import '../utils/vad_state_machine.dart';
import 'whisper_isolate_engine.dart';
import 'whisper_model_manager.dart';

enum SpeakingSessionState {
  /// Active learning language does not have a verified offline ASR model yet.
  unsupportedLanguage,

  /// Optional multilingual Whisper model is not downloaded yet.
  modelNotDownloaded,

  /// Waiting for user to grant microphone permission (one tap).
  needsPermission,

  /// Loading the Whisper ONNX model inside the persistent background isolate.
  loadingModel,

  /// Hands-free mic is armed and waiting for the user to start speaking.
  armed,

  /// User is actively speaking; live partial decodes turn words green.
  speaking,

  /// Silence detected (~1.2s); running final Whisper pass.
  finalizing,

  /// Passed (>= 80% word match) — auto-advance triggered!
  passed,

  /// Finished speaking below threshold; missed words highlighted soft amber.
  needsRetry,

  /// Hardware / audio error with graceful recovery.
  error,
}

/// Thin abstraction over `record`'s `AudioRecorder` so tests can inject fake
/// PCM streams without needing Android audio hardware.
abstract class PcmAudioSource {
  Future<bool> hasPermission();
  Future<Stream<Uint8List>> startPcm16Stream({int sampleRate = 16000});
  Future<void> stop();
  Future<void> dispose();
}

class RecordPcmAudioSource implements PcmAudioSource {
  final AudioRecorder _recorder = AudioRecorder();

  @override
  Future<bool> hasPermission() async {
    try {
      return await _recorder.hasPermission();
    } catch (_) {
      return false;
    }
  }

  @override
  Future<Stream<Uint8List>> startPcm16Stream({int sampleRate = 16000}) {
    return _recorder.startStream(
      RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: sampleRate,
        numChannels: 1,
        autoGain: true,
        echoCancel: true,
        noiseSuppress: true,
      ),
    );
  }

  @override
  Future<void> stop() async {
    try {
      if (await _recorder.isRecording()) {
        await _recorder.stop();
      }
    } catch (_) {}
  }

  @override
  Future<void> dispose() async {
    try {
      await _recorder.dispose();
    } catch (_) {}
  }
}

/// Hands-free speaking exercise session coordinator:
/// - Streams 16kHz mono PCM audio from the mic.
/// - Runs [AutoVadController] for automatic speech onset + 1.2s silence stop.
/// - Keeps a ~320ms pre-roll buffer so initial syllables are never clipped.
/// - Dispatches live partial & final decodes to the persistent Whisper isolate.
/// - Updates [SpeechGradeResult] in real time for live green word highlighting
///   and triggers instant auto-advance as soon as the >=80% threshold is met.
class SpeakingSessionController extends ChangeNotifier {
  static const int sampleRate = 16000;
  static const int _preRollMaxSamples = 5120; // 320 ms at 16kHz

  final WhisperModelManager modelManager;
  final WhisperTranscriber transcriber;
  final PcmAudioSource audioSource;
  final AutoVadController vad;
  final double passThreshold;
  final Future<void> Function()? beforeMicStart;
  final void Function(SpeechGradeResult result, String transcript)? onAutoPassed;

  String _targetSentence = '';
  SpeakingSessionState _state = SpeakingSessionState.modelNotDownloaded;
  SpeechGradeResult _gradeResult = const SpeechGradeResult(
    words: [],
    matchedCount: 0,
    totalWords: 0,
    matchRatio: 0.0,
    passed: false,
    passThreshold: SpeechGrader.defaultPassThreshold,
    normalizedTranscript: '',
  );
  String _liveTranscript = '';
  double _micLevel = 0.0;
  String? _errorMessage;

  StreamSubscription<Uint8List>? _audioSub;
  final List<double> _preRoll = [];
  final List<double> _utteranceSamples = [];
  bool _partialInFlight = false;
  bool _isFinalizing = false;
  bool _disposed = false;
  int _sessionGeneration = 0;

  SpeakingSessionController({
    required this.modelManager,
    required this.transcriber,
    PcmAudioSource? audioSource,
    AutoVadController? vad,
    this.passThreshold = SpeechGrader.defaultPassThreshold,
    this.beforeMicStart,
    this.onAutoPassed,
  })  : audioSource = audioSource ?? RecordPcmAudioSource(),
        vad = vad ?? AutoVadController();

  SpeakingSessionState get state => _state;
  SpeechGradeResult get gradeResult => _gradeResult;
  String get liveTranscript => _liveTranscript;
  double get micLevel => _micLevel;
  String? get errorMessage => _errorMessage;
  String get targetSentence => _targetSentence;
  bool get isHandsFreeActive =>
      _state == SpeakingSessionState.armed ||
      _state == SpeakingSessionState.speaking;

  /// Arms a new target sentence for [languageCode] (dynamically configured
  /// from the Speech Capability Registry — never hardcoded to Spanish!).
  Future<void> startForTarget(
    String targetSentence, {
    String? languageCode = 'es',
    WhisperModelTier? preferredTier,
    bool requestPermissionIfNeeded = true,
  }) async {
    final gen = ++_sessionGeneration;
    await _stopRecordingOnly();

    _targetSentence = targetSentence.trim();
    _liveTranscript = '';
    _errorMessage = null;
    _micLevel = 0.0;
    _preRoll.clear();
    _utteranceSamples.clear();
    _partialInFlight = false;
    _isFinalizing = false;
    _gradeResult = SpeechGrader.grade(
      transcript: '',
      targetSentence: _targetSentence,
      isFinal: false,
      passThreshold: passThreshold,
    );

    final langCode = languageCode?.trim().toLowerCase() ?? '';
    if (langCode.isEmpty ||
        !WhisperIsolateEngine.whisperSupportedLanguageCodes
            .contains(langCode)) {
      _setState(SpeakingSessionState.unsupportedLanguage);
      return;
    }

    final paths =
        await modelManager.getInstalledPaths(preferredTier: preferredTier);
    if (_disposed || gen != _sessionGeneration) return;

    if (paths == null) {
      _setState(SpeakingSessionState.modelNotDownloaded);
      return;
    }

    if (!transcriber.isReady || transcriber.activeLanguageCode != langCode) {
      _setState(SpeakingSessionState.loadingModel);
      try {
        await transcriber.ensureInitialized(paths, languageCode: langCode);
      } catch (e) {
        if (_disposed || gen != _sessionGeneration) return;
        _errorMessage = 'Could not load offline Whisper engine: $e';
        _setState(SpeakingSessionState.error);
        return;
      }
      if (_disposed || gen != _sessionGeneration) return;
    }

    if (requestPermissionIfNeeded) {
      final hasPerm = await audioSource.hasPermission();
      if (_disposed || gen != _sessionGeneration) return;
      if (!hasPerm) {
        _setState(SpeakingSessionState.needsPermission);
        return;
      }
    }

    await _armHandsFreeMic(gen);
  }

  /// Re-arms the mic after a retry or permission grant.
  Future<void> retry({
    String? languageCode,
    WhisperModelTier? preferredTier,
  }) async {
    await startForTarget(
      _targetSentence,
      languageCode: languageCode ?? transcriber.activeLanguageCode ?? 'es',
      preferredTier: preferredTier,
      requestPermissionIfNeeded: true,
    );
  }

  Future<void> _armHandsFreeMic(int gen) async {
    try {
      await beforeMicStart?.call();
      if (_disposed || gen != _sessionGeneration) return;

      vad.arm();
      _preRoll.clear();
      _utteranceSamples.clear();
      _liveTranscript = '';
      _partialInFlight = false;
      _isFinalizing = false;
      _errorMessage = null;

      final stream = await audioSource.startPcm16Stream(sampleRate: sampleRate);
      if (_disposed || gen != _sessionGeneration) {
        await audioSource.stop();
        return;
      }

      _setState(SpeakingSessionState.armed);

      _audioSub = stream.listen(
        (bytes) => _onAudioChunk(bytes, gen),
        onError: (Object err) {
          if (_disposed || gen != _sessionGeneration) return;
          _errorMessage = 'Microphone stream interrupted: $err';
          _setState(SpeakingSessionState.error);
        },
      );
    } catch (e) {
      if (_disposed || gen != _sessionGeneration) return;
      _errorMessage = 'Could not access microphone: $e';
      _setState(SpeakingSessionState.needsPermission);
    }
  }

  void _onAudioChunk(Uint8List bytes, int gen) {
    if (_disposed || gen != _sessionGeneration || _isFinalizing) return;
    if (bytes.length < 2) return;

    final samples = AutoVadController.pcm16BytesToFloat32(bytes);
    if (samples.isEmpty) return;

    final durationMs = ((samples.length * 1000) / sampleRate).round().clamp(1, 5000);
    final rms = AutoVadController.computeRms(samples);
    final prevPhase = vad.phase;
    final event = vad.processChunk(rms: rms, chunkDurationMs: durationMs);
    _micLevel = vad.lastNormalizedLevel;

    if (prevPhase == VadPhase.armed && vad.phase == VadPhase.armed) {
      // Maintain rolling pre-speech buffer so initial syllables are preserved
      _preRoll.addAll(samples);
      if (_preRoll.length > _preRollMaxSamples) {
        _preRoll.removeRange(0, _preRoll.length - _preRollMaxSamples);
      }
      _safeNotify();
      return;
    }

    if (event == VadEvent.speechStarted) {
      _utteranceSamples
        ..clear()
        ..addAll(_preRoll)
        ..addAll(samples);
      _preRoll.clear();
      _setState(SpeakingSessionState.speaking);
      return;
    }

    if (vad.phase == VadPhase.speaking ||
        vad.phase == VadPhase.silencePending ||
        vad.phase == VadPhase.finalizing) {
      _utteranceSamples.addAll(samples);
    }

    if (event == VadEvent.requestPartialDecode) {
      _runPartialDecode(gen);
    } else if (event == VadEvent.autoStopFinal) {
      _finalizeUtterance(gen);
    } else {
      _safeNotify();
    }
  }

  Future<void> _runPartialDecode(int gen) async {
    if (_partialInFlight || _isFinalizing || _utteranceSamples.length < 4000) {
      return;
    }
    _partialInFlight = true;
    final snapshot = Float32List.fromList(_utteranceSamples);
    try {
      final text = await transcriber.transcribe(snapshot, sampleRate: sampleRate);
      if (_disposed || gen != _sessionGeneration || _isFinalizing) return;
      if (text.isNotEmpty) {
        _liveTranscript = text;
        _gradeResult = SpeechGrader.grade(
          transcript: text,
          targetSentence: _targetSentence,
          isFinal: false,
          passThreshold: passThreshold,
        );

        // Instant Auto-Advance as soon as the learner hits >= 80% matched words!
        if (_gradeResult.passed) {
          _isFinalizing = true;
          _gradeResult = SpeechGrader.grade(
            transcript: text,
            targetSentence: _targetSentence,
            isFinal: true,
            passThreshold: passThreshold,
          );
          await _stopRecordingOnly();
          if (_disposed || gen != _sessionGeneration) return;
          _setState(SpeakingSessionState.passed);
          onAutoPassed?.call(_gradeResult, _liveTranscript);
          return;
        }
        _safeNotify();
      }
    } catch (e) {
      debugPrint('Partial Whisper decode notice: $e');
    } finally {
      _partialInFlight = false;
    }
  }

  Future<void> _finalizeUtterance(int gen) async {
    if (_isFinalizing) return;
    _isFinalizing = true;
    _setState(SpeakingSessionState.finalizing);

    await _stopRecordingOnly();
    if (_disposed || gen != _sessionGeneration) return;

    final snapshot = Float32List.fromList(_utteranceSamples);
    String finalText = _liveTranscript;

    if (snapshot.length >= 2400) {
      try {
        final decoded =
            await transcriber.transcribe(snapshot, sampleRate: sampleRate);
        if (decoded.isNotEmpty) {
          finalText = decoded;
        }
      } catch (e) {
        debugPrint('Final Whisper decode notice: $e');
      }
    }

    if (_disposed || gen != _sessionGeneration) return;

    _liveTranscript = finalText;
    _gradeResult = SpeechGrader.grade(
      transcript: finalText,
      targetSentence: _targetSentence,
      isFinal: true,
      passThreshold: passThreshold,
    );

    if (_gradeResult.passed) {
      _setState(SpeakingSessionState.passed);
      onAutoPassed?.call(_gradeResult, _liveTranscript);
    } else {
      _setState(SpeakingSessionState.needsRetry);
    }
  }

  Future<void> stopSession() async {
    _sessionGeneration++;
    _isFinalizing = false;
    _partialInFlight = false;
    await _stopRecordingOnly();
    vad.reset();
    _micLevel = 0.0;
    _safeNotify();
  }

  Future<void> _stopRecordingOnly() async {
    final sub = _audioSub;
    _audioSub = null;
    vad.stop();
    _micLevel = 0.0;
    await audioSource.stop();
    if (sub != null) {
      unawaited(sub.cancel());
    }
  }

  void _setState(SpeakingSessionState next) {
    _state = next;
    _safeNotify();
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _sessionGeneration++;
    _audioSub?.cancel();
    _audioSub = null;
    audioSource.stop();
    audioSource.dispose();
    super.dispose();
  }
}
