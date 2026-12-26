import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../utils/platform_support.dart';
import '../utils/wav_audio_inspector.dart';

/// Injectable backend interface for local & bundled audio file playback
/// (separate from TTS and ASR engines).
abstract class AudioPlayerBackend {
  Future<void> playFile(String filePath, {double playbackRate = 1.0});
  Future<void> playAsset(String assetPath, {double playbackRate = 1.0});
  Future<void> stop();
  Future<void> dispose();
}

/// Production cross-platform implementation powered by `audioplayers`.
///
/// Reliability & full-duration guarantees (Windows MediaFoundation, macOS
/// AVFoundation, Linux GStreamer, Android MediaPlayer):
/// - Strictly async and non-blocking on the UI isolate.
/// - Serializes playback requests with a monotonic token so rapid double-taps
///   or switching words mid-playback never deadlock native audio threads.
/// - Validates & logs every `.wav` file's `RIFF`/`WAVE` header, PCM format,
///   sample rate, channels, bits-per-sample, and duration before touching the
///   OS media engine.
/// - Uses `ReleaseMode.stop` (never `ReleaseMode.release`) so Windows
///   `audioplayers_windows` does NOT tear down `IMFMediaSource` mid-buffer.
/// - Normalizes low-rate (<44.1 kHz) community PCM WAV clips on desktop to
///   44.1 kHz with 350ms trailing silence padding so WASAPI/MediaFoundation
///   never clips the spoken word after ~1 second or introduces resampler hiss.
class DeviceAudioPlayerBackend implements AudioPlayerBackend {
  AudioPlayer? _player;
  bool _isActive = false;
  int _playEpoch = 0;

  Future<AudioPlayer> _ensurePlayer() async {
    if (_player != null) return _player!;
    final created = AudioPlayer();
    try {
      await created
          .setReleaseMode(ReleaseMode.stop)
          .timeout(const Duration(seconds: 2));
    } catch (e) {
      debugPrint('Audio setReleaseMode notice: $e');
    }
    _player = created;
    return created;
  }

  Future<void> _safeStopInternal() async {
    final player = _player;
    if (player == null) return;
    if (!_isActive && PlatformSupport.isDesktop) {
      return;
    }
    try {
      await player.stop().timeout(const Duration(seconds: 2));
    } catch (e) {
      debugPrint('Audio stop notice: $e');
      await _resetPlayerSafely();
    } finally {
      _isActive = false;
    }
  }

  Future<void> _resetPlayerSafely() async {
    final stale = _player;
    _player = null;
    _isActive = false;
    if (stale == null) return;
    try {
      await stale.dispose().timeout(const Duration(seconds: 2));
    } catch (_) {}
  }

  @override
  Future<void> playFile(String filePath, {double playbackRate = 1.0}) async {
    final token = ++_playEpoch;
    final normalizedPath = p.normalize(File(filePath).absolute.path);
    final file = File(normalizedPath);
    if (!await file.exists()) {
      throw FileSystemException('Audio file not found', normalizedPath);
    }
    final size = await file.length();
    if (size < 44) {
      throw FileSystemException(
        'Audio file is empty or corrupted ($size bytes)',
        normalizedPath,
      );
    }

    String effectivePlayPath = normalizedPath;
    final isWav = normalizedPath.toLowerCase().endsWith('.wav');
    if (isWav) {
      final prepared = await WavAudioInspector.preparePlaybackFile(
        normalizedPath,
        normalizeForDesktopSink: PlatformSupport.isDesktop,
      );
      effectivePlayPath = prepared.playbackPath;
    }

    if (token != _playEpoch) return;
    await _safeStopInternal();
    if (token != _playEpoch) return;

    final clampedRate = playbackRate.clamp(0.5, 1.5);
    try {
      final player = await _ensurePlayer();
      if (token != _playEpoch) return;
      _isActive = true;

      final source = DeviceFileSource(
        effectivePlayPath,
        mimeType: isWav ? 'audio/wav' : null,
      );
      await player.setSource(source).timeout(const Duration(seconds: 5));
      if (token != _playEpoch) return;

      // Reset position to 0 so repeated taps on the same clip always play from start
      try {
        await player.seek(Duration.zero).timeout(const Duration(seconds: 2));
      } catch (_) {}
      if (token != _playEpoch) return;

      await player.resume().timeout(const Duration(seconds: 5));
      if (token != _playEpoch) return;

      // Keep 1.0x default completely untouched to avoid distorting sample rate
      if ((clampedRate - 1.0).abs() > 0.02) {
        try {
          await player
              .setPlaybackRate(clampedRate)
              .timeout(const Duration(seconds: 2));
        } catch (e) {
          debugPrint('Playback rate notice: $e');
        }
      }
    } catch (e) {
      await _resetPlayerSafely();
      rethrow;
    }
  }

