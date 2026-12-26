import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../models/language_models.dart';
import 'audio_playback_engine.dart';
import 'sherpa_tts_engine.dart';
import 'tts_model_manager.dart';
import 'whisper_isolate_engine.dart';
import 'whisper_model_manager.dart';

enum AudioPlaybackSource {
  nativeRecording,
  audioPackClip,
  offlineSherpaTts,
  androidSystemTts,
  onlineTts,
  unavailable,
}

class AudioPlaybackResult {
  final bool played;
  final AudioPlaybackSource source;
  final String message;
  final TtsVoiceModelSpec? downloadableVoice;

  const AudioPlaybackResult({
    required this.played,
    required this.source,
    this.message = '',
    this.downloadableVoice,
  });

  static const AudioPlaybackResult unavailableDefault = AudioPlaybackResult(
    played: false,
    source: AudioPlaybackSource.unavailable,
    message: 'Pronunciation audio is not available for this lesson yet.',
  );
}

/// Injectable Android/device TTS backend so unit & widget tests can verify
/// strict language-availability checks and zero wrong-language fallback.
abstract class SystemTtsBackend {
  Future<void> init();
  Future<bool> isLanguageAvailable(String locale);
  Future<void> setLanguage(String locale);
  Future<void> setSpeechRate(double rate);
  Future<void> speak(String text);
  Future<void> stop();
}

class FlutterSystemTtsBackend implements SystemTtsBackend {
  final FlutterTts _tts = FlutterTts();

  @override
  Future<void> init() async {
    await _tts.awaitSpeakCompletion(true);
    await _tts.setVolume(1.0);
    await _tts.setPitch(1.0);
  }

  @override
  Future<bool> isLanguageAvailable(String locale) async {
    final avail = await _tts.isLanguageAvailable(locale);
    return avail == true || avail == 1;
  }

  @override
  Future<void> setLanguage(String locale) async {
    await _tts.setLanguage(locale);
  }

  @override
  Future<void> setSpeechRate(double rate) async {
    await _tts.setSpeechRate(rate);
  }

  @override
  Future<void> speak(String text) async {
    await _tts.speak(text);
  }

  @override
  Future<void> stop() async {
    await _tts.stop();
  }
}

/// Injectable self-recording backend for learner Repeat & Compare practice.
abstract class VoiceComparisonRecorder {
  Future<bool> hasPermission();
  Future<String> startRecording();
  Future<String?> stopRecording();
  Future<void> dispose();
}

class DeviceVoiceComparisonRecorder implements VoiceComparisonRecorder {
  AudioRecorder? _recorder;
  String? _currentPath;

  AudioRecorder _ensureRecorder() => _recorder ??= AudioRecorder();

  @override
  Future<bool> hasPermission() => _ensureRecorder().hasPermission();

  @override
  Future<String> startRecording() async {
    final tmp = await getTemporaryDirectory();
    final path = p.join(
      tmp.path,
      'lilon_self_compare_${DateTime.now().millisecondsSinceEpoch}.wav',
    );
    _currentPath = path;
    await _ensureRecorder().start(
      const RecordConfig(
        encoder: AudioEncoder.wav,
        sampleRate: 16000,
        numChannels: 1,
      ),
      path: path,
    );
    return path;
  }

  @override
  Future<String?> stopRecording() async {
    if (_recorder == null) return _currentPath;
    final stopped = await _recorder!.stop();
    return stopped ?? _currentPath;
  }

  @override
  Future<void> dispose() async {
    if (_recorder == null) return;
    await _recorder!.dispose();
    _recorder = null;
  }
}

