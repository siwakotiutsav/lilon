import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

enum WhisperModelTier {
  tiny(
    id: 'sherpa-onnx-whisper-tiny-multilingual-int8',
    displayName: 'Whisper Tiny Multilingual (int8)',
    version: '1.0.0',
    license: 'MIT (OpenAI Whisper) / Apache-2.0 (sherpa-onnx)',
    encoderFileName: 'tiny-encoder.int8.onnx',
    decoderFileName: 'tiny-decoder.int8.onnx',
    tokensFileName: 'tiny-tokens.txt',
    summary: 'Fastest & lightest (~99 MB). Verified for Spanish & English; experimental for Nepali, Hindi & Mandarin.',
  ),
  base(
    id: 'sherpa-onnx-whisper-base-multilingual-int8',
    displayName: 'Whisper Base Multilingual (int8)',
    version: '1.0.0',
    license: 'MIT (OpenAI Whisper) / Apache-2.0 (sherpa-onnx)',
    encoderFileName: 'base-encoder.int8.onnx',
    decoderFileName: 'base-decoder.int8.onnx',
    tokensFileName: 'base-tokens.txt',
    summary: 'Higher multilingual accuracy (~153 MB). Recommended if practicing Nepali, Hindi, or Mandarin offline.',
  );

  final String id;
  final String displayName;
  final String version;
  final String license;
  final String encoderFileName;
  final String decoderFileName;
  final String tokensFileName;
  final String summary;

  const WhisperModelTier({
    required this.id,
    required this.displayName,
    required this.version,
    required this.license,
    required this.encoderFileName,
    required this.decoderFileName,
    required this.tokensFileName,
    required this.summary,
  });

  List<WhisperModelFileSpec> get files =>
      this == WhisperModelTier.tiny
          ? WhisperModelManager.tinyFiles
          : WhisperModelManager.baseFiles;

  int get totalBytes => files.fold<int>(0, (s, f) => s + f.expectedBytes);

  String get sizeLabel =>
      '${(totalBytes / (1024 * 1024)).toStringAsFixed(0)} MB';
}

class WhisperModelFileSpec {
  final String fileName;
  final String label;
  final String downloadUrl;
  final int expectedBytes;
  final String sha256Hex;

  const WhisperModelFileSpec({
    required this.fileName,
    required this.label,
    required this.downloadUrl,
    required this.expectedBytes,
    required this.sha256Hex,
  });
}

class WhisperModelPaths {
  final WhisperModelTier tier;
  final String encoderPath;
  final String decoderPath;
  final String tokensPath;

  const WhisperModelPaths({
    this.tier = WhisperModelTier.tiny,
    required this.encoderPath,
    required this.decoderPath,
    required this.tokensPath,
  });
}

class WhisperDownloadProgress {
  final double progress;
  final int receivedBytes;
  final int totalBytes;
  final String statusText;
  final bool verifying;

  const WhisperDownloadProgress({
    required this.progress,
    required this.receivedBytes,
    required this.totalBytes,
    required this.statusText,
    this.verifying = false,
  });
}

class WhisperDownloadCancelledException implements Exception {
  const WhisperDownloadCancelledException();
  @override
  String toString() => 'Download cancelled.';
}

/// Manages optional, on-demand downloading, cancellation, SHA-256 integrity
/// verification, versioning, and removal of quantized `int8` multilingual
/// Whisper models for `sherpa_onnx` (Tiny ~99 MB and Base ~153 MB).
class WhisperModelManager {
  // Backward-compatible static aliases
  static const String modelId = 'sherpa-onnx-whisper-tiny-multilingual-int8';
  static const String modelDisplayName =
      'Multilingual Whisper Tiny (int8, Offline ASR)';
  static const String tinyBaseUrl =
      'https://huggingface.co/csukuangfj/sherpa-onnx-whisper-tiny/resolve/main';
  static const String baseBaseUrl =
      'https://huggingface.co/csukuangfj/sherpa-onnx-whisper-base/resolve/main';

