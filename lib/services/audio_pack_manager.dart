import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class AudioPackDownloadCancelledException implements Exception {
  @override
  String toString() => 'Audio pack download cancelled.';
}

class AudioPackProgress {
  final double progress;
  final String statusText;

  const AudioPackProgress({
    required this.progress,
    required this.statusText,
  });
}

class AudioPackSpec {
  final String languageId;
  final String dialectId;
  final String languageName;
  final String dialectName;
  final String version;
  final int wordAudioCount;
  final int sentenceAudioCount;
  final int totalSizeBytes;
  final String license;
  final bool isSynthetic;
  final String verificationStatus; // 'AWAITING_NATIVE_REVIEW' | 'VERIFIED' | 'DATA_UNAVAILABLE'
  final String manifestAssetPath;
  final String notes;

  const AudioPackSpec({
    required this.languageId,
    required this.dialectId,
    required this.languageName,
    required this.dialectName,
    required this.version,
    required this.wordAudioCount,
    required this.sentenceAudioCount,
    required this.totalSizeBytes,
    required this.license,
    required this.isSynthetic,
    required this.verificationStatus,
    required this.manifestAssetPath,
    this.notes = '',
  });

  int get totalClips => wordAudioCount + sentenceAudioCount;
  bool get hasDownloadableAudio => totalClips > 0;

  String get coverageLabel {
    if (totalClips == 0) return '0 clips (native recordings needed)';
    if (sentenceAudioCount > 0) {
      return '$wordAudioCount words + $sentenceAudioCount sentences ($totalClips clips)';
    }
    return '$wordAudioCount words ($totalClips clips)';
  }