/// Universal offline-first multilingual Audio Coordinator for LILON.
///
/// Strictly separates 4 independent subsystems:
/// 1. AUDIO PLAYBACK ENGINE ([AudioPlaybackEngine]) — native recordings, WAVs, user replay
/// 2. OFFLINE TTS ENGINE ([TtsModelManager] + [OfflineTtsSynthesizer] via `sherpa_onnx`)
/// 3. ANDROID SYSTEM TTS ([SystemTtsBackend] via `flutter_tts`)
/// 4. ASR ENGINE ([WhisperModelManager] + [WhisperTranscriber] via `sherpa_onnx`)
///
/// Playback Priority Chain (NEVER falls back to an unrelated language!):
///   1. Verified native-speaker recording (`audio.audioAvailable && audio.voiceVerified`)
///   2. Installed language-specific offline `sherpa-onnx` neural TTS voice
///   3. Strictly validated Android System TTS matching the exact active language
///   4. Optional online TTS (disabled by default for offline-first privacy)
///   5. Honest unavailable status: "Pronunciation audio is not available for this lesson yet."
class AudioService {
  static const List<double> supportedSpeeds = [0.75, 1.0, 1.25];

  final SystemTtsBackend _systemTts;
  final AudioPlaybackEngine playbackEngine;
  final TtsModelManager ttsModels;
  final OfflineTtsSynthesizer sherpaTts;
  final WhisperModelManager whisperModels;
  final WhisperTranscriber whisperEngine;
  final VoiceComparisonRecorder _comparisonRecorder;

  final ValueNotifier<bool> whisperInstalledNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<Set<WhisperModelTier>> installedTiersNotifier =
      ValueNotifier<Set<WhisperModelTier>>({});
  final ValueNotifier<Set<String>> installedTtsModelIdsNotifier =
      ValueNotifier<Set<String>>({});
  final ValueNotifier<bool> isAudioLoadingNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<double> playbackSpeedNotifier = ValueNotifier<double>(1.0);
  final ValueNotifier<bool> isRecordingComparisonNotifier =
      ValueNotifier<bool>(false);

  String _locale = 'es-MX';
  String _activeLanguageId = 'es';
  SpeechCapabilities? _activeCapabilities;
  bool _ttsInitialized = false;
  bool ttsEnabled = true;
  String? _lastComparisonRecordingPath;

  AudioService({
    SystemTtsBackend? systemTts,
    AudioPlaybackEngine? playbackEngine,
    TtsModelManager? ttsModels,
    OfflineTtsSynthesizer? sherpaTts,
    WhisperModelManager? whisperModels,
    WhisperTranscriber? whisperEngine,
    VoiceComparisonRecorder? comparisonRecorder,
  })  : _systemTts = systemTts ?? FlutterSystemTtsBackend(),
        playbackEngine = playbackEngine ?? AudioPlaybackEngine(),
        ttsModels = ttsModels ?? TtsModelManager(),
        sherpaTts = sherpaTts ?? SherpaOnnxTtsEngine(),
        whisperModels = whisperModels ?? WhisperModelManager(),
        whisperEngine = whisperEngine ?? WhisperIsolateEngine(),
        _comparisonRecorder =
            comparisonRecorder ?? DeviceVoiceComparisonRecorder();

  String get locale => _locale;
  String get activeLanguageId => _activeLanguageId;
  double get playbackSpeed => playbackSpeedNotifier.value;
  bool get isWhisperInstalled => whisperInstalledNotifier.value;
  Set<WhisperModelTier> get installedTiers => installedTiersNotifier.value;
  Set<String> get installedTtsModelIds => installedTtsModelIdsNotifier.value;
  String? get lastComparisonRecordingPath => _lastComparisonRecordingPath;

  void setPlaybackSpeed(double speed) {
    final clamped = speed.clamp(0.65, 1.35);
    playbackSpeedNotifier.value = clamped;
  }

  /// Synchronizes active language & speech capabilities whenever the user
  /// starts the app or switches courses.
  void setActiveCapabilities(SpeechCapabilities capabilities) {
    _activeCapabilities = capabilities;
    _activeLanguageId = capabilities.language;
    ttsEnabled = capabilities.hasAnyValidatedAudio;
    if (capabilities.ttsLocale != null && capabilities.ttsLocale!.isNotEmpty) {
      _locale = capabilities.ttsLocale!;
    }
  }

