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

/// Unified cross-platform `audioplayers` backend shared identically by
/// Preview / Voice Cache Inspector, Lessons, Quizzes, Flashcards & Dictionary.
///
/// Full-duration & zero-truncation guarantees (Windows, Android, macOS, Linux):
/// - Always passes the exact unmodified, full-length downloaded `.wav` file
///   directly via `DeviceFileSource(localPath)`.
/// - Sets `ReleaseMode.stop` and `volume: 1.0` once on initialization, and
///   configures Android `AudioContext` (`AndroidContentType.speech` +
///   `AndroidUsageType.media`) so Android plays aloud cleanly without silence.
/// - Never cuts off or stops playback on a timer or UI rebuild; waits cleanly
///   for native `onPlayerComplete` before marking playback idle.
/// - Never calls `setPlaybackRate` before `setSource`, never stalls on
///   `seek(Duration.zero)`, and never mutates or resamples audio bytes.
class DeviceAudioPlayerBackend implements AudioPlayerBackend {
  AudioPlayer? _player;
  StreamSubscription<PlayerState>? _stateSub;
  StreamSubscription<void>? _completeSub;
  StreamSubscription<String>? _logSub;
  Completer<void>? _activePlaybackCompleter;
  bool _isActive = false;
  int _playEpoch = 0;

  bool get isPlaying => _isActive;

  /// Optional future that resolves when the current native clip emits
  /// `onPlayerComplete` (or is intentionally stopped by a newer request).
  Future<void> get currentPlaybackCompletion =>
      _activePlaybackCompleter?.future ?? Future<void>.value();

  Future<AudioPlayer> _ensurePlayer() async {
    if (_player != null) return _player!;
    final created = AudioPlayer();

    _stateSub = created.onPlayerStateChanged.listen((state) {
      debugPrint('LILON AudioPlayer state -> $state');
      if (state == PlayerState.completed || state == PlayerState.stopped) {
        _isActive = false;
        if (_activePlaybackCompleter != null &&
            !_activePlaybackCompleter!.isCompleted) {
          _activePlaybackCompleter!.complete();
        }
      }
    });
    _completeSub = created.onPlayerComplete.listen((_) {
      debugPrint('LILON AudioPlayer onPlayerComplete');
      _isActive = false;
      if (_activePlaybackCompleter != null &&
          !_activePlaybackCompleter!.isCompleted) {
        _activePlaybackCompleter!.complete();
      }
    });
    _logSub = created.onLog.listen((msg) {
      debugPrint('LILON AudioPlayer log -> $msg');
    });

    try {
      await created
          .setReleaseMode(ReleaseMode.stop)
          .timeout(const Duration(seconds: 2));
      await created.setVolume(1.0).timeout(const Duration(seconds: 2));
      if (PlatformSupport.isAndroid) {
        await created
            .setAudioContext(
              AudioContext(
                android: const AudioContextAndroid(
                  isSpeakerphoneOn: false,
                  stayAwake: false,
                  contentType: AndroidContentType.speech,
                  usageType: AndroidUsageType.media,
                  audioFocus: AndroidAudioFocus.gainTransientMayDuck,
                ),
              ),
            )
            .timeout(const Duration(seconds: 2));
      }
    } catch (e) {
      debugPrint('LILON AudioPlayer init config notice: $e');
    }

    _player = created;
    return created;
  }

  void _completePendingTracker() {
    if (_activePlaybackCompleter != null &&
        !_activePlaybackCompleter!.isCompleted) {
      _activePlaybackCompleter!.complete();
    }
    _activePlaybackCompleter = null;
  }

  Future<void> _safeStopInternal() async {
    final player = _player;
    if (player == null) return;
    // Never send a redundant stop() once the previous clip finished naturally
    if (!_isActive) {
      _completePendingTracker();
      return;
    }
    try {
      await player.stop().timeout(const Duration(seconds: 2));
    } catch (e) {
      debugPrint('LILON AudioPlayer stop notice: $e');
      await _resetPlayerSafely();
    } finally {
      _isActive = false;
      _completePendingTracker();
    }
  }

