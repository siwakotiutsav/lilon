import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';

import 'whisper_isolate_engine.dart';
import 'whisper_model_manager.dart';

/// Unified offline multilingual audio coordinator for LILON:
/// - Verified Android offline Text-to-Speech (`flutter_tts`) strictly matching
///   the active learning language (NEVER substitutes Spanish or Hindi for an
///   unsupported indigenous or Nepali language).
/// - On-demand multilingual Whisper (`sherpa_onnx`, quantized int8 Tiny ~99 MB
///   and Base ~153 MB) running dynamically for supported language codes
///   (`es`, `en`, `ne`, `hi`, `zh`) on a persistent background isolate.
class AudioService {
  final FlutterTts _tts = FlutterTts();
  final WhisperModelManager whisperModels;
  final WhisperTranscriber whisperEngine;

  final ValueNotifier<bool> whisperInstalledNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<Set<WhisperModelTier>> installedTiersNotifier =
      ValueNotifier<Set<WhisperModelTier>>({});

  String _locale = 'es-MX';
  bool _ttsInitialized = false;
  bool ttsEnabled = true;

  AudioService({
    WhisperModelManager? whisperModels,
    WhisperTranscriber? whisperEngine,
  })  : whisperModels = whisperModels ?? WhisperModelManager(),
        whisperEngine = whisperEngine ?? WhisperIsolateEngine();

  String get locale => _locale;
  bool get isWhisperInstalled => whisperInstalledNotifier.value;
  Set<WhisperModelTier> get installedTiers => installedTiersNotifier.value;

  Future<void> init({String locale = 'es-MX'}) async {
    _locale = locale;
    try {
      await _tts.awaitSpeakCompletion(true);
      await _tts.setVolume(1.0);
      await _tts.setPitch(1.0);
      await setLocale(locale);
      _ttsInitialized = true;
    } catch (e) {
      debugPrint('TTS init notice: $e');
    }
    await refreshWhisperStatus();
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

  /// Checks strictly whether the device has a TTS voice for [locale] without
  /// substituting a completely different language.
  Future<bool> setLocale(String locale) async {
    _locale = locale;
    try {
      final isAvailable = await _tts.isLanguageAvailable(locale);
      if (isAvailable == true || isAvailable == 1) {
        await _tts.setLanguage(locale);
        return true;
      }
      // Only fall back between regional Spanish variants (es-MX <-> es-ES).
      // NEVER substitute Spanish or Hindi for Nepali or indigenous languages!
      if (locale.startsWith('es')) {
        final fallback = locale == 'es-MX' ? 'es-ES' : 'es-MX';
        final fbAvail = await _tts.isLanguageAvailable(fallback);
        if (fbAvail == true || fbAvail == 1) {
          await _tts.setLanguage(fallback);
          return true;
        }
        await _tts.setLanguage('es');
        return true;
      }
      return false;
    } catch (e) {
      debugPrint('TTS setLocale notice: $e');
      return false;
    }
  }

  /// Speaks target text completely offline via Android TTS ONLY when verified
  /// TTS is enabled for the active language.
  Future<void> speak(String text, {bool slow = false}) async {
    if (!ttsEnabled) return;
    final cleaned = text.trim();
    if (cleaned.isEmpty) return;
    if (!_ttsInitialized) {
      await init(locale: _locale);
    }
    try {
      await _tts.stop();
      await _tts.setSpeechRate(slow ? 0.325 : 0.50);
      await _tts.speak(cleaned);
    } catch (e) {
      debugPrint('TTS speak error: $e');
    }
  }

  Future<void> stopSpeaking() async {
    try {
      await _tts.stop();
    } catch (_) {}
  }

  Future<void> playCorrectChime() async {
    try {
      await SystemSound.play(SystemSoundType.click);
    } catch (_) {}
  }

  Future<void> dispose() async {
    await stopSpeaking();
    await whisperEngine.dispose();
    whisperInstalledNotifier.dispose();
    installedTiersNotifier.dispose();
  }
}