  Future<void> init({String locale = 'es-MX'}) async {
    _locale = locale;
    try {
      await _systemTts.init();
      await setLocale(locale);
      _ttsInitialized = true;
    } catch (e) {
      debugPrint('TTS init notice: $e');
    }
    await refreshWhisperStatus();
    await refreshTtsModelStatus();
  }

  Future<Set<String>> refreshTtsModelStatus() async {
    try {
      final ids = await ttsModels.listInstalledModelIds();
      installedTtsModelIdsNotifier.value = ids;
      return ids;
    } catch (_) {
      return installedTtsModelIdsNotifier.value;
    }
  }

  Future<InstalledTtsModelPaths> downloadTtsModel(
    TtsVoiceModelSpec spec, {
    void Function(TtsDownloadProgress progress)? onProgress,
  }) async {
    final paths = await ttsModels.downloadModel(spec, onProgress: onProgress);
    await refreshTtsModelStatus();
    return paths;
  }

  void cancelTtsDownload() {
    ttsModels.cancelDownload();
  }

  Future<void> deleteTtsModel(TtsVoiceModelSpec spec) async {
    if (sherpaTts.activeModelId == spec.modelId) {
      await sherpaTts.dispose();
    }
    await ttsModels.deleteModel(spec);
    await refreshTtsModelStatus();
  }

  Future<bool> refreshWhisperStatus() async {
    final tiers = <WhisperModelTier>{};
    for (final tier in WhisperModelTier.values) {
      if (await whisperModels.isModelInstalled(tier: tier)) {
        tiers.add(tier);
      }
    }
    installedTiersNotifier.value = tiers;
    final installed = tiers.isNotEmpty || await whisperModels.isModelInstalled();
    whisperInstalledNotifier.value = installed;
    return installed;
  }

  Future<void> downloadWhisperModel({
    WhisperModelTier tier = WhisperModelTier.tiny,
    String warmLanguageCode = 'es',
    void Function(WhisperDownloadProgress progress)? onProgress,
  }) async {
    final paths = await whisperModels.downloadModel(
      tier: tier,
      onProgress: onProgress,
    );
    await refreshWhisperStatus();
    if (WhisperIsolateEngine.whisperSupportedLanguageCodes
        .contains(warmLanguageCode)) {
      try {
        await whisperEngine.ensureInitialized(
          paths,
          languageCode: warmLanguageCode,
        );
      } catch (e) {
        debugPrint('Whisper warm-up notice: $e');
      }
    }
  }

  void cancelWhisperDownload() {
    whisperModels.cancelDownload();
  }

  Future<void> deleteWhisperModel({WhisperModelTier? tier}) async {
    await whisperEngine.dispose();
    await whisperModels.deleteModel(tier: tier);
    await refreshWhisperStatus();
  }

  /// Checks strictly whether Android TTS has a real voice for [locale].
  /// ONLY allows same-language regional pairing (e.g. es-MX <-> es-ES or
  /// ne-NP <-> ne). NEVER substitutes Hindi, Spanish, or English for another
  /// language!
  Future<bool> setLocale(String locale) async {
    _locale = locale;
    try {
      if (await _systemTts.isLanguageAvailable(locale)) {
        await _systemTts.setLanguage(locale);
        return true;
      }
      final baseLang = locale.split(RegExp(r'[-_]')).first.toLowerCase();
      if (baseLang == 'es') {
        final fallback = locale == 'es-MX' ? 'es-ES' : 'es-MX';
        if (await _systemTts.isLanguageAvailable(fallback)) {
          await _systemTts.setLanguage(fallback);
          return true;
        }
        if (await _systemTts.isLanguageAvailable('es')) {
          await _systemTts.setLanguage('es');
          return true;
        }
        return false;
      }
      if (baseLang == 'ne' ||
          baseLang == 'en' ||
          baseLang == 'hi' ||
          baseLang == 'zh') {
        if (await _systemTts.isLanguageAvailable(baseLang)) {
          await _systemTts.setLanguage(baseLang);
          return true;
        }
      }
      return false;
    } catch (e) {
      debugPrint('TTS setLocale notice: $e');
      return false;
    }
  }