  String get sizeLabel {
    if (totalSizeBytes <= 0) return '0 KB';
    if (totalSizeBytes < 1024 * 1024) {
      return '${(totalSizeBytes / 1024).toStringAsFixed(0)} KB';
    }
    return '${(totalSizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

class InstalledAudioPack {
  final String languageId;
  final String dialectId;
  final String version;
  final int clipCount;
  final int sizeBytes;
  final String manifestSha256;
  final int installedAt;
  final String localDirPath;

  const InstalledAudioPack({
    required this.languageId,
    required this.dialectId,
    required this.version,
    required this.clipCount,
    required this.sizeBytes,
    required this.manifestSha256,
    required this.installedAt,
    required this.localDirPath,
  });

  Map<String, dynamic> toJson() => {
        'language_id': languageId,
        'dialect_id': dialectId,
        'version': version,
        'clip_count': clipCount,
        'size_bytes': sizeBytes,
        'manifest_sha256': manifestSha256,
        'installed_at': installedAt,
        'local_dir_path': localDirPath,
      };

  factory InstalledAudioPack.fromJson(Map<String, dynamic> json) {
    return InstalledAudioPack(
      languageId: (json['language_id'] as String?) ?? '',
      dialectId: (json['dialect_id'] as String?) ?? '',
      version: (json['version'] as String?) ?? '1.0.0',
      clipCount: (json['clip_count'] as int?) ?? 0,
      sizeBytes: (json['size_bytes'] as int?) ?? 0,
      manifestSha256: (json['manifest_sha256'] as String?) ?? '',
      installedAt: (json['installed_at'] as int?) ?? 0,
      localDirPath: (json['local_dir_path'] as String?) ?? '',
    );
  }
}

/// Manages versioned, SHA-256 verified offline pronunciation Audio Packs
/// separately from text courses and neural TTS models.
///
/// Removing an audio pack frees local storage WITHOUT deleting user lesson
/// progress, XP, streaks, or SRS mastery.
class AudioPackManager {
  static const List<AudioPackSpec> catalog = [
    AudioPackSpec(
      languageId: 'ne',
      dialectId: 'ne-NP',
      languageName: 'Nepali',
      dialectName: 'Standard Nepali (Kathmandu)',
      version: '1.0.0',
      wordAudioCount: 16,
      sentenceAudioCount: 16,
      totalSizeBytes: 656554,
      license: 'CC0-1.0 (OHF-Voice / Piper Chitwan int8)',
      isSynthetic: true,
      verificationStatus: 'AWAITING_NATIVE_REVIEW',
      manifestAssetPath: 'assets/audio_packs/nepali/manifest.json',
      notes:
          '32 silence-trimmed, -1.5 dBFS normalized 22.05 kHz WAV clips covering every word and example sentence in Nepali Foundations.',
    ),
    AudioPackSpec(
      languageId: 'maithili',
      dialectId: 'mai_nepal_standard',
      languageName: 'Maithili',
      dialectName: 'Nepal Maithili (Janakpur)',
      version: '1.0.0',
      wordAudioCount: 25,
      sentenceAudioCount: 0,
      totalSizeBytes: 909094,
      license: 'CC-BY-NC-4.0 (Meta MMS-TTS mai)',
      isSynthetic: true,
      verificationStatus: 'AWAITING_NATIVE_REVIEW',
      manifestAssetPath: 'assets/audio_packs/maithili/manifest.json',
      notes:
          'Devanagari Maithili greetings & beginner vocabulary synthesized via Meta MMS-TTS (mai, CC-BY-NC-4.0). Awaiting native Janakpur Maithili speaker review.',
    ),
    AudioPackSpec(
      languageId: 'nepal_bhasa',
      dialectId: 'new_kathmandu_patan',
      languageName: 'Nepal Bhasa (Newari)',
      dialectName: 'Kathmandu–Patan (Yen–Yala)',
      version: '1.0.0',
      wordAudioCount: 25,
      sentenceAudioCount: 0,
      totalSizeBytes: 1825220,
      license: 'CC-BY-NC-4.0 (Meta MMS-TTS new)',
      isSynthetic: true,
      verificationStatus: 'AWAITING_NATIVE_REVIEW',
      manifestAssetPath: 'assets/audio_packs/nepal_bhasa/manifest.json',
      notes:
          'Devanagari Kathmandu–Patan Nepal Bhasa beginner lemmas synthesized via Meta MMS-TTS (new, CC-BY-NC-4.0). Awaiting native Newar speaker review.',
    ),
  ];

  static AudioPackSpec? specForLanguage(String languageId) {
    for (final s in catalog) {
      if (s.languageId == languageId) return s;
    }
    return null;
  }

  final Future<Directory> Function()? _dirResolver;
  final Future<ByteData> Function(String assetPath)? _assetByteLoader;
  final Future<String> Function(String assetPath)? _assetStringLoader;
  bool _cancelRequested = false;

  AudioPackManager({
    Future<Directory> Function()? directoryResolver,
    Future<ByteData> Function(String assetPath)? assetByteLoader,
    Future<String> Function(String assetPath)? assetStringLoader,
  })  : _dirResolver = directoryResolver,
        _assetByteLoader = assetByteLoader,
        _assetStringLoader = assetStringLoader;

  void cancelDownload() {
    _cancelRequested = true;
  }

  Future<Directory> _rootDir() async {
    final base = _dirResolver != null
        ? await _dirResolver()
        : await getApplicationSupportDirectory();
    final dir = Directory(p.join(base.path, 'lilon_audio_packs'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<File> _registryFile() async {
    final root = await _rootDir();
    return File(p.join(root.path, 'installed_audio_packs.json'));
  }

  Future<Map<String, InstalledAudioPack>> loadInstalledPacks() async {
    final file = await _registryFile();
    if (!await file.exists()) return {};
    final decoded = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    return decoded.map(
      (k, v) => MapEntry(
        k,
        InstalledAudioPack.fromJson(v as Map<String, dynamic>),
      ),
    );
  }

  Future<void> _saveInstalledPacks(Map<String, InstalledAudioPack> map) async {
    final file = await _registryFile();
    final encoded = const JsonEncoder.withIndent('  ')
        .convert(map.map((k, v) => MapEntry(k, v.toJson())));
    await file.writeAsString(encoded, flush: true);
  }

  Future<bool> isPackInstalled(String languageId) async {
    final installed = await loadInstalledPacks();
    final entry = installed[languageId];
    if (entry == null) return false;
    return Directory(entry.localDirPath).exists();
  }

  /// Installs or updates an offline audio pack, verifying every clip's SHA-256
  /// digest against the pack manifest before marking it installed.
  Future<InstalledAudioPack> installAudioPack(
    AudioPackSpec spec, {
    void Function(AudioPackProgress progress)? onProgress,
  }) async {
    _cancelRequested = false;
    onProgress?.call(
      AudioPackProgress(
        progress: 0.05,
        statusText: 'Loading ${spec.languageName} audio manifest...',
      ),
    );

    final manifestStr = _assetStringLoader != null
        ? await _assetStringLoader(spec.manifestAssetPath)
        : await rootBundle.loadString(spec.manifestAssetPath);
    final manifest = jsonDecode(manifestStr) as Map<String, dynamic>;
    final manifestSha = sha256.convert(utf8.encode(manifestStr)).toString();

    final words = (manifest['words'] as List<dynamic>? ?? const []);
    final sentences = (manifest['sentences'] as List<dynamic>? ?? const []);
    final allClips = [...words, ...sentences].cast<Map<String, dynamic>>();

    final root = await _rootDir();
    final targetDir = Directory(
      p.join(root.path, '${spec.languageId}_${spec.version}'),
    );
    if (!await targetDir.exists()) {
      await targetDir.create(recursive: true);
    }

    int totalBytes = 0;
    for (int i = 0; i < allClips.length; i++) {
      if (_cancelRequested) {
        if (await targetDir.exists()) await targetDir.delete(recursive: true);
        throw AudioPackDownloadCancelledException();
      }
      final clip = allClips[i];
      final assetPath = clip['audio_path'] as String? ?? '';
      final relPath = clip['pack_relative_path'] as String? ?? p.basename(assetPath);
      final expectedSha = clip['sha256'] as String? ?? '';
      if (assetPath.isEmpty) continue;

      final bd = _assetByteLoader != null
          ? await _assetByteLoader(assetPath)
          : await rootBundle.load(assetPath);
      final bytes = bd.buffer.asUint8List(bd.offsetInBytes, bd.lengthInBytes);

      if (expectedSha.isNotEmpty) {
        final actualSha = sha256.convert(bytes).toString();
        if (actualSha != expectedSha) {
          if (await targetDir.exists()) await targetDir.delete(recursive: true);
          throw StateError(
            'Audio integrity check failed for ${clip['word_id']} (SHA-256 mismatch).',
          );
        }
      }

      final outFile = File(p.join(targetDir.path, relPath));
      await outFile.parent.create(recursive: true);
      await outFile.writeAsBytes(bytes, flush: true);
      totalBytes += bytes.length;

      final ratio = ((i + 1) / allClips.length).clamp(0.1, 0.96);
      onProgress?.call(
        AudioPackProgress(
          progress: ratio,
          statusText:
              'Verifying ${spec.languageName} audio (${i + 1}/${allClips.length})...',
        ),
      );
    }

    await File(p.join(targetDir.path, 'manifest.json'))
        .writeAsString(manifestStr, flush: true);

    final installed = InstalledAudioPack(
      languageId: spec.languageId,
      dialectId: spec.dialectId,
      version: spec.version,
      clipCount: allClips.length,
      sizeBytes: totalBytes,
      manifestSha256: manifestSha,
      installedAt: DateTime.now().millisecondsSinceEpoch,
      localDirPath: targetDir.path,
    );

    final map = await loadInstalledPacks();
    map[spec.languageId] = installed;
    await _saveInstalledPacks(map);

    onProgress?.call(
      AudioPackProgress(
        progress: 1.0,
        statusText:
            '${spec.languageName} audio pack installed (${allClips.length} verified clips offline)!',
      ),
    );
    return installed;
  }

  /// Resolves a locally installed WAV path if available, freeing audio pack
  /// storage cleanly on removal without touching lesson progress.
  Future<String?> resolveLocalClipPath(
    String languageId,
    String packRelativePath,
  ) async {
    final map = await loadInstalledPacks();
    final pack = map[languageId];
    if (pack == null) return null;
    final f = File(p.join(pack.localDirPath, packRelativePath));
    return await f.exists() ? f.path : null;
  }

  /// Removes downloaded audio pack files ONLY — preserves all learning progress!
  Future<void> removeAudioPack(String languageId) async {
    final map = await loadInstalledPacks();
    final existing = map.remove(languageId);
    if (existing != null) {
      final dir = Directory(existing.localDirPath);
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    }
    await _saveInstalledPacks(map);
  }
}
