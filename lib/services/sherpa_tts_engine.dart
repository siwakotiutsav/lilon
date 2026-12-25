import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa_onnx;

import '../utils/nepali_phonemizer.dart';
import 'tts_model_manager.dart';

/// Injectable offline TTS synthesizer interface (strictly separated from ASR
/// and audio playback engines).
abstract class OfflineTtsSynthesizer {
  String? get activeModelId;
  Future<String> synthesizeToWav({
    required InstalledTtsModelPaths modelPaths,
    required String text,
    double speed = 1.0,
  });
  Future<void> dispose();
}

/// Production `sherpa_onnx` v2.0+ offline neural VITS TTS engine.
///
/// Lazily loads ONLY the active language's TTS model, caches generated WAV
/// files locally so replay is instant, and uses [NepaliDevanagariPhonemizer]
/// (`OfflineTtsGenerationConfig.phonemeCodepoints`) for Devanagari Piper VITS
/// voices since `sherpa_onnx` v2.0+ removed GPL `espeak-ng-data`.
class SherpaOnnxTtsEngine implements OfflineTtsSynthesizer {
  final Future<Directory> Function()? _cacheDirResolver;
  sherpa_onnx.OfflineTts? _tts;
  String? _activeModelId;
  bool _bindingsInitialized = false;

  SherpaOnnxTtsEngine({Future<Directory> Function()? cacheDirResolver})
      : _cacheDirResolver = cacheDirResolver;

  @override
  String? get activeModelId => _activeModelId;

  Future<Directory> _wavCacheDir() async {
    final base = _cacheDirResolver != null
        ? await _cacheDirResolver()
        : await getTemporaryDirectory();
    final dir = Directory(p.join(base.path, 'lilon_tts_wav_cache'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  void _ensureEngine(InstalledTtsModelPaths modelPaths) {
    if (_tts != null && _activeModelId == modelPaths.spec.modelId) {
      return;
    }
    _tts?.free();
    _tts = null;
    _activeModelId = null;

    if (!_bindingsInitialized) {
      sherpa_onnx.initBindings();
      _bindingsInitialized = true;
    }

    final config = sherpa_onnx.OfflineTtsConfig(
      model: sherpa_onnx.OfflineTtsModelConfig(
        vits: sherpa_onnx.OfflineTtsVitsModelConfig(
          model: modelPaths.onnxPath,
          tokens: modelPaths.tokensPath,
          lexicon: modelPaths.lexiconPath,
        ),
        numThreads: 2,
        debug: false,
        provider: 'cpu',
      ),
      maxNumSentences: 1,
    );

    _tts = sherpa_onnx.OfflineTts(config);
    _activeModelId = modelPaths.spec.modelId;
  }

  @override
  Future<String> synthesizeToWav({
    required InstalledTtsModelPaths modelPaths,
    required String text,
    double speed = 1.0,
  }) async {
    final cleaned = text.trim();
    if (cleaned.isEmpty) {
      throw ArgumentError('Cannot synthesize empty text.');
    }

    final clampedSpeed = speed.clamp(0.65, 1.35);
    final cacheDir = await _wavCacheDir();
    final key = sha256
        .convert(
          utf8.encode(
            '${modelPaths.spec.modelId}|$cleaned|${clampedSpeed.toStringAsFixed(2)}',
          ),
        )
        .toString()
        .substring(0, 20);
    final wavPath = p.join(cacheDir.path, 'tts_$key.wav');
    final wavFile = File(wavPath);
    if (await wavFile.exists() && await wavFile.length() > 44) {
      return wavPath;
    }

    _ensureEngine(modelPaths);
    final engine = _tts!;

    sherpa_onnx.GeneratedAudio generated;
    if (modelPaths.spec.usesNepaliDevanagariPhonemizer) {
      final sentences = NepaliDevanagariPhonemizer.toCodepointSentences(cleaned);
      if (sentences.isEmpty) {
        throw StateError('No phonemizable Nepali text found for "$cleaned".');
      }
      generated = engine.generateWithConfig(
        text: '',
        config: sherpa_onnx.OfflineTtsGenerationConfig(
          sid: 0,
          speed: clampedSpeed,
          phonemeCodepoints: sentences,
        ),
      );
    } else {
      generated = engine.generate(
        text: cleaned,
        sid: 0,
        speed: clampedSpeed,
      );
    }

    if (generated.samples.isEmpty || generated.sampleRate <= 0) {
      throw StateError(
        'Offline TTS produced empty audio for ${modelPaths.spec.modelId}.',
      );
    }

    final ok = sherpa_onnx.writeWave(
      filename: wavPath,
      samples: generated.samples,
      sampleRate: generated.sampleRate,
    );
    if (!ok) {
      throw StateError('Failed to write synthesized WAV to $wavPath.');
    }
    debugPrint(
      'SherpaOnnxTtsEngine synthesized ${generated.samples.length} samples @ ${generated.sampleRate}Hz -> $wavPath',
    );
    return wavPath;
  }

  @override
  Future<void> dispose() async {
    _tts?.free();
    _tts = null;
    _activeModelId = null;
  }
}