  /// Universal 5-tier multilingual pronunciation playback interface.
  Future<AudioPlaybackResult> speakUniversal({
    required String text,
    String? languageId,
    SpeechCapabilities? capabilities,
    AudioClipMetadata? audioClip,
    double? speed,
    bool slow = false,
  }) async {
    final cleaned = text.trim();
    if (cleaned.isEmpty) {
      return AudioPlaybackResult.unavailableDefault;
    }

    final caps = capabilities ?? _activeCapabilities;
    final langId = languageId ?? caps?.language ?? _activeLanguageId;
    final effectiveSpeed = slow ? 0.75 : (speed ?? playbackSpeedNotifier.value);

    // Stop any previous audio so playback never overlaps
    await stopSpeaking();
    isAudioLoadingNotifier.value = true;

    try {
      // -----------------------------------------------------------------------
      // PRIORITY 1: Verified native-speaker recording OR pre-generated audio pack clip
      // -----------------------------------------------------------------------
      if (audioClip != null &&
          audioClip.audioAvailable &&
          audioClip.audioPath != null &&
          audioClip.audioPath!.isNotEmpty &&
          (audioClip.voiceVerified || audioClip.isSynthetic)) {
        final path = audioClip.audioPath!;
        try {
          if (path.startsWith('assets/')) {
            await playbackEngine.playBundledAsset(path, speed: effectiveSpeed);
          } else if (await File(path).exists()) {
            await playbackEngine.playLocalFile(path, speed: effectiveSpeed);
          } else {
            throw FileSystemException('Missing audio clip', path);
          }
          if (audioClip.voiceVerified && !audioClip.isSynthetic) {
            return const AudioPlaybackResult(
              played: true,
              source: AudioPlaybackSource.nativeRecording,
              message: 'Playing verified native recording',
            );
          }
          return AudioPlaybackResult(
            played: true,
            source: AudioPlaybackSource.audioPackClip,
            message:
                'Playing offline audio pack (${audioClip.ttsModel ?? "synthetic"} • awaiting native review)',
          );
        } catch (e) {
          debugPrint('Audio pack clip playback fallback notice: $e');
        }
      }

      // -----------------------------------------------------------------------
      // PRIORITY 2: Installed language-specific offline sherpa-onnx TTS voice
      // -----------------------------------------------------------------------
      final installedOfflineTts = await ttsModels.getInstalledModel(langId);
      if (installedOfflineTts != null) {
        try {
          final wavPath = await sherpaTts.synthesizeToWav(
            modelPaths: installedOfflineTts,
            text: cleaned,
            speed: effectiveSpeed,
          );
          await playbackEngine.playLocalFile(wavPath, speed: 1.0);
          return AudioPlaybackResult(
            played: true,
            source: AudioPlaybackSource.offlineSherpaTts,
            message: 'Offline neural voice (${installedOfflineTts.spec.displayName})',
          );
        } catch (e) {
          debugPrint('Offline sherpa-onnx TTS notice ($langId): $e');
        }
      }

      // -----------------------------------------------------------------------
      // PRIORITY 3: Strictly validated Android System TTS (exact language only!)
      // -----------------------------------------------------------------------
      final allowAndroidTts =
          caps?.androidTtsAvailable ?? (langId == 'es' && ttsEnabled);
      final targetLocale = caps?.ttsLocale ?? (langId == 'es' ? _locale : null);

      if (allowAndroidTts && targetLocale != null && targetLocale.isNotEmpty) {
        if (!_ttsInitialized) {
          try {
            await _systemTts.init();
            _ttsInitialized = true;
          } catch (_) {}
        }
        final localeAvailable = await setLocale(targetLocale);
        if (localeAvailable) {
          // Android flutter_tts normal speech rate is ~0.50; scale cleanly
          // across 0.75x (0.36), 1.0x (0.50), and 1.25x (0.62) without distortion.
          final androidRate = (0.50 * effectiveSpeed).clamp(0.30, 0.70);
          await _systemTts.setSpeechRate(androidRate);
          await _systemTts.speak(cleaned);
          return AudioPlaybackResult(
            played: true,
            source: AudioPlaybackSource.androidSystemTts,
            message: 'Android TTS ($targetLocale)',
          );
        }
      }

      // -----------------------------------------------------------------------
      // PRIORITY 4: Optional Online TTS (strictly off by default)
      // -----------------------------------------------------------------------
      // Intentionally not called automatically so LILON remains offline-first.

      // -----------------------------------------------------------------------
      // PRIORITY 5: Honest Unavailable Status (ZERO wrong-language fallback!)
      // -----------------------------------------------------------------------
      final downloadable = TtsModelManager.primarySpecForLanguage(langId);
      if (downloadable != null) {
        return AudioPlaybackResult(
          played: false,
          source: AudioPlaybackSource.unavailable,
          message:
              'Install the offline ${downloadable.displayName} (${downloadable.sizeLabel}) or enable Android $targetLocale voice to hear pronunciation.',
          downloadableVoice: downloadable,
        );
      }
      return AudioPlaybackResult.unavailableDefault;
    } finally {
      isAudioLoadingNotifier.value = false;
    }
  }

