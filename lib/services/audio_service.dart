import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../models/language_models.dart';
import '../utils/platform_support.dart';
import '../utils/wav_audio_inspector.dart';
import 'audio_playback_engine.dart';
import 'google_android_tts_service.dart';
import 'google_cloud_tts_service.dart';
import 'sherpa_tts_engine.dart';
import 'tts_model_manager.dart';
import 'whisper_isolate_engine.dart';
import 'whisper_model_manager.dart';

enum AudioPlaybackSource {
  nativeRecording,
  googleAndroidTts,
  androidSystemTts,
  googleCloudTts,
  audioPackClip,
  offlineSherpaTts,
  onlineTts,
  unavailable,
}

/// Configurable speech provider selection mode (Phase 9 & Phase 14).
enum SpeechProviderPreference {
  automatic(
    id: 'automatic',
    label: 'Automatic (Recommended)',
    description:
        'Native Recording -> Google Android TTS -> Optional Cloud TTS -> Offline Audio Pack / sherpa-onnx',
  ),
  offlinePreferred(
    id: 'offline_preferred',
    label: 'Offline Only',
    description:
        'Uses only installed offline Google Android voices, offline WAV packs, and sherpa-onnx (zero network)',
  ),
  cloudPreferred(
    id: 'cloud_preferred',
    label: 'Google Cloud TTS Preferred',
    description:
        'Prefers configured Google Cloud TTS proxy (with local cache & quotas) before offline fallbacks',
  ),
  openSourceOffline(
    id: 'open_source_offline',
    label: 'Open-Source Offline Voices',
    description:
        'Uses bundled/downloaded WAV audio packs and local sherpa-onnx Piper voices first',
  );

  final String id;
  final String label;
  final String description;

  const SpeechProviderPreference({
    required this.id,
    required this.label,
    required this.description,
  });

  static SpeechProviderPreference fromId(String? id) {
    for (final v in values) {
      if (v.id == id) return v;
    }
    return SpeechProviderPreference.automatic;
  }
}

class AudioPlaybackResult {
  final bool played;
  final AudioPlaybackSource source;
  final AudioVoiceProvider providerType;
  final String? voiceIdentifier;
  final String message;
  final bool missingAndroidVoiceData;
  final TtsVoiceModelSpec? downloadableVoice;

  const AudioPlaybackResult({
    required this.played,
    required this.source,
    this.providerType = AudioVoiceProvider.unknown,
    this.voiceIdentifier,
    this.message = '',
    this.missingAndroidVoiceData = false,
    this.downloadableVoice,
  });

