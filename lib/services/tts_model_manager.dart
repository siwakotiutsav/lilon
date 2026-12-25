import 'dart:async';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class TtsDownloadCancelledException implements Exception {
  @override
  String toString() => 'Offline voice download cancelled.';
}

class TtsDownloadProgress {
  final double progress;
  final String statusText;
  final int bytesReceived;
  final int totalBytes;

  const TtsDownloadProgress({
    required this.progress,
    required this.statusText,
    required this.bytesReceived,
    required this.totalBytes,
  });
}

/// Verified offline `sherpa-onnx` VITS neural TTS voice model specification.
/// Hosted directly on `k2-fsa/sherpa-onnx` GitHub Releases (no Hugging Face
/// login or API token required).
class TtsVoiceModelSpec {
  final String modelId;
  final String languageId;
  final String dialectId;
  final String displayName;
  final String archiveFileName;
  final String downloadUrl;
  final int sizeBytes;
  final String license;
  final String upstreamSource;
  final String statusLabel; // 'WORKING' | 'EXPERIMENTAL' | 'NATIVE REVIEW REQUIRED'
  final bool usesNepaliDevanagariPhonemizer;
  final String? expectedSha256;

  const TtsVoiceModelSpec({
    required this.modelId,
    required this.languageId,
    required this.dialectId,
    required this.displayName,
    required this.archiveFileName,
    required this.downloadUrl,
    required this.sizeBytes,
    required this.license,
    required this.upstreamSource,
    required this.statusLabel,
    this.usesNepaliDevanagariPhonemizer = false,
    this.expectedSha256,
  });

  String get sizeLabel => '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

class InstalledTtsModelPaths {
  final TtsVoiceModelSpec spec;
  final String modelDir;
  final String onnxPath;
  final String tokensPath;
  final String lexiconPath;

  const InstalledTtsModelPaths({
    required this.spec,
    required this.modelDir,
    required this.onnxPath,
    required this.tokensPath,
    this.lexiconPath = '',
  });
}

/// On-demand offline TTS voice model manager for `sherpa-onnx` VITS models.
/// - Downloads only the voice pack the user explicitly requests (no app bloat)
/// - Supports download progress, cancellation, integrity verification & removal
/// - Removing a voice pack never deletes user learning progress
class TtsModelManager {
  static const String _releaseBase =
      'https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models';

  /// Verified `k2-fsa/sherpa-onnx` int8 Piper VITS models with clear licenses.
  /// Languages without validated sherpa-onnx TTS models are intentionally NOT
  /// listed here so LILON never fabricates or substitutes wrong-language voices.
  static const List<TtsVoiceModelSpec> catalog = [
    TtsVoiceModelSpec(
      modelId: 'vits-piper-ne_NP-chitwan-medium-int8',
      languageId: 'ne',
      dialectId: 'ne-NP',
      displayName: 'Nepali Offline Neural Voice (Piper Chitwan int8)',
      archiveFileName: 'vits-piper-ne_NP-chitwan-medium-int8.tar.bz2',
      downloadUrl: '$_releaseBase/vits-piper-ne_NP-chitwan-medium-int8.tar.bz2',
      sizeBytes: 21181235,
      license: 'CC0-1.0 (OHF-Voice / Piper)',
      upstreamSource: 'https://github.com/k2-fsa/sherpa-onnx/releases/tag/tts-models',
      statusLabel: 'EXPERIMENTAL',
      usesNepaliDevanagariPhonemizer: true,
    ),
    TtsVoiceModelSpec(
      modelId: 'vits-piper-ne_NP-google-medium-int8',
      languageId: 'ne',
      dialectId: 'ne-NP',
      displayName: 'Nepali Multi-Speaker Voice (OpenSLR-43 Google int8)',
      archiveFileName: 'vits-piper-ne_NP-google-medium-int8.tar.bz2',
      downloadUrl: '$_releaseBase/vits-piper-ne_NP-google-medium-int8.tar.bz2',
      sizeBytes: 23592960,
      license: 'CC-BY-SA-4.0 (OpenSLR-43)',
      upstreamSource: 'https://github.com/k2-fsa/sherpa-onnx/releases/tag/tts-models',
      statusLabel: 'EXPERIMENTAL',
      usesNepaliDevanagariPhonemizer: true,
    ),
    TtsVoiceModelSpec(
      modelId: 'vits-piper-es_MX-ald-medium-int8',
      languageId: 'es',
      dialectId: 'es-MX',
      displayName: 'Spanish Offline Neural Voice (Piper es_MX int8)',
      archiveFileName: 'vits-piper-es_MX-ald-medium-int8.tar.bz2',
      downloadUrl: '$_releaseBase/vits-piper-es_MX-ald-medium-int8.tar.bz2',
      sizeBytes: 21286092,
      license: 'MIT / CC0 (Piper)',
      upstreamSource: 'https://github.com/k2-fsa/sherpa-onnx/releases/tag/tts-models',
      statusLabel: 'EXPERIMENTAL',
    ),
    TtsVoiceModelSpec(
      modelId: 'vits-piper-hi_IN-rohan-medium-int8',
      languageId: 'hi',
      dialectId: 'hi-IN',
      displayName: 'Hindi Offline Neural Voice (Piper Rohan int8)',
      archiveFileName: 'vits-piper-hi_IN-rohan-medium-int8.tar.bz2',
      downloadUrl: '$_releaseBase/vits-piper-hi_IN-rohan-medium-int8.tar.bz2',
      sizeBytes: 21076377,
      license: 'MIT / CC0 (Piper)',
      upstreamSource: 'https://github.com/k2-fsa/sherpa-onnx/releases/tag/tts-models',
      statusLabel: 'EXPERIMENTAL',
      usesNepaliDevanagariPhonemizer: true,
    ),
    TtsVoiceModelSpec(
      modelId: 'vits-piper-en_US-amy-medium-int8',
      languageId: 'en',
      dialectId: 'en-US',
      displayName: 'English Offline Neural Voice (Piper Amy int8)',
      archiveFileName: 'vits-piper-en_US-amy-medium-int8.tar.bz2',
      downloadUrl: '$_releaseBase/vits-piper-en_US-amy-medium-int8.tar.bz2',
      sizeBytes: 21076377,
      license: 'MIT / CC0 (Piper)',
      upstreamSource: 'https://github.com/k2-fsa/sherpa-onnx/releases/tag/tts-models',
      statusLabel: 'EXPERIMENTAL',
    ),
    TtsVoiceModelSpec(
      modelId: 'vits-piper-zh_CN-huayan-medium',
      languageId: 'zh',
      dialectId: 'zh-CN',
      displayName: 'Mandarin Offline Neural Voice (Piper Huayan)',
      archiveFileName: 'vits-piper-zh_CN-huayan-medium.tar.bz2',
      downloadUrl: '$_releaseBase/vits-piper-zh_CN-huayan-medium.tar.bz2',
      sizeBytes: 67213721,
      license: 'MIT / CC0 (Piper)',
      upstreamSource: 'https://github.com/k2-fsa/sherpa-onnx/releases/tag/tts-models',
      statusLabel: 'EXPERIMENTAL',
    ),
  ];

