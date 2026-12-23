import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart';

class AudioService {
  final FlutterTts _tts = FlutterTts();
  final SpeechToText _stt = SpeechToText();

  String _locale = 'es-MX';
  bool _ttsInitialized = false;
  bool _sttInitialized = false;
  bool _sttAvailable = false;

  String get locale => _locale;
  bool get isSttAvailable => _sttAvailable;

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

  /// Lazily initializes on-device speech recognition.
  /// Gracefully returns false if microphone permission is denied or offline
  /// Spanish speech recognition data is unavailable on the device.
  Future<bool> ensureSpeechReady() async {
    if (_sttInitialized) return _sttAvailable;
    try {
      _sttAvailable = await _stt.initialize(
        onError: (err) => debugPrint('STT error: ${err.errorMsg}'),
      );
      _sttInitialized = true;
    } catch (e) {
      debugPrint('STT unavailable: $e');
      _sttAvailable = false;
      _sttInitialized = true;
    }
    return _sttAvailable;
  }

  Future<bool> startListening({
    required void Function(String recognizedWords, bool isFinal) onResult,
    VoidCallback? onUnavailable,
  }) async {
    final ready = await ensureSpeechReady();
    if (!ready) {
      onUnavailable?.call();
      return false;
    }
    try {
      await stopSpeaking();
      final localeId = _locale.replaceAll('-', '_');
      await _stt.listen(
        listenOptions: SpeechListenOptions(
          localeId: localeId,
          listenFor: const Duration(seconds: 8),
          pauseFor: const Duration(seconds: 3),
          onDevice: true,
          partialResults: true,
          cancelOnError: true,
        ),
        onResult: (result) {
          onResult(result.recognizedWords, result.finalResult);
        },
      );
      return true;
    } catch (e) {
      debugPrint('STT listen failed: $e');
      onUnavailable?.call();
      return false;
    }
  }

  Future<void> stopListening() async {
    try {
      if (_stt.isListening) {
        await _stt.stop();
      }
    } catch (_) {}
  }

  bool get isListening => _stt.isListening;
}
