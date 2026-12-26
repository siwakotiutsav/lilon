import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

/// Thrown when a local `.wav` clip fails RIFF/WAVE header or PCM validation.
class WavValidationException implements Exception {
  final String path;
  final String reason;

  const WavValidationException(this.path, this.reason);

  @override
  String toString() => 'WavValidationException($path): $reason';
}

/// Decoded structural metadata for a PCM WAV audio file.
class WavAudioInfo {
  final String path;
  final int fileSizeBytes;
  final String riffHeader;
  final String waveHeader;
  final int audioFormat; // 1 = uncompressed PCM
  final int channels;
  final int sampleRate;
  final int byteRate;
  final int blockAlign;
  final int bitsPerSample;
  final int dataOffset;
  final int dataSizeBytes;
  final double durationSeconds;

  const WavAudioInfo({
    required this.path,
    required this.fileSizeBytes,
    required this.riffHeader,
    required this.waveHeader,
    required this.audioFormat,
    required this.channels,
    required this.sampleRate,
    required this.byteRate,
    required this.blockAlign,
    required this.bitsPerSample,
    required this.dataOffset,
    required this.dataSizeBytes,
    required this.durationSeconds,
  });

  bool get isValidPcm =>
      riffHeader == 'RIFF' &&
      waveHeader == 'WAVE' &&
      audioFormat == 1 &&
      channels >= 1 &&
      channels <= 2 &&
      sampleRate >= 8000 &&
      sampleRate <= 96000 &&
      (bitsPerSample == 8 || bitsPerSample == 16 || bitsPerSample == 24 || bitsPerSample == 32) &&
      dataSizeBytes > 0 &&
      durationSeconds >= 0.05;

  String describe() {
    return 'WAV[$path]: ${fileSizeBytes}B, ${durationSeconds.toStringAsFixed(2)}s, '
        'header=$riffHeader/$waveHeader, fmt=$audioFormat, ch=$channels, '
        'sr=${sampleRate}Hz, bps=${bitsPerSample}bit, data=${dataSizeBytes}B';
  }
}

/// Validates RIFF/WAVE headers before playback and prepares clean 44.1 kHz
/// 16-bit PCM WAV buffers with trailing silence padding so Windows
/// MediaFoundation / WASAPI, Linux GStreamer, macOS AVFoundation, and Android
/// MediaPlayer play the full human utterance without 1-second truncation or
/// low-sample-rate resampler hiss.
class WavAudioInspector {
  static const int desktopTargetSampleRate = 44100;
  static const int trailingSilenceMs = 350;

  static WavAudioInfo inspectFile(String filePath) {
    final normalized = p.normalize(File(filePath).absolute.path);
    final file = File(normalized);
    if (!file.existsSync()) {
      throw WavValidationException(normalized, 'File does not exist');
    }
    final bytes = file.readAsBytesSync();
    return inspectBytes(bytes, path: normalized);
  }

  static WavAudioInfo inspectBytes(Uint8List bytes, {String path = '<memory>'}) {
    if (bytes.length < 44) {
      throw WavValidationException(
        path,
        'File too small (${bytes.length} bytes < 44-byte WAV header)',
      );
    }

    final riff = String.fromCharCodes(bytes.sublist(0, 4));
    final wave = String.fromCharCodes(bytes.sublist(8, 12));
    if (riff != 'RIFF' || wave != 'WAVE') {
      final first12 = bytes
          .sublist(0, 12)
          .map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase())
          .join(' ');
      throw WavValidationException(
        path,
        'Invalid RIFF/WAVE header (first 12 bytes: $first12)',
      );
    }

    final bd = ByteData.sublistView(bytes);
    int offset = 12;
    int? audioFormat;
    int? channels;
    int? sampleRate;
    int? byteRate;
    int? blockAlign;
    int? bitsPerSample;
    int? dataOffset;
    int? dataSize;

