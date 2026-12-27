/// Phase of Koshira-style Voice Activity Detection (VAD) auto-stop in Train Voice.
enum TrainVoiceVadPhase {
  idle,
  waitingForSpeech,
  speechDetected,
  silenceAfterSpeech,
  autoStoppedSilence,
  autoStoppedMaxDuration,
}

/// Pure, deterministic Voice Activity Detection (VAD) controller for
/// effortless `Train Voice` recording:
/// 1. Waits for speech onset FIRST — never auto-stops during the natural pause
///    before the contributor begins speaking.
/// 2. Once speech onset is detected, automatically stops after
///    [silenceStopDuration] (~1.7s) of continuous silence.
/// 3. Enforces a hard safety cap ([maxRecordingDuration], default 11s) so a
///    recording never runs indefinitely in a noisy room.
class TrainVoiceAutoStopController {
  final double speechThresholdDb;
  final double silenceThresholdDb;
  final Duration silenceStopDuration;
  final Duration maxRecordingDuration;

  TrainVoiceVadPhase _phase = TrainVoiceVadPhase.idle;
  bool _hasDetectedSpeech = false;
  DateTime? _startedAt;
  DateTime? _silenceStartedAt;

  TrainVoiceAutoStopController({
    this.speechThresholdDb = -34.0,
    this.silenceThresholdDb = -38.0,
    this.silenceStopDuration = const Duration(milliseconds: 1700),
    this.maxRecordingDuration = const Duration(seconds: 11),
  });

  TrainVoiceVadPhase get phase => _phase;
  bool get hasDetectedSpeech => _hasDetectedSpeech;
  bool get shouldAutoStop =>
      _phase == TrainVoiceVadPhase.autoStoppedSilence ||
      _phase == TrainVoiceVadPhase.autoStoppedMaxDuration;

  void start({DateTime? now}) {
    _startedAt = now ?? DateTime.now();
    _silenceStartedAt = null;
    _hasDetectedSpeech = false;
    _phase = TrainVoiceVadPhase.waitingForSpeech;
  }

  void reset() {
    _startedAt = null;
    _silenceStartedAt = null;
    _hasDetectedSpeech = false;
    _phase = TrainVoiceVadPhase.idle;
  }

  /// Feeds a live microphone amplitude sample in dBFS (e.g., `-60.0` quiet room
  /// to `-5.0` loud speech) and returns `true` if recording should auto-stop.
  bool feedAmplitudeDb(double? amplitudeDb, {DateTime? now}) {
    if (_phase == TrainVoiceVadPhase.idle || _startedAt == null) return false;
    if (shouldAutoStop) return true;

    final ts = now ?? DateTime.now();

    // Hard safety cap (10–12s max per word/phrase)
    if (ts.difference(_startedAt!) >= maxRecordingDuration) {
      _phase = TrainVoiceVadPhase.autoStoppedMaxDuration;
      return true;
    }

    if (amplitudeDb == null || amplitudeDb.isNaN) {
      return false;
    }

    if (!_hasDetectedSpeech) {
      // Wait patiently for speech onset — do NOT stop during leading pause!
      if (amplitudeDb >= speechThresholdDb) {
        _hasDetectedSpeech = true;
        _silenceStartedAt = null;
        _phase = TrainVoiceVadPhase.speechDetected;
      }
      return false;
    }

    // Speech already started: monitor for continuous silence
    if (amplitudeDb >= silenceThresholdDb) {
      // Still speaking -> reset trailing silence timer
      _silenceStartedAt = null;
      _phase = TrainVoiceVadPhase.speechDetected;
      return false;
    }

    _silenceStartedAt ??= ts;
    _phase = TrainVoiceVadPhase.silenceAfterSpeech;
    if (ts.difference(_silenceStartedAt!) >= silenceStopDuration) {
      _phase = TrainVoiceVadPhase.autoStoppedSilence;
      return true;
    }
    return false;
  }
}