  @override
  Future<void> playAsset(String assetPath, {double playbackRate = 1.0}) async {
    final token = ++_playEpoch;
    final normalized = assetPath.startsWith('assets/')
        ? assetPath.substring('assets/'.length)
        : assetPath;
    if (normalized.trim().isEmpty) {
      throw ArgumentError('Asset path cannot be empty');
    }

    await _safeStopInternal();
    if (token != _playEpoch) return;

    final clampedRate = playbackRate.clamp(0.5, 1.5);
    try {
      final player = await _ensurePlayer();
      if (token != _playEpoch) return;
      _isActive = true;
      await player
          .play(
            AssetSource(
              normalized,
              mimeType: normalized.toLowerCase().endsWith('.wav')
                  ? 'audio/wav'
                  : null,
            ),
          )
          .timeout(const Duration(seconds: 5));
      if (token != _playEpoch) return;
      if ((clampedRate - 1.0).abs() > 0.02) {
        try {
          await player
              .setPlaybackRate(clampedRate)
              .timeout(const Duration(seconds: 2));
        } catch (e) {
          debugPrint('Asset playback rate notice: $e');
        }
      }
    } catch (e) {
      await _resetPlayerSafely();
      rethrow;
    }
  }

  @override
  Future<void> stop() async {
    _playEpoch++;
    await _safeStopInternal();
  }

  @override
  Future<void> dispose() async {
    _playEpoch++;
    await _resetPlayerSafely();
  }
}

/// Reusable Audio Playback Engine coordinating file/asset playback,
/// non-overlapping replay, rapid-tap protection, and playback speeds (0.75x–1.25x).
class AudioPlaybackEngine {
  final AudioPlayerBackend _backend;
  Future<void> _serialQueue = Future<void>.value();
  int _requestToken = 0;

  AudioPlaybackEngine({AudioPlayerBackend? backend})
      : _backend = backend ?? DeviceAudioPlayerBackend();

  Future<void> _enqueue(
    int token,
    Future<void> Function() action,
  ) {
    final next = _serialQueue.catchError((_) {}).then((_) async {
      if (token != _requestToken) return;
      await action();
    });
    _serialQueue = next.catchError((_) {});
    return next;
  }

  Future<void> playLocalFile(String path, {double speed = 1.0}) {
    final token = ++_requestToken;
    return _enqueue(token, () async {
      await _backend.playFile(path, playbackRate: speed.clamp(0.5, 1.5));
    });
  }

  Future<void> playBundledAsset(String assetPath, {double speed = 1.0}) {
    final token = ++_requestToken;
    return _enqueue(token, () async {
      await _backend.playAsset(assetPath, playbackRate: speed.clamp(0.5, 1.5));
    });
  }

  Future<void> stop() {
    final token = ++_requestToken;
    return _enqueue(token, () async {
      await _backend.stop();
    });
  }

  Future<void> dispose() {
    _requestToken++;
    return _backend.dispose();
  }
}