    while (offset + 8 <= bytes.length) {
      final chunkId = String.fromCharCodes(bytes.sublist(offset, offset + 4));
      final chunkSize = bd.getUint32(offset + 4, Endian.little);
      final payloadStart = offset + 8;

      if (chunkId == 'fmt ' && chunkSize >= 16 && payloadStart + 16 <= bytes.length) {
        audioFormat = bd.getUint16(payloadStart, Endian.little);
        channels = bd.getUint16(payloadStart + 2, Endian.little);
        sampleRate = bd.getUint32(payloadStart + 4, Endian.little);
        byteRate = bd.getUint32(payloadStart + 8, Endian.little);
        blockAlign = bd.getUint16(payloadStart + 12, Endian.little);
        bitsPerSample = bd.getUint16(payloadStart + 14, Endian.little);
      } else if (chunkId == 'data') {
        dataOffset = payloadStart;
        final available = bytes.length - payloadStart;
        dataSize = chunkSize <= available ? chunkSize : available;
        break;
      }

      // Chunks are word-aligned (even byte boundary)
      final paddedSize = chunkSize + (chunkSize.isOdd ? 1 : 0);
      if (paddedSize <= 0) break;
      offset = payloadStart + paddedSize;
    }

    if (audioFormat == null ||
        channels == null ||
        sampleRate == null ||
        byteRate == null ||
        blockAlign == null ||
        bitsPerSample == null) {
      throw WavValidationException(path, 'Missing fmt chunk in WAV file');
    }
    if (audioFormat != 1) {
      throw WavValidationException(
        path,
        'Unsupported WAV audioFormat=$audioFormat (expected 1=PCM)',
      );
    }
    if (dataOffset == null || dataSize == null || dataSize <= 0) {
      throw WavValidationException(path, 'Missing or empty data chunk in WAV file');
    }
    final expectedByteRate = sampleRate * channels * (bitsPerSample ~/ 8);
    final effectiveByteRate = byteRate > 0 ? byteRate : expectedByteRate;
    if (effectiveByteRate <= 0) {
      throw WavValidationException(path, 'Invalid WAV byteRate/sampleRate');
    }

