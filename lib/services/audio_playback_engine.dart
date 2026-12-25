import 'dart:io';

import 'package:audioplayers/audioplayers.dart';

/// Injectable backend interface for local & bundled audio file playback
/// (separate from TTS and ASR engines).
abstract class AudioPlayerBackend {
  Future<void> playFile(String filePath, {double playbackRate = 1.0});
  Future<void> playAsset(String assetPath, {double playbackRate = 1.0});
  Future<void> stop();
  Future<void> dispose();
}

/// Production Android/mobile implementation powered by `audioplayers`.
/// Prevents overlapping playback by stopping any active clip first and
/// clamps playback speed safely to [0.5, 1.5] so voices stay intelligible.
class DeviceAudioPlayerBackend implements AudioPlayerBackend {
  AudioPlayer? _player;

  AudioPlayer _ensurePlayer() {
    return _player ??= AudioPlayer();
  }

  @override
  Future<void> playFile(String filePath, {double playbackRate = 1.0}) async {
    final file = File(filePath);
    if (!await file.exists()) {
      throw FileSystemException('Audio file not found', filePath);
    }
    final player = _ensurePlayer();
    await player.stop();
    await player.setPlaybackRate(playbackRate.clamp(0.5, 1.5));
    await player.play(DeviceFileSource(filePath));
  }

  @override
  Future<void> playAsset(String assetPath, {double playbackRate = 1.0}) async {
    final normalized = assetPath.startsWith('assets/')
        ? assetPath.substring('assets/'.length)
        : assetPath;
    final player = _ensurePlayer();
    await player.stop();
    await player.setPlaybackRate(playbackRate.clamp(0.5, 1.5));
    await player.play(AssetSource(normalized));
  }

  @override
  Future<void> stop() async {
    if (_player == null) return;
    await _player!.stop();
  }

  @override
  Future<void> dispose() async {
    if (_player == null) return;
    await _player!.dispose();
    _player = null;
  }
}

/// Reusable Audio Playback Engine coordinating file/asset playback,
/// non-overlapping replay, and playback speeds (0.75x, 1.0x, 1.25x).
class AudioPlaybackEngine {
  final AudioPlayerBackend _backend;

  AudioPlaybackEngine({AudioPlayerBackend? backend})
      : _backend = backend ?? DeviceAudioPlayerBackend();

  Future<void> playLocalFile(String path, {double speed = 1.0}) async {
    await _backend.stop();
    await _backend.playFile(path, playbackRate: speed.clamp(0.5, 1.5));
  }

  Future<void> playBundledAsset(String assetPath, {double speed = 1.0}) async {
    await _backend.stop();
    await _backend.playAsset(assetPath, playbackRate: speed.clamp(0.5, 1.5));
  }

  Future<void> stop() => _backend.stop();

  Future<void> dispose() => _backend.dispose();
}
