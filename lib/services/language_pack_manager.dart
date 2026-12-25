import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/language_models.dart';

class LanguagePackInstallProgress {
  final double progress;
  final String statusText;

  const LanguagePackInstallProgress({
    required this.progress,
    required this.statusText,
  });
}

/// Manages versioned, modular offline language packs for LILON:
/// - Pre-bundled Spanish ('es') A1–C1 pack (preserved untouched)
/// - Modular installable packs (e.g. Verified Beginner Nepali 'ne-NP')
/// - SHA-256 integrity verification on install
/// - Safe removal without deleting user progress, XP, or SRS records
/// - Lazy on-demand loading so unrelated languages stay out of RAM
class LanguagePackManager {
  final Future<Directory> Function()? _directoryResolver;
  final Future<String> Function(String assetPath)? _assetLoader;

  LanguagePackManager({
    Future<Directory> Function()? directoryResolver,
    Future<String> Function(String assetPath)? assetLoader,
  })  : _directoryResolver = directoryResolver,
        _assetLoader = assetLoader;

  Future<Directory> _packsRootDir() async {
    final base = _directoryResolver != null
        ? await _directoryResolver()
        : await getApplicationSupportDirectory();
    final dir = Directory(p.join(base.path, 'lilon_language_packs'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// Installs a verified modular language pack locally, verifying its JSON
  /// schema, verification status, and SHA-256 digest before enabling offline use.
  Future<InstalledLanguagePack> installPack({
    required LanguageCourseSpec course,
    required String dialectId,
    void Function(LanguagePackInstallProgress progress)? onProgress,
  }) async {
    if (course.isPrebundled) {
      return InstalledLanguagePack(
        languageId: course.languageId,
        dialectId: dialectId,
        version: course.packVersion,
        sizeBytes: course.estimatedPackBytes,
        sha256: 'prebundled',
        installedAt: DateTime.now().millisecondsSinceEpoch,
        localPath: 'bundled://assets/curriculum',
      );
    }

    final assetPath = course.bundledPackAssetPath;
    if (assetPath == null) {
      throw StateError(
        'No verified language pack is available yet for ${course.name}.',
      );
    }

    onProgress?.call(
      LanguagePackInstallProgress(
        progress: 0.25,
        statusText: 'Loading ${course.name} pack (${course.sizeLabel})...',
      ),
    );

    final rawJson = _assetLoader != null
        ? await _assetLoader(assetPath)
        : await rootBundle.loadString(assetPath);

    onProgress?.call(
      LanguagePackInstallProgress(
        progress: 0.55,
        statusText: 'Verifying pack integrity & linguistic status...',
      ),
    );

    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Invalid language pack JSON structure.');
    }

    validatePackPayload(decoded, expectedLanguageId: course.languageId);

    final bytes = utf8.encode(rawJson);
    final digest = sha256.convert(bytes).toString();

    final root = await _packsRootDir();
    final langDir = Directory(p.join(root.path, course.languageId));
    if (!await langDir.exists()) {
      await langDir.create(recursive: true);
    }

    final targetFile = File(
      p.join(langDir.path, '${course.languageId}_${course.packVersion}.json'),
    );
    final partFile = File('${targetFile.path}.part');
    await partFile.writeAsBytes(bytes, flush: true);

    // Re-verify written file SHA-256 before atomic rename
    final writtenBytes = await partFile.readAsBytes();
    final writtenDigest = sha256.convert(writtenBytes).toString();
    if (writtenDigest != digest) {
      await partFile.delete();
      throw StateError('Pack SHA-256 verification failed after write.');
    }

    if (await targetFile.exists()) {
      await targetFile.delete();
    }
    await partFile.rename(targetFile.path);

    onProgress?.call(
      LanguagePackInstallProgress(
        progress: 1.0,
        statusText: '${course.name} pack installed offline!',
      ),
    );

    return InstalledLanguagePack(
      languageId: course.languageId,
      dialectId: dialectId,
      version: course.packVersion,
      sizeBytes: bytes.length,
      sha256: digest,
      installedAt: DateTime.now().millisecondsSinceEpoch,
      localPath: targetFile.path,
    );
  }

  /// Removes locally stored pack files ONLY — does not delete SQLite progress.
  Future<void> removePackFiles(InstalledLanguagePack pack) async {
    if (pack.localPath.startsWith('bundled://') || pack.localPath.isEmpty) {
      return;
    }
    final file = File(pack.localPath);
    if (await file.exists()) {
      await file.delete();
    }
  }

  /// Loads raw JSON payload for an installed modular language pack lazily.
  Future<Map<String, dynamic>> loadInstalledPackJson(
    InstalledLanguagePack pack,
  ) async {
    final file = File(pack.localPath);
    if (await file.exists()) {
      final raw = await file.readAsString();
      return jsonDecode(raw) as Map<String, dynamic>;
    }
    // Fallback if local cache was cleared by OS: reload from bundled pack asset
    final spec = LilonLanguageCatalog.maybeById(pack.languageId);
    if (spec?.bundledPackAssetPath != null) {
      final raw = _assetLoader != null
          ? await _assetLoader(spec!.bundledPackAssetPath!)
          : await rootBundle.loadString(spec!.bundledPackAssetPath!);
      return jsonDecode(raw) as Map<String, dynamic>;
    }
    throw FileSystemException('Language pack file missing', pack.localPath);
  }

  /// Validates the modular pack manifest, verification state, and lesson
  /// structure before installation so corrupt or incomplete packs fail clearly.
  static void validatePackPayload(
    Map<String, dynamic> decoded, {
    required String expectedLanguageId,
  }) {
    final langInfo = decoded['language_info'];
    if (langInfo is! Map<String, dynamic>) {
      throw const FormatException('Language pack is missing language_info.');
    }
    if (langInfo['language_id'] != expectedLanguageId) {
      throw FormatException(
        'Language pack mismatch: expected "$expectedLanguageId", got "${langInfo['language_id']}".',
      );
    }

    final verification =
        decoded['verification'] as Map<String, dynamic>? ?? const {};
    final statusStr = (verification['status'] as String?) ?? 'unverified';
    final status = ContentVerificationStatus.fromWire(statusStr);
    const installableStates = {
      ContentVerificationStatus.sourceChecked,
      ContentVerificationStatus.linguistReviewRequired,
      ContentVerificationStatus.nativeSpeakerVerified,
      ContentVerificationStatus.verified,
      ContentVerificationStatus.published,
    };
    if (!installableStates.contains(status)) {
      throw StateError(
        'Pack verification status is "$statusStr"; only source-checked, verified, or published packs may be installed.',
      );
    }

    final sections = decoded['sections'];
    if (sections is! List || sections.isEmpty) {
      throw const FormatException(
        'Language pack contains no verified learning sections.',
      );
    }
    final firstSec = sections.first as Map<String, dynamic>;
    final units = firstSec['units'];
    if (units is! List || units.isEmpty) {
      throw const FormatException('Language pack contains no verified units.');
    }
  }
}