    final duration = dataSize / effectiveByteRate;
    final info = WavAudioInfo(
      path: path,
      fileSizeBytes: bytes.length,
      riffHeader: riff,
      waveHeader: wave,
      audioFormat: audioFormat,
      channels: channels,
      sampleRate: sampleRate,
      byteRate: effectiveByteRate,
      blockAlign: blockAlign,
      bitsPerSample: bitsPerSample,
      dataOffset: dataOffset,
      dataSizeBytes: dataSize,
      durationSeconds: duration,
    );
    if (!info.isValidPcm) {
      throw WavValidationException(path, 'WAV failed PCM validation: ${info.describe()}');
    }
    return info;
  }

  /// Renders a clean 44.1 kHz 16-bit PCM WAV with [trailingSilenceMs] padding
  /// (and optional gentle speed scaling) into a temporary playback file without
  /// modifying the SHA-256-verified cached source file.
  ///
  /// Why: Windows MediaFoundation (`audioplayers_windows`) drops the tail of
  /// short 16 kHz mono WAVs when WASAPI flushes on EOF and can produce hiss
  /// when resampling 16 kHz mono streams in real time. Providing a canonical
  /// 44.1 kHz 16-bit PCM WAV with a 350ms silent tail guarantees full, crisp
  /// playback on Windows, Linux, macOS, and Android.
  static Uint8List buildNormalizedPlaybackWavBytes(
    Uint8List sourceBytes, {
    required WavAudioInfo info,
    int targetSampleRate = desktopTargetSampleRate,
    int padSilenceMs = trailingSilenceMs,
  }) {
    if (info.bitsPerSample != 16 || info.audioFormat != 1) {
      return sourceBytes;
    }

    final srcChannels = info.channels;
    final bytesPerFrame = srcChannels * 2;
    final srcFrameCount = info.dataSizeBytes ~/ bytesPerFrame;
    if (srcFrameCount <= 0) return sourceBytes;

    final srcBd = ByteData.sublistView(
      sourceBytes,
      info.dataOffset,
      info.dataOffset + srcFrameCount * bytesPerFrame,
    );

    final ratio = targetSampleRate / info.sampleRate;
    final resampledFrames = (srcFrameCount * ratio).round();
    final padFrames = ((targetSampleRate * padSilenceMs) / 1000).round();
    final totalFrames = resampledFrames + padFrames;
    final outDataBytes = totalFrames * bytesPerFrame;

    final out = Uint8List(44 + outDataBytes);
    final outBd = ByteData.sublistView(out);

    // RIFF header
    out.setRange(0, 4, 'RIFF'.codeUnits);
    outBd.setUint32(4, 36 + outDataBytes, Endian.little);
    out.setRange(8, 12, 'WAVE'.codeUnits);
    // fmt chunk
    out.setRange(12, 16, 'fmt '.codeUnits);
    outBd.setUint32(16, 16, Endian.little);
    outBd.setUint16(20, 1, Endian.little); // PCM
    outBd.setUint16(22, srcChannels, Endian.little);
    outBd.setUint32(24, targetSampleRate, Endian.little);
    outBd.setUint32(28, targetSampleRate * bytesPerFrame, Endian.little);
    outBd.setUint16(32, bytesPerFrame, Endian.little);
    outBd.setUint16(34, 16, Endian.little);
    // data chunk
    out.setRange(36, 40, 'data'.codeUnits);
    outBd.setUint32(40, outDataBytes, Endian.little);

    // Linear-interpolation resample preserving full utterance duration & fidelity
    for (int f = 0; f < resampledFrames; f++) {
      final srcPos = f / ratio;
      final idx0 = srcPos.floor().clamp(0, srcFrameCount - 1);
      final idx1 = (idx0 + 1).clamp(0, srcFrameCount - 1);
      final frac = srcPos - idx0;

      for (int ch = 0; ch < srcChannels; ch++) {
        final s0 = srcBd.getInt16((idx0 * srcChannels + ch) * 2, Endian.little);
        final s1 = srcBd.getInt16((idx1 * srcChannels + ch) * 2, Endian.little);
        final sample = (s0 + (s1 - s0) * frac).round().clamp(-32768, 32767);
        outBd.setInt16(44 + (f * srcChannels + ch) * 2, sample, Endian.little);
      }
    }
    // Trailing silence frames remain 0 (already zero-initialized by Uint8List).
    return out;
  }

  /// Prepares a desktop-safe normalized playback file in temp storage when a
  /// PCM WAV has a low sample rate (<44.1 kHz) or needs trailing silence
  /// padding to prevent OS audio sink tail truncation.
  static Future<({String playbackPath, WavAudioInfo info})> preparePlaybackFile(
    String sourcePath, {
    required bool normalizeForDesktopSink,
  }) async {
    final normalized = p.normalize(File(sourcePath).absolute.path);
    final bytes = await File(normalized).readAsBytes();
    final info = inspectBytes(bytes, path: normalized);
    debugPrint('LILON Audio Verify -> ${info.describe()}');

    final needsNormalization = normalizeForDesktopSink &&
        info.bitsPerSample == 16 &&
        info.audioFormat == 1 &&
        info.sampleRate < desktopTargetSampleRate;

    if (!needsNormalization) {
      return (playbackPath: normalized, info: info);
    }

    final normalizedBytes = buildNormalizedPlaybackWavBytes(bytes, info: info);
    final cacheDir = Directory(p.join(Directory.systemTemp.path, 'lilon_wav_cache'));
    if (!await cacheDir.exists()) {
      await cacheDir.create(recursive: true);
    }
    final stem = p.basenameWithoutExtension(normalized);
    final outFile = File(
      p.join(cacheDir.path, '${stem}_${info.fileSizeBytes}_44k.wav'),
    );
    if (!await outFile.exists() ||
        await outFile.length() != normalizedBytes.length) {
      await outFile.writeAsBytes(normalizedBytes, flush: true);
    }
    debugPrint(
      'LILON Audio Normalized -> ${outFile.path} (${info.sampleRate}Hz -> '
      '${desktopTargetSampleRate}Hz + ${trailingSilenceMs}ms tail pad)',
    );
    return (playbackPath: outFile.path, info: info);
  }
}