  static const AudioPlaybackResult unavailableDefault = AudioPlaybackResult(
    played: false,
    source: AudioPlaybackSource.unavailable,
    providerType: AudioVoiceProvider.unknown,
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

  bool get _isUnsupportedDesktopPlatform => PlatformSupport.isLinux;

  @override
  Future<void> init() async {
    if (_isUnsupportedDesktopPlatform) return;
    try {
      // NEVER enable awaitSpeakCompletion(true) on Windows/macOS desktop —
      // Windows SAPI/WinRT blocks the UI thread and deadlocks on rapid taps!
      if (!PlatformSupport.isDesktop) {
        await _tts.awaitSpeakCompletion(true).timeout(const Duration(seconds: 3));
      } else {
        await _tts.awaitSpeakCompletion(false).timeout(const Duration(seconds: 3));
      }
      await _tts.setVolume(1.0).timeout(const Duration(seconds: 3));
      await _tts.setPitch(1.0).timeout(const Duration(seconds: 3));
    } catch (e) {
      debugPrint('FlutterSystemTtsBackend init notice: $e');
    }
  }

  @override
  Future<bool> isLanguageAvailable(String locale) async {
    if (_isUnsupportedDesktopPlatform) return false;
    try {
      final avail = await _tts
          .isLanguageAvailable(locale)
          .timeout(const Duration(seconds: 3));
      return avail == true || avail == 1;
    } catch (e) {
      debugPrint('FlutterSystemTtsBackend isLanguageAvailable notice: $e');
      return false;
    }
  }

  @override
  Future<void> setLanguage(String locale) async {
    if (_isUnsupportedDesktopPlatform) return;
    try {
      await _tts.setLanguage(locale).timeout(const Duration(seconds: 3));
    } catch (e) {
      debugPrint('FlutterSystemTtsBackend setLanguage notice: $e');
    }
  }

  @override
  Future<void> setSpeechRate(double rate) async {
    if (_isUnsupportedDesktopPlatform) return;
    try {
      await _tts.setSpeechRate(rate).timeout(const Duration(seconds: 3));
    } catch (e) {
      debugPrint('FlutterSystemTtsBackend setSpeechRate notice: $e');
    }
  }

  @override
  Future<void> speak(String text) async {
    if (_isUnsupportedDesktopPlatform) return;
    try {
      await _tts.speak(text).timeout(const Duration(seconds: 5));
    } catch (e) {
      debugPrint('FlutterSystemTtsBackend speak notice: $e');
    }
  }

  @override
  Future<void> stop() async {
    if (_isUnsupportedDesktopPlatform) return;
    try {
      await _tts.stop().timeout(const Duration(seconds: 2));
    } catch (e) {
      debugPrint('FlutterSystemTtsBackend stop notice: $e');
    }
  }
}

/// Injectable self-recording backend for learner Repeat & Compare practice.
abstract class VoiceComparisonRecorder {
  Future<bool> hasPermission();
  Future<String> startRecording();
  Future<String?> stopRecording();
  Future<double?> getAmplitudeDb() async => null;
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
  Future<double?> getAmplitudeDb() async {
    if (_recorder == null) return null;
    try {
      final amp = await _recorder!.getAmplitude();
      return amp.current;
    } catch (_) {
      return null;
    }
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
/// Strictly separates independent speech subsystems:
/// 1. AUDIO PLAYBACK ENGINE ([AudioPlaybackEngine]) — native recordings, WAV/MP3 cache, replay
/// 2. GOOGLE ANDROID TTS ([GoogleAndroidTtsService] + fallback [SystemTtsBackend])
/// 3. OPTIONAL GOOGLE CLOUD TTS ([GoogleCloudTtsService]) — disabled by default, quota-guarded
/// 4. OFFLINE OPEN-SOURCE TTS ([TtsModelManager] + [OfflineTtsSynthesizer] via `sherpa_onnx`)
/// 5. ASR ENGINE ([WhisperModelManager] + [WhisperTranscriber] via `sherpa_onnx`)
///
/// Default Automatic Priority Chain (NEVER falls back to an unrelated language!):
///   1. `HUMAN_RECORDING` — Verified native-speaker recording
///   2. `GOOGLE_ANDROID_TTS` — Validated Google Android TTS (exact language only)
///   3. `GOOGLE_CLOUD_TTS` — Optional, disabled-by-default Google Cloud TTS proxy
///   4. `OPEN_SOURCE_TTS` — Validated offline audio pack WAV or `sherpa-onnx` Piper TTS
///   5. `UNAVAILABLE` — Honest unavailable status
class AudioService {
  static const List<double> supportedSpeeds = [0.75, 1.0, 1.25];

  final GoogleAndroidTtsService googleAndroidTts;
  final GoogleCloudTtsService googleCloudTts;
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
  final ValueNotifier<SpeechProviderPreference> providerPreferenceNotifier =
      ValueNotifier<SpeechProviderPreference>(
    SpeechProviderPreference.automatic,
  );
  final ValueNotifier<String?> lastActiveProviderLabelNotifier =
      ValueNotifier<String?>(null);

  final Map<String, String> _selectedAndroidVoiceByLang = {};
  final Map<String, String> _selectedCloudVoiceByLang = {};

  String _locale = 'es-MX';
  String _activeLanguageId = 'es';
  SpeechCapabilities? _activeCapabilities;
  bool _ttsInitialized = false;
  bool ttsEnabled = true;
  String? _lastComparisonRecordingPath;

  AudioService({
    GoogleAndroidTtsService? googleAndroidTts,
    GoogleCloudTtsService? googleCloudTts,
    SystemTtsBackend? systemTts,
    AudioPlaybackEngine? playbackEngine,
    TtsModelManager? ttsModels,
    OfflineTtsSynthesizer? sherpaTts,
    WhisperModelManager? whisperModels,
    WhisperTranscriber? whisperEngine,
    VoiceComparisonRecorder? comparisonRecorder,
  })  : googleAndroidTts = googleAndroidTts ?? GoogleAndroidTtsService(),
        googleCloudTts = googleCloudTts ?? GoogleCloudTtsService(),
        _systemTts = systemTts ?? FlutterSystemTtsBackend(),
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
  SpeechProviderPreference get providerPreference =>
      providerPreferenceNotifier.value;
  bool get isWhisperInstalled => whisperInstalledNotifier.value;
  Set<WhisperModelTier> get installedTiers => installedTiersNotifier.value;
  Set<String> get installedTtsModelIds => installedTtsModelIdsNotifier.value;
  String? get lastComparisonRecordingPath => _lastComparisonRecordingPath;

  void setPlaybackSpeed(double speed) {
    final clamped = speed.clamp(0.65, 1.35);
    playbackSpeedNotifier.value = clamped;
  }

  void setProviderPreference(SpeechProviderPreference pref) {
    providerPreferenceNotifier.value = pref;
  }

  void setSelectedAndroidVoice(String languageId, String? voiceName) {
    if (voiceName == null || voiceName.isEmpty) {
      _selectedAndroidVoiceByLang.remove(languageId);
    } else {
      _selectedAndroidVoiceByLang[languageId] = voiceName;
    }
  }

  String? selectedAndroidVoiceFor(String languageId) =>
      _selectedAndroidVoiceByLang[languageId];

  void setSelectedCloudVoice(String languageId, String? voiceName) {
    if (voiceName == null || voiceName.isEmpty) {
      _selectedCloudVoiceByLang.remove(languageId);
    } else {
      _selectedCloudVoiceByLang[languageId] = voiceName;
    }
  }

  String? selectedCloudVoiceFor(String languageId) =>
      _selectedCloudVoiceByLang[languageId];

  void configureCloudTts(CloudTtsConfig config) {
    googleCloudTts.updateConfig(config);
  }

  List<AndroidTtsVoiceInfo> availableAndroidVoicesFor(
    String languageId, {
    bool offlineOnly = false,
  }) {
    return googleAndroidTts.voicesForLanguage(
      languageId,
      offlineOnly: offlineOnly,
    );
  }

  List<GoogleCloudVoiceSpec> availableCloudVoicesFor(String languageId) {
    return GoogleCloudTtsCatalog.voicesForLanguage(languageId);
  }

  Future<bool> openInstallAndroidVoiceData() =>
      googleAndroidTts.openInstallVoiceData();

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
      await googleAndroidTts.initialize(preferGoogle: true);
    } catch (e) {
      debugPrint('Google Android TTS init notice: $e');
    }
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

  Future<AudioPlaybackResult?> _tryGoogleAndroidTts({
    required String cleaned,
    required String langId,
    required SpeechCapabilities? caps,
    required double effectiveSpeed,
    required bool offlineOnly,
    required void Function() onMissingVoiceData,
  }) async {
    final allowAndroidTts =
        caps?.androidTtsAvailable ?? (langId == 'es' && ttsEnabled);
    final targetLocale = caps?.ttsLocale ?? (langId == 'es' ? _locale : null);
    if (!allowAndroidTts || targetLocale == null || targetLocale.isEmpty) {
      return null;
    }

    // 1. Prefer native Google-aware Android TTS bridge (com.google.android.tts)
    final nativeRes = await googleAndroidTts.speak(
      text: cleaned,
      languageId: langId,
      preferredLocale: targetLocale,
      preferredVoiceName: _selectedAndroidVoiceByLang[langId],
      offlineOnly: offlineOnly,
      speechRate: effectiveSpeed,
    );
    if (nativeRes.played) {
      final voiceLabel = nativeRes.voiceUsed?.isNotEmpty == true
          ? nativeRes.voiceUsed!
          : targetLocale;
      final label = googleAndroidTts.isGoogleEngine
          ? 'Google Android TTS ($voiceLabel)'
          : 'Android TTS ($voiceLabel)';
      lastActiveProviderLabelNotifier.value = label;
      return AudioPlaybackResult(
        played: true,
        source: googleAndroidTts.isGoogleEngine
            ? AudioPlaybackSource.googleAndroidTts
            : AudioPlaybackSource.androidSystemTts,
        providerType: AudioVoiceProvider.googleAndroidTts,
        voiceIdentifier: voiceLabel,
        message: label,
      );
    }
    if (nativeRes.status == 'missing_data') {
      onMissingVoiceData();
    }

    // 2. Fallback to flutter_tts backend (also preserves full compatibility in unit tests)
    if (!_ttsInitialized) {
      try {
        await _systemTts.init();
        _ttsInitialized = true;
      } catch (_) {}
    }
    final localeAvailable = await setLocale(targetLocale);
    if (localeAvailable) {
      final androidRate = (0.50 * effectiveSpeed).clamp(0.30, 0.70);
      await _systemTts.setSpeechRate(androidRate);
      await _systemTts.speak(cleaned);
      lastActiveProviderLabelNotifier.value = 'Android TTS ($targetLocale)';
      return AudioPlaybackResult(
        played: true,
        source: AudioPlaybackSource.androidSystemTts,
        providerType: AudioVoiceProvider.googleAndroidTts,
        voiceIdentifier: targetLocale,
        message: 'Android TTS ($targetLocale)',
      );
    }
    return null;
  }

  Future<AudioPlaybackResult?> _tryGoogleCloudTts({
    required String cleaned,
    required String langId,
    required String? targetLocale,
    required double effectiveSpeed,
  }) async {
    if (!googleCloudTts.isEnabled) return null;
    if (!GoogleCloudTtsCatalog.isLanguageSupported(langId)) return null;
    try {
      final res = await googleCloudTts.synthesize(
        text: cleaned,
        languageId: langId,
        preferredLocale: targetLocale,
        preferredVoiceName: _selectedCloudVoiceByLang[langId],
        speakingRate: effectiveSpeed,
      );
      await playbackEngine.playLocalFile(res.audioFilePath, speed: 1.0);
      final cacheTag = res.fromCache ? 'cached' : 'cloud';
      final label = 'Google Cloud TTS (${res.voice.voiceName} • $cacheTag)';
      lastActiveProviderLabelNotifier.value = label;
      return AudioPlaybackResult(
        played: true,
        source: AudioPlaybackSource.googleCloudTts,
        providerType: AudioVoiceProvider.googleCloudTts,
        voiceIdentifier: res.voice.voiceName,
        message: label,
      );
    } catch (e) {
      debugPrint('Google Cloud TTS notice ($langId): $e');
      return null;
    }
  }

  /// Plays a bundled offline WAV clip ONLY if it belongs strictly to [langId]
  /// and passes read-only `RIFF`/`WAVE` PCM validation. Any corrupt/missing
  /// file or playback error immediately returns `null` so the caller falls
  /// through cleanly to Device TTS / sherpa-onnx without hiss or silence.
  Future<AudioPlaybackResult?> _tryBundledAudioClip({
    required String langId,
    required AudioClipMetadata? audioClip,
    required double effectiveSpeed,
  }) async {
    if (audioClip == null ||
        !audioClip.audioAvailable ||
        audioClip.audioPath == null ||
        audioClip.audioPath!.isEmpty) {
      return null;
    }
    // Strict exact-language guard — never play another language's bundled clip!
    if (audioClip.languageId.isNotEmpty && audioClip.languageId != langId) {
      return null;
    }

    final path = audioClip.audioPath!;
    try {
      if (path.startsWith('assets/')) {
        if (playbackEngine.isUsingDeviceBackend) {
          final byteData = await rootBundle.load(path);
          final bytes = byteData.buffer.asUint8List(
            byteData.offsetInBytes,
            byteData.lengthInBytes,
          );
          WavAudioInspector.inspectBytes(bytes, path: path);
        }
        await playbackEngine.playBundledAsset(path, speed: effectiveSpeed);
      } else {
        final f = File(path);
        if (!await f.exists()) {
          throw FileSystemException('Missing bundled audio clip', path);
        }
        if (path.toLowerCase().endsWith('.wav')) {
          WavAudioInspector.inspectFile(path);
        }
        await playbackEngine.playLocalFile(path, speed: effectiveSpeed);
      }

      if (audioClip.isVerifiedHumanRecording) {
        lastActiveProviderLabelNotifier.value = 'Verified Native Recording';
        return AudioPlaybackResult(
          played: true,
          source: AudioPlaybackSource.nativeRecording,
          providerType: AudioVoiceProvider.humanRecording,
          voiceIdentifier: audioClip.voiceIdentifier ?? audioClip.wordId,
          message: 'Playing verified native recording',
        );
      }
      final voiceId =
          audioClip.voiceIdentifier ?? audioClip.ttsModel ?? 'bundled_offline';
      final label = 'Offline audio pack ($voiceId)';
      lastActiveProviderLabelNotifier.value = label;
      return AudioPlaybackResult(
        played: true,
        source: AudioPlaybackSource.audioPackClip,
        providerType: AudioVoiceProvider.openSourceTts,
        voiceIdentifier: voiceId,
        message: label,
      );
    } catch (e) {
      debugPrint('Bundled offline WAV fallback notice ($langId / $path): $e');
      return null;
    }
  }

  Future<AudioPlaybackResult?> _tryOfflineSherpaTts({
    required String cleaned,
    required String langId,
    required double effectiveSpeed,
  }) async {
    final installedOfflineTts = await ttsModels.getInstalledModel(langId);
    if (installedOfflineTts != null) {
      try {
        final wavPath = await sherpaTts.synthesizeToWav(
          modelPaths: installedOfflineTts,
          text: cleaned,
          speed: effectiveSpeed,
        );
        await playbackEngine.playLocalFile(wavPath, speed: 1.0);
        final label =
            'Offline neural voice (${installedOfflineTts.spec.displayName})';
        lastActiveProviderLabelNotifier.value = label;
        return AudioPlaybackResult(
          played: true,
          source: AudioPlaybackSource.offlineSherpaTts,
          providerType: AudioVoiceProvider.openSourceTts,
          voiceIdentifier: installedOfflineTts.spec.modelId,
          message: label,
        );
      } catch (e) {
        debugPrint('Offline sherpa-onnx TTS notice ($langId): $e');
      }
    }
    return null;
  }

  Future<AudioPlaybackResult?> _tryOpenSourceOffline({
    required String cleaned,
    required String langId,
    required AudioClipMetadata? audioClip,
    required double effectiveSpeed,
  }) async {
    final bundledRes = await _tryBundledAudioClip(
      langId: langId,
      audioClip: audioClip,
      effectiveSpeed: effectiveSpeed,
    );
    if (bundledRes != null) return bundledRes;

    return _tryOfflineSherpaTts(
      cleaned: cleaned,
      langId: langId,
      effectiveSpeed: effectiveSpeed,
    );
  }

  /// Universal multilingual pronunciation fallback router:
  ///   1. Verified Community `.wav` clip (handled upstream by `AppState.speakTargetText`
  ///      via `playVerifiedLocalWav`, falling straight into this method on miss/error)
  ///   2. Bundled offline WAV clip for exact [languageId] (validated non-corrupt PCM)
  ///   3. Android / Device / Platform TTS (exact language only, plus optional Cloud
  ///      TTS or `sherpa-onnx` offline TTS if installed)
  ///   4. Clear honest unavailable notice (never corrupt bytes, hiss, or silent click)
  ///
  /// When [preferDeviceTtsOverride] is true (explicit Settings override to force
  /// Device TTS), Step 3 runs before synthetic bundled WAV clips.
  Future<AudioPlaybackResult> speakUniversal({
    required String text,
    String? languageId,
    SpeechCapabilities? capabilities,
    AudioClipMetadata? audioClip,
    double? speed,
    bool slow = false,
    bool preferDeviceTtsOverride = false,
  }) async {
    final cleaned = text.trim();
    if (cleaned.isEmpty) {
      return AudioPlaybackResult.unavailableDefault;
    }

    final caps = capabilities ?? _activeCapabilities;
    final langId = languageId ?? caps?.language ?? _activeLanguageId;
    final targetLocale = caps?.ttsLocale ?? (langId == 'es' ? _locale : null);
    final effectiveSpeed = slow ? 0.75 : (speed ?? playbackSpeedNotifier.value);
    final pref = providerPreferenceNotifier.value;
    bool missingAndroidData = false;

    // Stop any previous audio so playback never overlaps
    await stopSpeaking();
    isAudioLoadingNotifier.value = true;

    try {
      // -----------------------------------------------------------------------
      // PRIORITY 1: Verified HUMAN_RECORDING (native speaker audio — always #1)
      // -----------------------------------------------------------------------
      if (!preferDeviceTtsOverride &&
          audioClip != null &&
          audioClip.isVerifiedHumanRecording) {
        final nativeRes = await _tryBundledAudioClip(
          langId: langId,
          audioClip: audioClip,
          effectiveSpeed: effectiveSpeed,
        );
        if (nativeRes != null) return nativeRes;
      }

      // -----------------------------------------------------------------------
      // Configurable Speech Provider Priority Routing
      // -----------------------------------------------------------------------
      if (pref == SpeechProviderPreference.openSourceOffline) {
        final openRes = await _tryOpenSourceOffline(
          cleaned: cleaned,
          langId: langId,
          audioClip: audioClip,
          effectiveSpeed: effectiveSpeed,
        );
        if (openRes != null) return openRes;

        final androidRes = await _tryGoogleAndroidTts(
          cleaned: cleaned,
          langId: langId,
          caps: caps,
          effectiveSpeed: effectiveSpeed,
          offlineOnly: true,
          onMissingVoiceData: () => missingAndroidData = true,
        );
        if (androidRes != null) return androidRes;
      } else if (pref == SpeechProviderPreference.cloudPreferred) {
        final cloudRes = await _tryGoogleCloudTts(
          cleaned: cleaned,
          langId: langId,
          targetLocale: targetLocale,
          effectiveSpeed: effectiveSpeed,
        );
        if (cloudRes != null) return cloudRes;

        final androidRes = await _tryGoogleAndroidTts(
          cleaned: cleaned,
          langId: langId,
          caps: caps,
          effectiveSpeed: effectiveSpeed,
          offlineOnly: false,
          onMissingVoiceData: () => missingAndroidData = true,
        );
        if (androidRes != null) return androidRes;

        final openRes = await _tryOpenSourceOffline(
          cleaned: cleaned,
          langId: langId,
          audioClip: audioClip,
          effectiveSpeed: effectiveSpeed,
        );
        if (openRes != null) return openRes;
      } else if (pref == SpeechProviderPreference.offlinePreferred) {
        // Offline Bundled WAV -> Offline Google Android TTS -> Offline sherpa-onnx
        if (!preferDeviceTtsOverride) {
          final bundledRes = await _tryBundledAudioClip(
            langId: langId,
            audioClip: audioClip,
            effectiveSpeed: effectiveSpeed,
          );
          if (bundledRes != null) return bundledRes;
        }

        final androidRes = await _tryGoogleAndroidTts(
          cleaned: cleaned,
          langId: langId,
          caps: caps,
          effectiveSpeed: effectiveSpeed,
          offlineOnly: true,
          onMissingVoiceData: () => missingAndroidData = true,
        );
        if (androidRes != null) return androidRes;

        final openRes = await _tryOpenSourceOffline(
          cleaned: cleaned,
          langId: langId,
          audioClip: audioClip,
          effectiveSpeed: effectiveSpeed,
        );
        if (openRes != null) return openRes;
      } else {
        // AUTOMATIC (v4.5.5 Seamless Fallback Order):
        // Step 2: Bundled offline WAV clip for exact language (validated non-corrupt)
        if (!preferDeviceTtsOverride) {
          final bundledRes = await _tryBundledAudioClip(
            langId: langId,
            audioClip: audioClip,
            effectiveSpeed: effectiveSpeed,
          );
          if (bundledRes != null) return bundledRes;
        }

        // Step 3: Android / Device / Platform TTS (exact language only)
        final androidRes = await _tryGoogleAndroidTts(
          cleaned: cleaned,
          langId: langId,
          caps: caps,
          effectiveSpeed: effectiveSpeed,
          offlineOnly: false,
          onMissingVoiceData: () => missingAndroidData = true,
        );
        if (androidRes != null) return androidRes;

        final cloudRes = await _tryGoogleCloudTts(
          cleaned: cleaned,
          langId: langId,
          targetLocale: targetLocale,
          effectiveSpeed: effectiveSpeed,
        );
        if (cloudRes != null) return cloudRes;

        // If user forced Device TTS and Device/Cloud TTS were unavailable, still
        // gracefully check bundled offline WAV & sherpa-onnx before giving up
        if (preferDeviceTtsOverride) {
          final bundledRes = await _tryBundledAudioClip(
            langId: langId,
            audioClip: audioClip,
            effectiveSpeed: effectiveSpeed,
          );
          if (bundledRes != null) return bundledRes;
        }

        final sherpaRes = await _tryOfflineSherpaTts(
          cleaned: cleaned,
          langId: langId,
          effectiveSpeed: effectiveSpeed,
        );
        if (sherpaRes != null) return sherpaRes;
      }

      // -----------------------------------------------------------------------
      // PRIORITY 5: Honest Unavailable Status (ZERO wrong-language fallback!)
      // -----------------------------------------------------------------------
      final downloadable = TtsModelManager.primarySpecForLanguage(langId);
      if (downloadable != null) {
        return AudioPlaybackResult(
          played: false,
          source: AudioPlaybackSource.unavailable,
          providerType: AudioVoiceProvider.unknown,
          missingAndroidVoiceData: missingAndroidData,
          message:
              'Install Android $targetLocale voice data (Google Speech Services) or the offline ${downloadable.displayName} (${downloadable.sizeLabel}) to hear pronunciation.',
          downloadableVoice: downloadable,
        );
      }
      return AudioPlaybackResult(
        played: false,
        source: AudioPlaybackSource.unavailable,
        providerType: AudioVoiceProvider.unknown,
        missingAndroidVoiceData: missingAndroidData,
        message: 'Pronunciation audio is not available for this lesson yet.',
      );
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

  Future<void> stopTtsOnly() async {
    try {
      await googleAndroidTts.stop();
    } catch (_) {}
    try {
      await _systemTts.stop();
    } catch (_) {}
  }

  Future<void> stopSpeaking() async {
    try {
      await playbackEngine.stop();
    } catch (_) {}
    await stopTtsOnly();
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

  Future<double?> getComparisonRecordingAmplitudeDb() {
    return _comparisonRecorder.getAmplitudeDb();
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
    await googleAndroidTts.dispose();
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
    providerPreferenceNotifier.dispose();
    lastActiveProviderLabelNotifier.dispose();
  }
}