  Future<void> _resetPlayerSafely() async {
    await _stateSub?.cancel();
    await _completeSub?.cancel();
    await _logSub?.cancel();
    _stateSub = null;
    _completeSub = null;
    _logSub = null;
    _isActive = false;
    _completePendingTracker();
    final stale = _player;
    _player = null;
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

    final isWav = normalizedPath.toLowerCase().endsWith('.wav');
    if (isWav) {
      // Strictly read-only RIFF/WAVE validation (never rewrites or resamples)
      WavAudioInspector.inspectFile(normalizedPath);
    }

    if (token != _playEpoch) return;
    await _safeStopInternal();
    if (token != _playEpoch) return;

    final clampedRate = playbackRate.clamp(0.5, 1.5);
    try {
      final player = await _ensurePlayer();
      if (token != _playEpoch) return;
      _activePlaybackCompleter = Completer<void>();
      _isActive = true;

      // Single unified path across PC & Mobile: exact unmodified local file
      // directly into audioplayers with ReleaseMode.stop and volume 1.0.
      await player
          .play(
            DeviceFileSource(normalizedPath),
            volume: 1.0,
          )
          .timeout(const Duration(seconds: 6));
      if (token != _playEpoch) return;

      // Only adjust playbackRate AFTER source is set & playing, and never touch 1.0x
      if ((clampedRate - 1.0).abs() > 0.02) {
        try {
          await player
              .setPlaybackRate(clampedRate)
              .timeout(const Duration(seconds: 2));
        } catch (e) {
          debugPrint('LILON AudioPlayer playbackRate notice: $e');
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
      _activePlaybackCompleter = Completer<void>();
      _isActive = true;
      await player
          .play(
            AssetSource(normalized),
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
          debugPrint('LILON AudioPlayer asset playbackRate notice: $e');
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

/// Unified Audio Playback Engine shared by Preview / Voice Cache Inspector,
/// Lessons, Quizzes, Flashcards, and Dictionary.
class AudioPlaybackEngine {
  final AudioPlayerBackend _backend;
  Future<void> _serialQueue = Future<void>.value();
  int _requestToken = 0;

  AudioPlaybackEngine({AudioPlayerBackend? backend})
      : _backend = backend ?? DeviceAudioPlayerBackend();

  bool get isUsingDeviceBackend => _backend is DeviceAudioPlayerBackend;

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

  /// Single canonical helper for playing an unmodified downloaded `.wav` clip
  /// from BOTH Preview and Lessons/Flashcards/Dictionary with a guaranteed
  /// one-line diagnostic log (`source`, `vocab_id`, `local_path`, `byte_size`,
  /// `duration_ms`, `player_error`).
  Future<WavAudioInfo> playVerifiedLocalWav({
    required String localPath,
    required String source,
    String? vocabId,
    double speed = 1.0,
  }) async {
    final normalizedPath = p.normalize(File(localPath).absolute.path);
    final info = WavAudioInspector.inspectFile(normalizedPath);
    final durationMs = (info.durationSeconds * 1000).round();
    try {
      await playLocalFile(normalizedPath, speed: speed);
      debugPrint(
        'LILON AudioPlay | source=$source vocab_id=${vocabId ?? ""} '
        'local_path=$normalizedPath byte_size=${info.fileSizeBytes} '
        'duration_ms=$durationMs player_error=none',
      );
      return info;
    } catch (e) {
      debugPrint(
        'LILON AudioPlay | source=$source vocab_id=${vocabId ?? ""} '
        'local_path=$normalizedPath byte_size=${info.fileSizeBytes} '
        'duration_ms=$durationMs player_error=$e',
      );
      rethrow;
    }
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
