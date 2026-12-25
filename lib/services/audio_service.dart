import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';

import 'whisper_isolate_engine.dart';
import 'whisper_model_manager.dart';

/// Unified offline audio coordinator:
/// - Android offline Text-to-Speech (`flutter_tts`) in `es-MX` / `es-ES`
///   at normal (`1.0x`) and slow turtle (`0.65x`) speeds.
/// - On-demand multilingual Whisper (`sherpa_onnx`, quantized int8, locked to
///   `language: 'es'`) running in a persistent background isolate.
class AudioService {
  final FlutterTts _tts = FlutterTts();
  final WhisperModelManager whisperModels;
  final WhisperTranscriber whisperEngine;

  final ValueNotifier<bool> whisperInstalledNotifier = ValueNotifier<bool>(false);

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
    final installed = await whisperModels.isModelInstalled();
    whisperInstalledNotifier.value = installed;
    return installed;
  }

  Future<void> downloadWhisperModel({
    void Function(WhisperDownloadProgress progress)? onProgress,
  }) async {
    final paths = await whisperModels.downloadModel(onProgress: onProgress);
    whisperInstalledNotifier.value = true;
    // Warm up the background isolate asynchronously after download finishes
    try {
      await whisperEngine.ensureInitialized(paths);
    } catch (e) {
      debugPrint('Whisper warm-up notice: $e');
    }
  }

  Future<void> deleteWhisperModel() async {
    await whisperEngine.dispose();
    await whisperModels.deleteModel();
    whisperInstalledNotifier.value = false;
  }

  Future<void> setLocale(String locale) async {
    _locale = locale;
    try {
      final isAvailable = await _tts.isLanguageAvailable(locale);
      if (isAvailable == true || isAvailable == 1) {
        await _tts.setLanguage(locale);
      } else {
        // Fallback to general Spanish if specific regional voice isn't installed
        final fallback = locale == 'es-MX' ? 'es-ES' : 'es-MX';
        final fbAvail = await _tts.isLanguageAvailable(fallback);
        if (fbAvail == true || fbAvail == 1) {
          await _tts.setLanguage(fallback);
        } else {
          await _tts.setLanguage('es');
        }
      }
    } catch (e) {
      debugPrint('TTS setLocale fallback: $e');
    }
  }

  /// Speaks Spanish text completely offline via Android TTS.
  /// On Android flutter_tts, speechRate 0.50 corresponds to 1.0x normal speed,
  /// and 0.325 corresponds to ~0.65x slow turtle speed.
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

  /// Plays a crisp tactile feedback sound on correct speaking auto-advance.
  Future<void> playCorrectChime() async {
    try {
      await SystemSound.play(SystemSoundType.click);
    } catch (_) {}
  }

  Future<void> dispose() async {
    await stopSpeaking();
    await whisperEngine.dispose();
    whisperInstalledNotifier.dispose();
  }
}