  /// Backward-compatible convenience speak method used across Spanish screens
  /// and existing tests; delegates cleanly to [speakUniversal].
  Future<AudioPlaybackResult> speak(
    String text, {
    bool slow = false,
    double? speed,
    AudioClipMetadata? audioClip,
  }) {
    return speakUniversal(
      text: text,
      slow: slow,
      speed: speed,
      audioClip: audioClip,
    );
  }

  Future<void> stopSpeaking() async {
    try {
      await playbackEngine.stop();
    } catch (_) {}
    try {
      await _systemTts.stop();
    } catch (_) {}
  }

  // -------------------------------------------------------------------------
  // Learner Self-Recording & Replay Comparison (works without ASR/scoring!)
  // -------------------------------------------------------------------------
  Future<bool> startComparisonRecording() async {
    await stopSpeaking();
    final permitted = await _comparisonRecorder.hasPermission();
    if (!permitted) return false;
    _lastComparisonRecordingPath = await _comparisonRecorder.startRecording();
    isRecordingComparisonNotifier.value = true;
    return true;
  }

  Future<String?> stopComparisonRecording() async {
    final path = await _comparisonRecorder.stopRecording();
    isRecordingComparisonNotifier.value = false;
    if (path != null && path.isNotEmpty) {
      _lastComparisonRecordingPath = path;
    }
    return _lastComparisonRecordingPath;
  }

  Future<bool> replayComparisonRecording({double speed = 1.0}) async {
    final path = _lastComparisonRecordingPath;
    if (path == null || path.isEmpty) return false;
    await stopSpeaking();
    await playbackEngine.playLocalFile(path, speed: speed);
    return true;
  }

  Future<void> playCorrectChime() async {
    try {
      await SystemSound.play(SystemSoundType.click);
    } catch (_) {}
  }

  Future<void> dispose() async {
    await stopSpeaking();
    await playbackEngine.dispose();
    await sherpaTts.dispose();
    await whisperEngine.dispose();
    await _comparisonRecorder.dispose();
    whisperInstalledNotifier.dispose();
    installedTiersNotifier.dispose();
    installedTtsModelIdsNotifier.dispose();
    isAudioLoadingNotifier.dispose();
    playbackSpeedNotifier.dispose();
    isRecordingComparisonNotifier.dispose();
  }
}