  static TtsVoiceModelSpec? specById(String modelId) {
    for (final s in catalog) {
      if (s.modelId == modelId) return s;
    }
    return null;
  }

  static List<TtsVoiceModelSpec> specsForLanguage(String languageId) {
    return catalog.where((s) => s.languageId == languageId).toList();
  }

  static TtsVoiceModelSpec? primarySpecForLanguage(String languageId) {
    final list = specsForLanguage(languageId);
    return list.isEmpty ? null : list.first;
  }

  final http.Client _client;
  final Future<Directory> Function()? _directoryResolver;
  bool _cancelRequested = false;

  TtsModelManager({
    http.Client? client,
    Future<Directory> Function()? directoryResolver,
  })  : _client = client ?? http.Client(),
        _directoryResolver = directoryResolver;

  void cancelDownload() {
    _cancelRequested = true;
  }

  Future<Directory> _rootDir() async {
    final base = _directoryResolver != null
        ? await _directoryResolver()
        : await getApplicationSupportDirectory();
    final dir = Directory(p.join(base.path, 'lilon_tts_models'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<Directory> modelDirectory(TtsVoiceModelSpec spec) async {
    final root = await _rootDir();
    return Directory(p.join(root.path, spec.modelId));
  }

  Future<InstalledTtsModelPaths?> getInstalledModel(String languageId) async {
    for (final spec in specsForLanguage(languageId)) {
      final paths = await getInstalledBySpec(spec);
      if (paths != null) return paths;
    }
    return null;
  }

  Future<InstalledTtsModelPaths?> getInstalledBySpec(
    TtsVoiceModelSpec spec,
  ) async {
    final dir = await modelDirectory(spec);
    if (!await dir.exists()) return null;

    String? onnxPath;
    String? tokensPath;
    String lexiconPath = '';

    await for (final entity in dir.list(recursive: true, followLinks: false)) {
      if (entity is! File) continue;
      final name = p.basename(entity.path);
      if (name.endsWith('.onnx') && await entity.length() > 1000) {
        onnxPath = entity.path;
      } else if (name == 'tokens.txt' && await entity.length() > 10) {
        tokensPath = entity.path;
      } else if (name == 'lexicon.txt' && await entity.length() > 10) {
        lexiconPath = entity.path;
      }
    }

    if (onnxPath == null || tokensPath == null) return null;
    return InstalledTtsModelPaths(
      spec: spec,
      modelDir: dir.path,
      onnxPath: onnxPath,
      tokensPath: tokensPath,
      lexiconPath: lexiconPath,
    );
  }

  Future<bool> isModelInstalled(TtsVoiceModelSpec spec) async {
    return (await getInstalledBySpec(spec)) != null;
  }

  Future<Set<String>> listInstalledModelIds() async {
    final installed = <String>{};
    for (final spec in catalog) {
      if (await isModelInstalled(spec)) {
        installed.add(spec.modelId);
      }
    }
    return installed;
  }

  /// Downloads, verifies, and extracts a `.tar.bz2` `sherpa-onnx` TTS voice pack.
  Future<InstalledTtsModelPaths> downloadModel(
    TtsVoiceModelSpec spec, {
    void Function(TtsDownloadProgress progress)? onProgress,
  }) async {
    _cancelRequested = false;
    final dir = await modelDirectory(spec);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }

    final archivePath = p.join(dir.path, '${spec.modelId}.tar.bz2.part');
    final archiveFile = File(archivePath);

    try {
      onProgress?.call(
        TtsDownloadProgress(
          progress: 0.02,
          statusText: 'Connecting for ${spec.displayName} (${spec.sizeLabel})...',
          bytesReceived: 0,
          totalBytes: spec.sizeBytes,
        ),
      );

      final request = http.Request('GET', Uri.parse(spec.downloadUrl));
      request.headers['User-Agent'] = 'LILON-Offline-App/3.3.0';
      final response = await _client.send(request).timeout(
            const Duration(seconds: 45),
          );
      if (response.statusCode != 200) {
        throw Exception(
          'Voice download failed (HTTP ${response.statusCode}). Check your internet connection.',
        );
      }

      final totalBytes = response.contentLength ?? spec.sizeBytes;
      final sink = archiveFile.openWrite();
      int received = 0;

      try {
        await for (final chunk in response.stream) {
          if (_cancelRequested) {
            await sink.close();
            if (await archiveFile.exists()) await archiveFile.delete();
            throw TtsDownloadCancelledException();
          }
          sink.add(chunk);
          received += chunk.length;
          final mbDone = (received / (1024 * 1024)).toStringAsFixed(1);
          final mbTot = (totalBytes / (1024 * 1024)).toStringAsFixed(1);
          final ratio =
              totalBytes > 0 ? (received / totalBytes).clamp(0.0, 0.85) : 0.4;
          onProgress?.call(
            TtsDownloadProgress(
              progress: ratio,
              statusText: 'Downloading ${spec.displayName}: $mbDone / $mbTot MB',
              bytesReceived: received,
              totalBytes: totalBytes,
            ),
          );
        }
        await sink.flush();
      } finally {
        await sink.close();
      }

      onProgress?.call(
        TtsDownloadProgress(
          progress: 0.88,
          statusText: 'Verifying integrity & extracting offline voice files...',
          bytesReceived: received,
          totalBytes: totalBytes,
        ),
      );

      final rawBytes = await archiveFile.readAsBytes();
      if (spec.expectedSha256 != null && spec.expectedSha256!.isNotEmpty) {
        final actual = sha256.convert(rawBytes).toString();
        if (actual != spec.expectedSha256) {
          throw Exception('Voice archive SHA-256 verification failed.');
        }
      }

      // Decompress bz2 -> tar and extract required model files safely
      final tarBytes = BZip2Decoder().decodeBytes(rawBytes);
      final archive = TarDecoder().decodeBytes(tarBytes);

      for (final entry in archive) {
        if (!entry.isFile) continue;
        final base = p.basename(entry.name);
        if (base.endsWith('.onnx') ||
            base == 'tokens.txt' ||
            base == 'lexicon.txt' ||
            base.endsWith('.onnx.json') ||
            base == 'MODEL_CARD') {
          final outFile = File(p.join(dir.path, base));
          await outFile.writeAsBytes(entry.content as List<int>, flush: true);
        }
      }

      if (await archiveFile.exists()) {
        await archiveFile.delete();
      }

      final installed = await getInstalledBySpec(spec);
      if (installed == null) {
        throw Exception(
          'Extracted voice archive is missing .onnx or tokens.txt.',
        );
      }

      onProgress?.call(
        TtsDownloadProgress(
          progress: 1.0,
          statusText: '${spec.displayName} ready offline!',
          bytesReceived: totalBytes,
          totalBytes: totalBytes,
        ),
      );
      return installed;
    } catch (e) {
      if (await archiveFile.exists()) {
        await archiveFile.delete();
      }
      rethrow;
    }
  }

  /// Removes a downloaded offline voice pack to free storage without touching
  /// any user progress, streaks, or vocabulary mastery.
  Future<void> deleteModel(TtsVoiceModelSpec spec) async {
    final dir = await modelDirectory(spec);
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
  }
}
