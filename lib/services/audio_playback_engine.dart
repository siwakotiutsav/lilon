import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../utils/platform_support.dart';
import '../utils/wav_audio_inspector.dart';
import '../utils/windows_wav_player.dart';

/// Injectable backend interface for local & bundled audio file playback
/// (separate from TTS and ASR engines).
abstract class AudioPlayerBackend {
  Future<void> playFile(String filePath, {double playbackRate = 1.0});
  Future<void> playAsset(String assetPath, {double playbackRate = 1.0});
  Future<void> stop();
  Future<void> dispose();
}

/// Production cross-platform implementation for unmodified full-length audio
/// playback across Windows, Android, macOS, and Linux.
///
/// Key guarantees:
/// - Strictly read-only RIFF/WAVE validation & full diagnostic logging
///   (`resolved_file_path`, `exists`, `byte_size`, `first_12_bytes`,
///   `sample_rate`, `channels`, `bits_per_sample`, `duration`) before playback.
/// - On Windows at default `1.0x` speed for `.wav` files, plays directly via
///   native `winmm.dll` (`PlaySoundW`) to completely bypass Windows
///   MediaFoundation `IMFMediaEngine` silent-click/16kHz-truncation bugs.
/// - On Android, macOS, Linux (and variable-speed playback on Windows), uses
///   `audioplayers` with `ReleaseMode.stop`, explicit `volume: 1.0`, NO
///   stalling `seek(Duration.zero)` after `setSource`, and attached
///   `onPlayerStateChanged` / `onPlayerComplete` / `onLog` diagnostic callbacks.
class DeviceAudioPlayerBackend implements AudioPlayerBackend {
  AudioPlayer? _player;
  StreamSubscription<PlayerState>? _stateSub;
  StreamSubscription<void>? _completeSub;
  StreamSubscription<String>? _logSub;
  bool _isActive = false;
  int _playEpoch = 0;

  Future<AudioPlayer> _ensurePlayer() async {
    if (_player != null) return _player!;
    final created = AudioPlayer();
    _stateSub = created.onPlayerStateChanged.listen((state) {
      debugPrint('LILON AudioPlayer state -> $state');
      if (state == PlayerState.completed || state == PlayerState.stopped) {
        _isActive = false;
      }
    });
    _completeSub = created.onPlayerComplete.listen((_) {
      debugPrint('LILON AudioPlayer complete');
      _isActive = false;
    });
    _logSub = created.onLog.listen((msg) {
      debugPrint('LILON AudioPlayer log -> $msg');
    });
    try {
      await created
          .setReleaseMode(ReleaseMode.stop)
          .timeout(const Duration(seconds: 2));
      await created.setVolume(1.0).timeout(const Duration(seconds: 2));
    } catch (e) {
      debugPrint('Audio init config notice: $e');
    }
    _player = created;
    return created;
  }

  Future<void> _safeStopInternal() async {
    if (PlatformSupport.isWindows) {
      WindowsNativeWavPlayer.stop();
    }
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
    await _stateSub?.cancel();
    await _completeSub?.cancel();
    await _logSub?.cancel();
    _stateSub = null;
    _completeSub = null;
    _logSub = null;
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
    final exists = await file.exists();
    if (!exists) {
      debugPrint('LILON Audio ERROR -> path=$normalizedPath exists=false');
      throw FileSystemException('Audio file not found', normalizedPath);
    }
    final size = await file.length();
    if (size < 44) {
      debugPrint(
        'LILON Audio ERROR -> path=$normalizedPath exists=true bytes=$size (<44)',
      );
      throw FileSystemException(
        'Audio file is empty or corrupted ($size bytes)',
        normalizedPath,
      );
    }

    final isWav = normalizedPath.toLowerCase().endsWith('.wav');
    if (isWav) {
      // Strictly read-only RIFF/WAVE validation & full diagnostic log
      final info = WavAudioInspector.inspectFile(normalizedPath);
      debugPrint('LILON Play Raw WAV -> ${info.describe()}');
    } else {
      debugPrint(
        'LILON Play Local Audio -> path=$normalizedPath exists=true bytes=$size',
      );
    }

    if (token != _playEpoch) return;
    await _safeStopInternal();
    if (token != _playEpoch) return;

    final clampedRate = playbackRate.clamp(0.5, 1.5);

    // On Windows at normal 1.0x speed, use native WinMM PlaySoundW for
    // unmodified PCM .wav files (zero MediaFoundation silent-click/truncation!)
    if (isWav &&
        PlatformSupport.isWindows &&
        (clampedRate - 1.0).abs() <= 0.02 &&
        WindowsNativeWavPlayer.isSupported) {
      final started = WindowsNativeWavPlayer.playWavFileAsync(normalizedPath);
      if (started) {
        return;
      }
      debugPrint(
        'LILON WinMM PlaySoundW returned false; falling back to audioplayers.',
      );
    }

    try {
      final player = await _ensurePlayer();
      if (token != _playEpoch) return;
      _isActive = true;

      // Single clean play() call with explicit volume=1.0 and NO stalling seek(0)
      await player
          .play(
            DeviceFileSource(
              normalizedPath,
              mimeType: isWav ? 'audio/wav' : null,
            ),
            volume: 1.0,
          )
          .timeout(const Duration(seconds: 6));
      if (token != _playEpoch) return;

      // Leave 1.0x default completely untouched so OS native decoding stays pure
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
      debugPrint('LILON AudioPlayer playFile error: $e');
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
            volume: 1.0,
          )
          .timeout(const Duration(seconds: 6));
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
      debugPrint('LILON AudioPlayer playAsset error: $e');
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
    if (PlatformSupport.isWindows) {
      WindowsNativeWavPlayer.stop();
    }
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
