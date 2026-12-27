import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

/// Thrown when a local `.wav` clip fails read-only RIFF/WAVE header validation.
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
  final String first12BytesHex;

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
    this.first12BytesHex = '',
  });

  bool get isValidPcm =>
      riffHeader == 'RIFF' &&
      waveHeader == 'WAVE' &&
      audioFormat == 1 &&
      channels >= 1 &&
      channels <= 2 &&
      sampleRate >= 8000 &&
      sampleRate <= 96000 &&
      (bitsPerSample == 8 ||
          bitsPerSample == 16 ||
          bitsPerSample == 24 ||
          bitsPerSample == 32) &&
      dataSizeBytes > 0 &&
      durationSeconds >= 0.05;

  String describe({String? vocabId}) {
    final prefix = vocabId != null && vocabId.isNotEmpty
        ? 'vocab_id=$vocabId '
        : '';
    return 'WAV[${prefix}path=$path exists=true bytes=$fileSizeBytes '
        'first12=($first12BytesHex) header=$riffHeader/$waveHeader fmt=$audioFormat '
        'ch=$channels sr=${sampleRate}Hz bps=${bitsPerSample}bit '
        'data=${dataSizeBytes}B duration=${durationSeconds.toStringAsFixed(2)}s]';
  }
}

/// Strictly read-only RIFF/WAVE validator and diagnostic inspector.
///
/// Never rewrites, strips, pads, or resamples audio bytes on disk — each OS
/// audio stack (Windows MediaFoundation/WASAPI, Android AudioTrack, macOS
/// AVFoundation, Linux GStreamer) decodes the unmodified full-length `.wav`
/// file natively.
class WavAudioInspector {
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

      if (chunkId == 'fmt ' &&
          chunkSize >= 16 &&
          payloadStart + 16 <= bytes.length) {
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

      // WAV chunks are word-aligned (even byte boundary)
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
      throw WavValidationException(
        path,
        'Missing or empty data chunk in WAV file',
      );
    }

    final expectedByteRate = sampleRate * channels * (bitsPerSample ~/ 8);
    final effectiveByteRate = byteRate > 0 ? byteRate : expectedByteRate;
    if (effectiveByteRate <= 0) {
      throw WavValidationException(path, 'Invalid WAV byteRate/sampleRate');
    }

    final duration = dataSize / effectiveByteRate;
    final first12Hex = bytes
        .sublist(0, 12)
        .map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase())
        .join(' ');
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
      first12BytesHex: first12Hex,
    );
    if (!info.isValidPcm) {
      throw WavValidationException(
        path,
        'WAV failed PCM validation: ${info.describe()}',
      );
    }
    return info;
  }
}
