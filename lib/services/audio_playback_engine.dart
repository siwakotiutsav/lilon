import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../utils/platform_support.dart';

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
/// Desktop safety guarantees (Windows WinRT/MediaFoundation, macOS, Linux):
/// - Strictly async and non-blocking on the UI isolate.
/// - Serializes playback requests with a monotonic token so rapid double-taps
///   or switching words mid-playback never deadlock native audio threads.
/// - Validates & normalizes file paths (Windows `\` separators & spaces) and
///   rejects missing/empty/corrupt audio files before touching native codecs.
/// - Safely resets wedged native handles on timeout/error instead of crashing.
class DeviceAudioPlayerBackend implements AudioPlayerBackend {
  AudioPlayer? _player;
  bool _isActive = false;
  int _playEpoch = 0;

  AudioPlayer _ensurePlayer() {
    return _player ??= AudioPlayer();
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
      throw FileSystemException('Audio file is empty or corrupted', normalizedPath);
    }

    await _safeStopInternal();
    if (token != _playEpoch) return;

    final clampedRate = playbackRate.clamp(0.5, 1.5);
    try {
      final player = _ensurePlayer();
      _isActive = true;
      await player
          .play(DeviceFileSource(normalizedPath))
          .timeout(const Duration(seconds: 5));
      if (token != _playEpoch) return;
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
      final player = _ensurePlayer();
      _isActive = true;
      await player
          .play(AssetSource(normalized))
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
