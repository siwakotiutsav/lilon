import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

/// Synchronizes `language_packs/*/pronunciations.json`, `language_packs/catalog.json`,
/// and `assets/community_catalog_snapshot.json` with published GitHub audio releases.
///
/// Usage:
///   dart run tool/sync_voice_catalog.dart [release_assets_json_path]
void main(List<String> args) {
  final root = Directory.current;
  final catalogFile = File('${root.path}/language_packs/catalog.json');
  if (!catalogFile.existsSync()) {
    stderr.writeln('ERROR: language_packs/catalog.json not found.');
    exit(1);
  }

  // Optional live GitHub Release asset dump (from `gh release view <tag> --json ...`)
  final Map<String, Map<String, dynamic>> liveAssetsByName = {};
  String? liveReleaseTag;
  String? liveReleaseUrl;
  String? liveReleasePublishedAt;

  if (args.isNotEmpty) {
    final relFile = File(args.first);
    if (!relFile.existsSync()) {
      stderr.writeln('ERROR: Release JSON file not found: ${args.first}');
      exit(1);
    }
    final relDoc = jsonDecode(relFile.readAsStringSync()) as Map<String, dynamic>;
    liveReleaseTag = (relDoc['tagName'] as String?)?.trim();
    liveReleaseUrl = (relDoc['url'] as String?)?.trim();
    liveReleasePublishedAt = (relDoc['publishedAt'] as String?)?.trim();
    final assets = (relDoc['assets'] as List<dynamic>? ?? const []);
    for (final a in assets) {
      if (a is Map<String, dynamic>) {
        final name = (a['name'] as String?) ?? '';
        if (name.isNotEmpty) {
          liveAssetsByName[name] = a;
        }
      }
    }
    stdout.writeln(
      'Loaded ${liveAssetsByName.length} live release assets from $liveReleaseTag ($liveReleaseUrl)',
    );
  }

  // 1. Reconcile Nepali pronunciations.json against live release assets
  if (liveAssetsByName.isNotEmpty && liveReleaseTag != null) {
    final nePronFile =
        File('${root.path}/language_packs/nepali/pronunciations.json');
    final nePron =
        jsonDecode(nePronFile.readAsStringSync()) as Map<String, dynamic>;
    final recs = (nePron['recordings'] as List<dynamic>? ?? const []);
    int updated = 0;
    int missing = 0;

    for (final raw in recs) {
      if (raw is! Map<String, dynamic>) continue;
      final recId = (raw['recording_id'] as String?) ?? '';
      final expectedName = '$recId.wav';
      final asset = liveAssetsByName[expectedName];
      if (asset == null) {
        stderr.writeln('WARNING: No live asset for $expectedName');
        missing++;
        continue;
      }
      final liveUrl = (asset['url'] as String?) ?? '';
      final digestRaw = (asset['digest'] as String?) ?? '';
      final liveSha = digestRaw.startsWith('sha256:')
          ? digestRaw.substring('sha256:'.length)
          : digestRaw;
      final liveSize = (asset['size'] as int?) ?? (raw['size_bytes'] as int? ?? 0);

      raw['download_url'] = liveUrl;
      raw['release_tag'] = liveReleaseTag;
      if (liveSha.isNotEmpty) {
        raw['sha256'] = liveSha;
      }
      raw['size_bytes'] = liveSize;
      updated++;
    }

    if (missing > 0) {
      stderr.writeln('ERROR: $missing recording(s) missing from live release!');
      exit(1);
    }

    nePron['audio_pack_version'] = '1.0.2';
    nePron['latest_release_tag'] = liveReleaseTag;
    nePron['latest_release_url'] = liveReleaseUrl ?? '';
    nePron['updated_at_utc'] = DateTime.now().toUtc().toIso8601String();
    nePronFile.writeAsStringSync(
      '${const JsonEncoder.withIndent('  ').convert(nePron)}\n',
      flush: true,
    );
    stdout.writeln(
      'Updated $updated Nepali recordings in language_packs/nepali/pronunciations.json -> $liveReleaseTag',
    );
  }

  // 2. Rebuild / sync language_packs/catalog.json across all 20 languages
  final catalog =
      jsonDecode(catalogFile.readAsStringSync()) as Map<String, dynamic>;
  final languages = (catalog['languages'] as List<dynamic>? ?? const []);
  final nowIso = DateTime.now().toUtc().toIso8601String();

  for (final rawLang in languages) {
    if (rawLang is! Map<String, dynamic>) continue;
    final folder = (rawLang['folder'] as String?) ?? '';
    if (folder.isEmpty) continue;
    final langDir = Directory('${root.path}/language_packs/$folder');
    if (!langDir.existsSync()) continue;

    // Exact vocabulary_count & vocabulary_json_sha256
    final vocabFile = File('${langDir.path}/vocabulary.json');
    int vocabCount = (rawLang['vocabulary_count'] as int?) ?? 0;
    final checksums =
        Map<String, dynamic>.from((rawLang['checksums'] as Map?) ?? const {});
    if (vocabFile.existsSync()) {
      final vocabBytes = vocabFile.readAsBytesSync();
      checksums['vocabulary_json_sha256'] = sha256.convert(vocabBytes).toString();
      try {
        final vDoc = jsonDecode(utf8.decode(vocabBytes));
        if (vDoc is Map<String, dynamic>) {
          final entries = (vDoc['vocabulary'] as List<dynamic>?) ??
              (vDoc['entries'] as List<dynamic>?) ??
              (vDoc['items'] as List<dynamic>?);
          if (entries != null) {
            vocabCount = entries.length;
          }
        } else if (vDoc is List) {
          vocabCount = vDoc.length;
        }
      } catch (_) {}
    }

    // Exact lesson_count
    final lessonsFile = File('${langDir.path}/lessons.json');
    int lessonCount = (rawLang['lesson_count'] as int?) ?? 0;
    if (lessonsFile.existsSync()) {
      try {
        final lDoc = jsonDecode(lessonsFile.readAsStringSync());
        if (lDoc is Map<String, dynamic>) {
          final lessons = lDoc['lessons'] as List<dynamic>?;
          if (lessons != null) {
            lessonCount = lessons.length;
          }
        } else if (lDoc is List) {
          lessonCount = lDoc.length;
        }
      } catch (_) {}
    }

    // Exact pronunciation counts, dialect stats, checksums, and release tags
    final pronFile = File('${langDir.path}/pronunciations.json');
    int activeRecCount = 0;
    final uniqueWordIds = <String>{};
    final recCountByDialect = <String, int>{};
    final wordsByDialect = <String, Set<String>>{};
    final releaseTags = <String, int>{};
    String audioVersion =
        (rawLang['latest_audio_version'] as String?) ?? '1.0.0';

    if (pronFile.existsSync()) {
      final pronBytes = pronFile.readAsBytesSync();
      checksums['pronunciations_json_sha256'] =
          sha256.convert(pronBytes).toString();
      final pDoc = jsonDecode(utf8.decode(pronBytes)) as Map<String, dynamic>;
      audioVersion = (pDoc['audio_pack_version'] as String?) ?? audioVersion;
      final recs = (pDoc['recordings'] as List<dynamic>? ?? const []);
      for (final r in recs) {
        if (r is! Map<String, dynamic>) continue;
        final withdrawn = (r['withdrawn'] as bool?) ?? false;
        final pub = (r['publication_status'] as String?) ?? '';
        if (withdrawn) continue;
        if (pub != 'COMMUNITY_CONTRIBUTED' && pub != 'NATIVE_SPEAKER_VERIFIED') {
          continue;
        }
        activeRecCount++;
        final wordId = (r['word_id'] as String?) ?? '';
        final dialectId = (r['dialect_id'] as String?) ?? '';
        final relTag = (r['release_tag'] as String?) ?? '';
        if (wordId.isNotEmpty) uniqueWordIds.add(wordId);
        if (dialectId.isNotEmpty) {
          recCountByDialect[dialectId] =
              (recCountByDialect[dialectId] ?? 0) + 1;
          wordsByDialect.putIfAbsent(dialectId, () => <String>{});
          if (wordId.isNotEmpty) wordsByDialect[dialectId]!.add(wordId);
        }
        if (relTag.isNotEmpty) {
          releaseTags[relTag] = (releaseTags[relTag] ?? 0) + 1;
        }
      }
    }

    rawLang['vocabulary_count'] = vocabCount;
    rawLang['lesson_count'] = lessonCount;
    rawLang['latest_audio_version'] = audioVersion;
    rawLang['published_recording_count'] = activeRecCount;
    rawLang['covered_unique_word_count'] = uniqueWordIds.length;
    rawLang['pronunciation_coverage_percent'] = vocabCount > 0
        ? double.parse(
            ((uniqueWordIds.length / vocabCount) * 100.0).toStringAsFixed(2),
          )
        : 0.0;
    rawLang['checksums'] = checksums;

    // Ensure canonical download URLs always point to siwakotiutsav/lilon/main
    final download =
        Map<String, dynamic>.from((rawLang['download'] as Map?) ?? const {});
    download['pronunciations_manifest_url'] =
        'https://raw.githubusercontent.com/siwakotiutsav/lilon/main/language_packs/$folder/pronunciations.json';
    download['latest_release_api_url'] =
        'https://api.github.com/repos/siwakotiutsav/lilon/releases/latest';
    if (releaseTags.isNotEmpty) {
      final latestTag = releaseTags.keys.last;
      download['latest_audio_release_tag'] = latestTag;
      download['latest_audio_release_url'] =
          'https://github.com/siwakotiutsav/lilon/releases/tag/$latestTag';
      rawLang['audio_releases'] = releaseTags.entries
          .map(
            (e) => {
              'tag': e.key,
              'release_url':
                  'https://github.com/siwakotiutsav/lilon/releases/tag/${e.key}',
              'recording_count': e.value,
              if (e.key == liveReleaseTag && liveReleasePublishedAt != null)
                'published_at_utc': liveReleasePublishedAt,
            },
          )
          .toList();
    }
    rawLang['download'] = download;

    // Update per-dialect stats
    final dialects = (rawLang['available_dialects'] as List<dynamic>? ?? const []);
    for (final rawD in dialects) {
      if (rawD is! Map<String, dynamic>) continue;
      final dId = (rawD['dialect_id'] as String?) ?? '';
      final dRecs = recCountByDialect[dId] ?? 0;
      final dWords = wordsByDialect[dId]?.length ?? 0;
      rawD['covered_unique_words'] = dWords;
      rawD['published_recording_count'] = dRecs;
      rawD['pronunciation_coverage_percent'] = vocabCount > 0
          ? double.parse(((dWords / vocabCount) * 100.0).toStringAsFixed(2))
          : 0.0;
    }

    if (activeRecCount > 0) {
      rawLang['updated_at_utc'] = nowIso;
    }
  }

  catalog['catalog_version'] = ((catalog['catalog_version'] as int?) ?? 5) + 1;
  catalog['updated_at_utc'] = nowIso;

  final formattedCatalog =
      '${const JsonEncoder.withIndent('  ').convert(catalog)}\n';
  catalogFile.writeAsStringSync(formattedCatalog, flush: true);

  // Also keep offline bundled snapshot in sync!
  final snapshotFile = File('${root.path}/assets/community_catalog_snapshot.json');
  snapshotFile.writeAsStringSync(formattedCatalog, flush: true);

  stdout.writeln(
    'Synced language_packs/catalog.json (v${catalog['catalog_version']}) and assets/community_catalog_snapshot.json successfully.',
  );
}