  static const List<WhisperModelFileSpec> tinyFiles = [
    WhisperModelFileSpec(
      fileName: 'tiny-tokens.txt',
      label: 'Vocabulary tokens',
      downloadUrl: '$tinyBaseUrl/tiny-tokens.txt',
      expectedBytes: 816730,
      sha256Hex:
          'b34b360dbb493e781e479794586d661700670d65564001f23024971d1f2fa126',
    ),
    WhisperModelFileSpec(
      fileName: 'tiny-encoder.int8.onnx',
      label: 'Audio encoder (tiny int8)',
      downloadUrl: '$tinyBaseUrl/tiny-encoder.int8.onnx',
      expectedBytes: 12937772,
      sha256Hex:
          'd24fb083ae3b1041fc24e97971d60e280c9342201fbb67b0ab428a8b4a51a434',
    ),
    WhisperModelFileSpec(
      fileName: 'tiny-decoder.int8.onnx',
      label: 'Multilingual decoder (tiny int8)',
      downloadUrl: '$tinyBaseUrl/tiny-decoder.int8.onnx',
      expectedBytes: 89855401,
      sha256Hex:
          'd2fece8dd42771f1df975c6c0445770d0c292bf7547c2cae04a6c0cc57540925',
    ),
  ];

  static const List<WhisperModelFileSpec> baseFiles = [
    WhisperModelFileSpec(
      fileName: 'base-tokens.txt',
      label: 'Vocabulary tokens',
      downloadUrl: '$baseBaseUrl/base-tokens.txt',
      expectedBytes: 816730,
      sha256Hex:
          'b34b360dbb493e781e479794586d661700670d65564001f23024971d1f2fa126',
    ),
    WhisperModelFileSpec(
      fileName: 'base-encoder.int8.onnx',
      label: 'Audio encoder (base int8)',
      downloadUrl: '$baseBaseUrl/base-encoder.int8.onnx',
      expectedBytes: 29120534,
      sha256Hex:
          '0b8fb1304b6109976038efff5ace81720e00386f3ff6b54ee8c75291ca0a1e11',
    ),
    WhisperModelFileSpec(
      fileName: 'base-decoder.int8.onnx',
      label: 'Multilingual decoder (base int8)',
      downloadUrl: '$baseBaseUrl/base-decoder.int8.onnx',
      expectedBytes: 130672026,
      sha256Hex:
          '9759d217388a01b3a4c7c15533201067b48ae819c4daafc8624e64b9409dc02d',
    ),
  ];

  static const List<WhisperModelFileSpec> requiredFiles = tinyFiles;

  static int get totalExpectedBytes => tinyFiles.fold<int>(
        0,
        (sum, f) => sum + f.expectedBytes,
      );

  static String get totalSizeLabel =>
      '${(totalExpectedBytes / (1024 * 1024)).toStringAsFixed(0)} MB';

  final http.Client _client;
  final Future<Directory> Function()? _directoryResolver;
  final List<WhisperModelFileSpec>? _overrideFiles;
  bool _cancelRequested = false;

  WhisperModelManager({
    http.Client? client,
    Future<Directory> Function()? directoryResolver,
    List<WhisperModelFileSpec>? files,
  })  : _client = client ?? http.Client(),
        _directoryResolver = directoryResolver,
        _overrideFiles = files;

  List<WhisperModelFileSpec> _filesForTier(WhisperModelTier tier) =>
      _overrideFiles ?? tier.files;

  void cancelDownload() {
    _cancelRequested = true;
  }

