import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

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
  final String encoderPath;
  final String decoderPath;
  final String tokensPath;

  const WhisperModelPaths({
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

/// Manages optional, on-demand downloading, SHA-256 integrity verification,
/// and local storage of the quantized `int8` multilingual Whisper `tiny` model
/// for `sherpa_onnx` — keeping the base Android APK lightweight.
class WhisperModelManager {
  static const String modelId = 'sherpa-onnx-whisper-tiny-multilingual-int8';
  static const String modelDisplayName =
      'Multilingual Whisper Tiny (int8, Spanish-locked)';
  static const String baseUrl =
      'https://huggingface.co/csukuangfj/sherpa-onnx-whisper-tiny/resolve/main';

  static const List<WhisperModelFileSpec> requiredFiles = [
    WhisperModelFileSpec(
      fileName: 'tiny-tokens.txt',
      label: 'Vocabulary tokens',
      downloadUrl: '$baseUrl/tiny-tokens.txt',
      expectedBytes: 816730,
      sha256Hex:
          'b34b360dbb493e781e479794586d661700670d65564001f23024971d1f2fa126',
    ),
    WhisperModelFileSpec(
      fileName: 'tiny-encoder.int8.onnx',
      label: 'Audio encoder (int8)',
      downloadUrl: '$baseUrl/tiny-encoder.int8.onnx',
      expectedBytes: 12937772,
      sha256Hex:
          'd24fb083ae3b1041fc24e97971d60e280c9342201fbb67b0ab428a8b4a51a434',
    ),
    WhisperModelFileSpec(
      fileName: 'tiny-decoder.int8.onnx',
      label: 'Spanish decoder (int8)',
      downloadUrl: '$baseUrl/tiny-decoder.int8.onnx',
      expectedBytes: 89855401,
      sha256Hex:
          'd2fece8dd42771f1df975c6c0445770d0c292bf7547c2cae04a6c0cc57540925',
    ),
  ];

  static int get totalExpectedBytes => requiredFiles.fold<int>(
        0,
        (sum, f) => sum + f.expectedBytes,
      );

  static String get totalSizeLabel =>
      '${(totalExpectedBytes / (1024 * 1024)).toStringAsFixed(0)} MB';

  final http.Client _client;
  final Future<Directory> Function()? _directoryResolver;
  final List<WhisperModelFileSpec> _files;

  WhisperModelManager({
    http.Client? client,
    Future<Directory> Function()? directoryResolver,
    List<WhisperModelFileSpec>? files,
  })  : _client = client ?? http.Client(),
        _directoryResolver = directoryResolver,
        _files = files ?? requiredFiles;

  Future<Directory> getModelDirectory() async {
    final baseDir = _directoryResolver != null
        ? await _directoryResolver()
        : await getApplicationSupportDirectory();
    final dir = Directory(p.join(baseDir.path, 'whisper_models', modelId));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// Fast check: returns true if all 3 Whisper files exist with expected sizes.
  Future<bool> isModelInstalled() async {
    try {
      final dir = await getModelDirectory();
      for (final spec in _files) {
        final file = File(p.join(dir.path, spec.fileName));
        if (!await file.exists()) return false;
        final len = await file.length();
        if (len != spec.expectedBytes) return false;
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Full cryptographic SHA-256 verification of all installed model files.
  Future<bool> verifyIntegrity() async {
    try {
      final dir = await getModelDirectory();
      for (final spec in _files) {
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

  Future<WhisperModelPaths?> getInstalledPaths() async {
    if (!await isModelInstalled()) return null;
    final dir = await getModelDirectory();
    return WhisperModelPaths(
      encoderPath: p.join(dir.path, 'tiny-encoder.int8.onnx'),
      decoderPath: p.join(dir.path, 'tiny-decoder.int8.onnx'),
      tokensPath: p.join(dir.path, 'tiny-tokens.txt'),
    );
  }

  Future<int> getInstalledSizeBytes() async {
    try {
      final dir = await getModelDirectory();
      int total = 0;
      for (final spec in _files) {
        final file = File(p.join(dir.path, spec.fileName));
        if (await file.exists()) {
          total += await file.length();
        }
      }
      return total;
    } catch (_) {
      return 0;
    }
  }

  /// Downloads all missing or unverified Whisper model files with live progress
  /// and streaming SHA-256 verification (atomic write via `.part` files).
  Future<WhisperModelPaths> downloadModel({
    void Function(WhisperDownloadProgress progress)? onProgress,
  }) async {
    final dir = await getModelDirectory();
    final totalAllBytes = _files.fold<int>(0, (s, f) => s + f.expectedBytes);
    int completedPriorBytes = 0;

    for (final spec in _files) {
      final targetFile = File(p.join(dir.path, spec.fileName));

      // Skip already-verified files so interrupted downloads resume cleanly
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
      req.headers['User-Agent'] = 'SpanishLingoOffline-Android';

      http.StreamedResponse response;
      try {
        response = await _client
            .send(req)
            .timeout(const Duration(seconds: 30));
      } on TimeoutException {
        throw Exception(
          'Download timed out while fetching ${spec.label}. Check your internet connection and retry.',
        );
      } on SocketException {
        throw Exception(
          'No internet connection. Connect to Wi-Fi to download the offline Spanish voice pack.',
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
          sink.add(chunk);
          hashInput.add(chunk);
          fileReceived += chunk.length;
          final overallReceived = completedPriorBytes + fileReceived;
          final mbDone =
              (overallReceived / (1024 * 1024)).toStringAsFixed(1);
          final mbTotal =
              (totalAllBytes / (1024 * 1024)).toStringAsFixed(1);
          onProgress?.call(
            WhisperDownloadProgress(
              progress:
                  (overallReceived / totalAllBytes).clamp(0.0, 0.99),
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
          progress: ((completedPriorBytes + fileReceived) / totalAllBytes)
              .clamp(0.0, 0.99),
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
        statusText: 'Offline Spanish Whisper ready!',
      ),
    );

    return WhisperModelPaths(
      encoderPath: p.join(dir.path, 'tiny-encoder.int8.onnx'),
      decoderPath: p.join(dir.path, 'tiny-decoder.int8.onnx'),
      tokensPath: p.join(dir.path, 'tiny-tokens.txt'),
    );
  }

  Future<void> deleteModel() async {
    final dir = await getModelDirectory();
    if (await dir.exists()) {
      await dir.delete(recursive: true);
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