  Future<Directory> getModelDirectory({
    WhisperModelTier tier = WhisperModelTier.tiny,
  }) async {
    final baseDir = _directoryResolver != null
        ? await _directoryResolver()
        : await getApplicationSupportDirectory();
    final dir = Directory(p.join(baseDir.path, 'whisper_models', tier.id));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// Checks whether a specific tier (or ANY installed Whisper tier when
  /// [tier] is omitted) is installed cleanly on device.
  Future<bool> isModelInstalled({WhisperModelTier? tier}) async {
    if (tier != null) {
      return _isTierInstalled(tier);
    }
    if (await _isTierInstalled(WhisperModelTier.base)) return true;
    return _isTierInstalled(WhisperModelTier.tiny);
  }

  Future<bool> _isTierInstalled(WhisperModelTier tier) async {
    try {
      final dir = await getModelDirectory(tier: tier);
      for (final spec in _filesForTier(tier)) {
        final file = File(p.join(dir.path, spec.fileName));
        if (!await file.exists()) return false;
        if (await file.length() != spec.expectedBytes) return false;
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> verifyIntegrity({
    WhisperModelTier tier = WhisperModelTier.tiny,
  }) async {
    try {
      final dir = await getModelDirectory(tier: tier);
      for (final spec in _filesForTier(tier)) {
        final file = File(p.join(dir.path, spec.fileName));
        if (!await file.exists()) return false;
        if (await file.length() != spec.expectedBytes) return false;
        final hash = await computeFileSha256(file);
        if (hash.toLowerCase() != spec.sha256Hex.toLowerCase()) {
          return false;
        }
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Resolves the best installed Whisper model paths (prefers [preferredTier],
  /// otherwise falls back to whichever verified multilingual tier is installed).
  Future<WhisperModelPaths?> getInstalledPaths({
    WhisperModelTier? preferredTier,
  }) async {
    final candidates = preferredTier != null
        ? [
            preferredTier,
            ...WhisperModelTier.values.where((t) => t != preferredTier),
          ]
        : [WhisperModelTier.base, WhisperModelTier.tiny];

    for (final tier in candidates) {
      if (await _isTierInstalled(tier)) {
        final dir = await getModelDirectory(tier: tier);
        return WhisperModelPaths(
          tier: tier,
          encoderPath: p.join(dir.path, tier.encoderFileName),
          decoderPath: p.join(dir.path, tier.decoderFileName),
          tokensPath: p.join(dir.path, tier.tokensFileName),
        );
      }
    }
    return null;
  }

  Future<int> getTotalStorageBytes() async {
    int total = 0;
    for (final tier in WhisperModelTier.values) {
      try {
        final dir = await getModelDirectory(tier: tier);
        for (final spec in _filesForTier(tier)) {
          final file = File(p.join(dir.path, spec.fileName));
          if (await file.exists()) {
            total += await file.length();
          }
        }
      } catch (_) {}
    }
    return total;
  }

  /// Downloads all missing files for [tier] with live progress, cancellation
  /// support, and streaming SHA-256 verification.
  Future<WhisperModelPaths> downloadModel({
    WhisperModelTier tier = WhisperModelTier.tiny,
    void Function(WhisperDownloadProgress progress)? onProgress,
  }) async {
    _cancelRequested = false;
    final files = _filesForTier(tier);
    final dir = await getModelDirectory(tier: tier);
    final totalAllBytes = files.fold<int>(0, (s, f) => s + f.expectedBytes);
    int completedPriorBytes = 0;

    for (final spec in files) {
      if (_cancelRequested) throw const WhisperDownloadCancelledException();

      final targetFile = File(p.join(dir.path, spec.fileName));

      if (await targetFile.exists() &&
          await targetFile.length() == spec.expectedBytes) {
        onProgress?.call(
          WhisperDownloadProgress(
            progress: (completedPriorBytes + spec.expectedBytes) /
                totalAllBytes.clamp(1, 1 << 30),
            receivedBytes: completedPriorBytes + spec.expectedBytes,
            totalBytes: totalAllBytes,
            statusText: 'Verifying ${spec.label}...',
            verifying: true,
          ),
        );
        final existingHash = await computeFileSha256(targetFile);
        if (existingHash.toLowerCase() == spec.sha256Hex.toLowerCase()) {
          completedPriorBytes += spec.expectedBytes;
          continue;
        }
      }

      final partFile = File(p.join(dir.path, '${spec.fileName}.part'));
      if (await partFile.exists()) {
        await partFile.delete();
      }

      final req = http.Request('GET', Uri.parse(spec.downloadUrl));
      req.headers['User-Agent'] = 'LILON-Offline-Android';

      http.StreamedResponse response;
      try {
        response =
            await _client.send(req).timeout(const Duration(seconds: 30));
      } on TimeoutException {
        throw Exception(
          'Download timed out while fetching ${spec.label}. Check your internet connection and retry.',
        );
      } on SocketException {
        throw Exception(
          'No internet connection. Connect to Wi-Fi to download the offline speech model.',
        );
      }

      if (response.statusCode != 200) {
        throw Exception(
          'Could not download ${spec.label} (HTTP ${response.statusCode}).',
        );
      }

      final sink = partFile.openWrite();
      final digestSink = _DigestSink();
      final hashInput = sha256.startChunkedConversion(digestSink);
      int fileReceived = 0;

      try {
        await for (final chunk in response.stream) {
          if (_cancelRequested) {
            throw const WhisperDownloadCancelledException();
          }
          sink.add(chunk);
          hashInput.add(chunk);
          fileReceived += chunk.length;
          final overallReceived = completedPriorBytes + fileReceived;
          final mbDone = (overallReceived / (1024 * 1024)).toStringAsFixed(1);
          final mbTotal = (totalAllBytes / (1024 * 1024)).toStringAsFixed(1);
          onProgress?.call(
            WhisperDownloadProgress(
              progress: (overallReceived / totalAllBytes).clamp(0.0, 0.99),
              receivedBytes: overallReceived,
              totalBytes: totalAllBytes,
              statusText: 'Downloading ${spec.label} ($mbDone / $mbTotal MB)',
            ),
          );
        }
        await sink.flush();
        await sink.close();
        hashInput.close();
      } catch (e) {
        await sink.close();
        if (await partFile.exists()) {
          await partFile.delete();
        }
        rethrow;
      }

      onProgress?.call(
        WhisperDownloadProgress(
          progress:
              ((completedPriorBytes + fileReceived) / totalAllBytes).clamp(0.0, 0.99),
          receivedBytes: completedPriorBytes + fileReceived,
          totalBytes: totalAllBytes,
          statusText: 'Verifying SHA-256 for ${spec.label}...',
          verifying: true,
        ),
      );

      final actualHash = digestSink.value?.toString() ?? '';
      if (actualHash.toLowerCase() != spec.sha256Hex.toLowerCase()) {
        await partFile.delete();
        throw Exception(
          'Integrity check failed for ${spec.label}. File may have been corrupted during download — please retry.',
        );
      }

      if (await targetFile.exists()) {
        await targetFile.delete();
      }
      await partFile.rename(targetFile.path);
      completedPriorBytes += spec.expectedBytes;
    }

    onProgress?.call(
      WhisperDownloadProgress(
        progress: 1.0,
        receivedBytes: totalAllBytes,
        totalBytes: totalAllBytes,
        statusText: '${tier.displayName} ready offline!',
      ),
    );

    return WhisperModelPaths(
      tier: tier,
      encoderPath: p.join(dir.path, tier.encoderFileName),
      decoderPath: p.join(dir.path, tier.decoderFileName),
      tokensPath: p.join(dir.path, tier.tokensFileName),
    );
  }

  Future<void> deleteModel({WhisperModelTier? tier}) async {
    final targets = tier != null ? [tier] : WhisperModelTier.values;
    for (final t in targets) {
      final dir = await getModelDirectory(tier: t);
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    }
  }

  static Future<String> computeFileSha256(File file) async {
    final digestSink = _DigestSink();
    final hashInput = sha256.startChunkedConversion(digestSink);
    await for (final chunk in file.openRead()) {
      hashInput.add(chunk);
    }
    hashInput.close();
    return digestSink.value?.toString() ?? '';
  }
}

class _DigestSink implements Sink<Digest> {
  Digest? value;

  @override
  void add(Digest data) => value = data;

  @override
  void close() {}
}
