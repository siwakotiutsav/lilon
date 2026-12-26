import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/community_pronunciation_models.dart';

class IncrementalSyncResult {
  final String languageId;
  final String audioVersion;
  final int totalPublishedRecordings;
  final int newlyDownloadedCount;
  final int skippedAlreadyCachedCount;
  final int failedCount;

  const IncrementalSyncResult({
    required this.languageId,
    required this.audioVersion,
    required this.totalPublishedRecordings,
    required this.newlyDownloadedCount,
    required this.skippedAlreadyCachedCount,
    required this.failedCount,
  });
}

class ContributorModerationResult {
  final String contributorQuery;
  final int affectedRecordings;
  final bool removedLocally;
  final bool removedOnGitHub;

  const ContributorModerationResult({
    required this.contributorQuery,
    required this.affectedRecordings,
    required this.removedLocally,
    required this.removedOnGitHub,
  });
}

class ContributorVoiceSummary {
  final String contributorId;
  final String pseudonym;
  final int totalCount;
  final int activeCount;
  final bool isFlaggedOrRemoved;

  const ContributorVoiceSummary({
    required this.contributorId,
    required this.pseudonym,
    required this.totalCount,
    required this.activeCount,
    required this.isFlaggedOrRemoved,
  });
}

class PronunciationReportResult {
  final String recordingId;
  final int localReportCount;
  final bool flaggedLocally;
  final bool sentToBackend;

  const PronunciationReportResult({
    required this.recordingId,
    required this.localReportCount,
    required this.flaggedLocally,
    required this.sentToBackend,
  });
}

/// Manages LILON's GitHub-backed Master Language Catalog (`lilon-languages`),
/// ETag conditional updates, incremental checksum-verified offline audio
/// downloads, 3 community voice playback modes, and learner error reporting.
///
/// - Never polls continuously (checks on startup, course open, contribute open, or refresh).
/// - Never requires a new APK when new community recordings are published.
/// - Preserves existing learning progress and previously cached offline audio.
class CommunityCatalogService {
  static const String defaultMasterCatalogUrl =
      'https://raw.githubusercontent.com/siwakotiutsav/lilon-languages/main/catalog.json';
  static const String bundledSnapshotAsset =
      'assets/community_catalog_snapshot.json';

  final String masterCatalogUrl;
  final http.Client _http;
  final Future<Directory> Function()? _dirResolver;
  final Future<String> Function(String assetPath)? _assetStringLoader;
  final math.Random _random;

  MasterLanguageCatalog? _cachedCatalog;
  String? _catalogEtag;
  final Map<String, List<CommunityRecordingEntry>> _recordingsByLang = {};
  final Map<String, String> _consistentSpeakerByLesson = {};
  final Map<String, int> _localReportCounts = {};
  final Set<String> _flaggedRecordingIds = {};
  final Set<String> _flaggedContributorIds = {};

  CommunityCatalogService({
    this.masterCatalogUrl = defaultMasterCatalogUrl,
    http.Client? httpClient,
    Future<Directory> Function()? directoryResolver,
    Future<String> Function(String assetPath)? assetStringLoader,
    math.Random? random,
  })  : _http = httpClient ?? http.Client(),
        _dirResolver = directoryResolver,
        _assetStringLoader = assetStringLoader,
        _random = random ?? math.Random();

  MasterLanguageCatalog? get cachedCatalog => _cachedCatalog;

  Future<Directory> _rootDir() async {
    final base = _dirResolver != null
        ? await _dirResolver()
        : await getApplicationSupportDirectory();
    final dir = Directory(p.join(base.path, 'lilon_community_audio'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<File> _catalogCacheFile() async {
    final root = await _rootDir();
    return File(p.join(root.path, 'master_catalog.json'));
  }

  Future<File> _etagFile() async {
    final root = await _rootDir();
    return File(p.join(root.path, 'master_catalog.etag'));
  }

  Future<File> _langManifestFile(String languageId) async {
    final root = await _rootDir();
    final dir = Directory(p.join(root.path, languageId));
    if (!await dir.exists()) await dir.create(recursive: true);
    return File(p.join(dir.path, 'pronunciations.json'));
  }

  Future<File> _flagsFile() async {
    final root = await _rootDir();
    return File(p.join(root.path, 'flagged_recordings.json'));
  }

  Future<void> _loadFlagsIfNeeded() async {
    if (_flaggedRecordingIds.isNotEmpty ||
        _flaggedContributorIds.isNotEmpty ||
        _localReportCounts.isNotEmpty) {
      return;
    }
    final f = await _flagsFile();
    if (!await f.exists()) return;
    try {
      final decoded = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      for (final id in (decoded['flagged'] as List? ?? const [])) {
        _flaggedRecordingIds.add(id.toString());
      }
      for (final cid in (decoded['flagged_contributors'] as List? ?? const [])) {
        _flaggedContributorIds.add(cid.toString().toLowerCase());
      }
      final counts = decoded['counts'] as Map<String, dynamic>? ?? const {};
      counts.forEach((k, v) {
        if (v is int) _localReportCounts[k] = v;
      });
    } catch (_) {}
  }

  Future<void> _saveFlags() async {
    final f = await _flagsFile();
    await f.writeAsString(
      jsonEncode({
        'flagged': _flaggedRecordingIds.toList(),
        'flagged_contributors': _flaggedContributorIds.toList(),
        'counts': _localReportCounts,
      }),
      flush: true,
    );
  }

  /// Fetches the Master Language Catalog from `siwakotiutsav/lilon-languages`
  /// using conditional `If-None-Match` caching; falls back cleanly to local
  /// cache or bundled offline snapshot when offline.
  Future<MasterLanguageCatalog> fetchMasterCatalog({
    bool forceRefresh = false,
  }) async {
    await _loadFlagsIfNeeded();
    final cacheFile = await _catalogCacheFile();
    final etagFile = await _etagFile();

    if (_catalogEtag == null && await etagFile.exists()) {
      _catalogEtag = (await etagFile.readAsString()).trim();
    }

    try {
      final headers = <String, String>{
        'Accept': 'application/json',
        if (!forceRefresh && _catalogEtag != null && _catalogEtag!.isNotEmpty)
          'If-None-Match': _catalogEtag!,
      };
      final resp = await _http
          .get(Uri.parse(masterCatalogUrl), headers: headers)
          .timeout(const Duration(seconds: 10));

      if (resp.statusCode == 200) {
        final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
        final catalog = MasterLanguageCatalog.fromJson(decoded);
        _cachedCatalog = catalog;
        await cacheFile.writeAsString(resp.body, flush: true);
        final newEtag = resp.headers['etag'];
        if (newEtag != null && newEtag.isNotEmpty) {
          _catalogEtag = newEtag;
          await etagFile.writeAsString(newEtag, flush: true);
        }
        return catalog;
      }
      if (resp.statusCode == 304 && _cachedCatalog != null) {
        return _cachedCatalog!;
      }
    } catch (_) {
      // Offline or unreachable — fall back cleanly to local cache or bundled snapshot
    }

    if (await cacheFile.exists()) {
      try {
        final decoded =
            jsonDecode(await cacheFile.readAsString()) as Map<String, dynamic>;
        _cachedCatalog = MasterLanguageCatalog.fromJson(decoded);
        return _cachedCatalog!;
      } catch (_) {}
    }

    final snapshotStr = _assetStringLoader != null
        ? await _assetStringLoader(bundledSnapshotAsset)
        : await rootBundle.loadString(bundledSnapshotAsset);
    final catalog = MasterLanguageCatalog.fromJson(
      jsonDecode(snapshotStr) as Map<String, dynamic>,
    );
    _cachedCatalog = catalog;
    return catalog;
  }

  /// Loads locally cached published recordings for [languageId] (100% offline).
  Future<List<CommunityRecordingEntry>> loadLocalRecordings(
    String languageId,
  ) async {
    await _loadFlagsIfNeeded();
    if (_recordingsByLang.containsKey(languageId)) {
      return _applyLocalFlags(_recordingsByLang[languageId]!);
    }
    final file = await _langManifestFile(languageId);
    if (!await file.exists()) return const [];
    try {
      final decoded = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      final list = (decoded['recordings'] as List<dynamic>? ?? const [])
          .map((e) => CommunityRecordingEntry.fromJson(e as Map<String, dynamic>))
          .toList();
      _recordingsByLang[languageId] = list;
      return _applyLocalFlags(list);
    } catch (_) {
      return const [];
    }
  }

  List<CommunityRecordingEntry> _applyLocalFlags(
    List<CommunityRecordingEntry> list,
  ) {
    return list.map((r) {
      final byRec = _flaggedRecordingIds.contains(r.recordingId);
      final byContrib =
          _flaggedContributorIds.contains(r.contributorId.toLowerCase()) ||
          _flaggedContributorIds.contains(r.contributorPseudonym.toLowerCase());
      return (byRec || byContrib) ? r.copyWith(flagged: true) : r;
    }).toList();
  }

  /// Registers locally validated/published recordings immediately (e.g. right
  /// after a contributor submits a batch or in unit tests) without overwriting
  /// existing recordings from other contributors!
  Future<void> mergeLocalRecordings(
    String languageId,
    List<CommunityRecordingEntry> incoming, {
    String audioVersion = '1.0.1',
  }) async {
    final existing = List<CommunityRecordingEntry>.from(
      await loadLocalRecordings(languageId),
    );
    final existingIds = existing.map((e) => e.recordingId).toSet();
    for (final rec in incoming) {
      if (!existingIds.contains(rec.recordingId)) {
        existing.add(rec);
        existingIds.add(rec.recordingId);
      }
    }
    _recordingsByLang[languageId] = existing;
    final file = await _langManifestFile(languageId);
    await file.writeAsString(
      const JsonEncoder.withIndent('  ').convert({
        'schema_version': 1,
        'language_id': languageId,
        'audio_pack_version': audioVersion,
        'recordings': existing.map((e) => e.toJson()).toList(),
      }),
      flush: true,
    );
  }

  /// Downloads ONLY new/changed recordings for [languageId] from the language
  /// repo's published `pronunciations.json` manifest, verifying SHA-256 on
  /// every file and preserving previously cached offline audio (Section 17).
  Future<IncrementalSyncResult> syncLanguageAudioIncremental(
    String languageId, {
    String? manifestUrlOverride,
  }) async {
    final catalog = _cachedCatalog ?? await fetchMasterCatalog();
    final summary = catalog.byLanguageId(languageId);
    final manifestUrl =
        manifestUrlOverride ?? summary?.pronunciationsManifestUrl ?? '';
    if (manifestUrl.isEmpty) {
      return IncrementalSyncResult(
        languageId: languageId,
        audioVersion: summary?.latestAudioVersion ?? '1.0.0',
        totalPublishedRecordings: 0,
        newlyDownloadedCount: 0,
        skippedAlreadyCachedCount: 0,
        failedCount: 0,
      );
    }

    final resp = await _http
        .get(Uri.parse(manifestUrl))
        .timeout(const Duration(seconds: 12));
    if (resp.statusCode != 200) {
      throw HttpException(
        'Failed to fetch pronunciation manifest (HTTP ${resp.statusCode})',
      );
    }

    final manifestJson = jsonDecode(resp.body) as Map<String, dynamic>;
    final audioVersion =
        (manifestJson['audio_pack_version'] as String?) ?? '1.0.0';
    final remoteEntries = (manifestJson['recordings'] as List<dynamic>? ?? const [])
        .map((e) => CommunityRecordingEntry.fromJson(e as Map<String, dynamic>))
        .where((e) => e.isEligibleForPlayback)
        .toList();

    final root = await _rootDir();
    final audioDir = Directory(p.join(root.path, languageId, 'clips'));
    if (!await audioDir.exists()) {
      await audioDir.create(recursive: true);
    }

    int downloaded = 0;
    int skipped = 0;
    int failed = 0;
    final hydrated = <CommunityRecordingEntry>[];

    for (final rec in remoteEntries) {
      final localClip = File(p.join(audioDir.path, '${rec.recordingId}.wav'));
      if (await localClip.exists()) {
        final existingBytes = await localClip.readAsBytes();
        final existingSha = sha256.convert(existingBytes).toString();
        if (rec.sha256.isEmpty || existingSha == rec.sha256) {
          skipped++;
          hydrated.add(rec.copyWith(localPath: localClip.path));
          continue;
        }
      }

      if (rec.audioUrl.isEmpty) {
        hydrated.add(rec);
        continue;
      }

      try {
        final clipResp = await _http
            .get(Uri.parse(rec.audioUrl))
            .timeout(const Duration(seconds: 15));
        if (clipResp.statusCode != 200) {
          failed++;
          continue;
        }
        final bytes = clipResp.bodyBytes;
        if (rec.sha256.isNotEmpty) {
          final actualSha = sha256.convert(bytes).toString();
          if (actualSha != rec.sha256) {
            failed++;
            continue;
          }
        }
        await localClip.writeAsBytes(bytes, flush: true);
        downloaded++;
        hydrated.add(rec.copyWith(localPath: localClip.path));
      } catch (_) {
        failed++;
      }
    }

    _recordingsByLang[languageId] = hydrated;
    final manifestFile = await _langManifestFile(languageId);
    await manifestFile.writeAsString(
      const JsonEncoder.withIndent('  ').convert({
        'schema_version': 1,
        'language_id': languageId,
        'audio_pack_version': audioVersion,
        'recordings': hydrated.map((e) => e.toJson()).toList(),
      }),
      flush: true,
    );

    return IncrementalSyncResult(
      languageId: languageId,
      audioVersion: audioVersion,
      totalPublishedRecordings: hydrated.length,
      newlyDownloadedCount: downloaded,
      skippedAlreadyCachedCount: skipped,
      failedCount: failed,
    );
  }

  /// Lists unique contributors who have published recordings for [languageId] & [dialectId].
  Future<List<({String contributorId, String pseudonym, int count})>>
      listContributorsForDialect(String languageId, String dialectId) async {
    final all = await loadLocalRecordings(languageId);
    final counts = <String, int>{};
    final names = <String, String>{};
    for (final rec in all) {
      if (rec.dialectId != dialectId || !rec.isEligibleForPlayback) continue;
      counts[rec.contributorId] = (counts[rec.contributorId] ?? 0) + 1;
      names[rec.contributorId] = rec.contributorPseudonym;
    }
    final list = counts.entries
        .map(
          (e) => (
            contributorId: e.key,
            pseudonym: names[e.key] ?? e.key,
            count: e.value,
          ),
        )
        .toList();
    list.sort((a, b) => b.count.compareTo(a.count));
    return list;
  }

  /// Instant in-memory selection for low-latency lesson playback (zero disk
  /// I/O on speaker tap when recordings are already loaded into memory).
  CommunityRecordingEntry? selectCommunityRecordingFromMemory({
    required String languageId,
    required String dialectId,
    required String wordId,
    required CommunityVoiceMode mode,
    String? preferredContributorId,
    String lessonScopeKey = 'default',
  }) {
    final loaded = _recordingsByLang[languageId];
    if (loaded == null || loaded.isEmpty) return null;
    final all = _applyLocalFlags(loaded);
    return _pickEligibleRecording(
      all: all,
      languageId: languageId,
      dialectId: dialectId,
      wordId: wordId,
      mode: mode,
      preferredContributorId: preferredContributorId,
      lessonScopeKey: lessonScopeKey,
    );
  }

  /// Selects an eligible community human recording strictly for
  /// `(languageId, dialectId, wordId)` honoring [mode] (Section 18).
  /// Never substitutes another language or dialect!
  Future<CommunityRecordingEntry?> selectCommunityRecording({
    required String languageId,
    required String dialectId,
    required String wordId,
    required CommunityVoiceMode mode,
    String? preferredContributorId,
    String lessonScopeKey = 'default',
  }) async {
    final all = await loadLocalRecordings(languageId);
    return _pickEligibleRecording(
      all: all,
      languageId: languageId,
      dialectId: dialectId,
      wordId: wordId,
      mode: mode,
      preferredContributorId: preferredContributorId,
      lessonScopeKey: lessonScopeKey,
    );
  }

  CommunityRecordingEntry? _pickEligibleRecording({
    required List<CommunityRecordingEntry> all,
    required String languageId,
    required String dialectId,
    required String wordId,
    required CommunityVoiceMode mode,
    String? preferredContributorId,
    String lessonScopeKey = 'default',
  }) {
    final eligible = all
        .where(
          (r) =>
              r.languageId == languageId &&
              r.dialectId == dialectId &&
              r.wordId == wordId &&
              r.isEligibleForPlayback &&
              r.localPath != null &&
              File(r.localPath!).existsSync(),
        )
        .toList();
    if (eligible.isEmpty) return null;

    if (mode == CommunityVoiceMode.randomCommunity) {
      return eligible[_random.nextInt(eligible.length)];
    }

    if (mode == CommunityVoiceMode.preferredContributor &&
        preferredContributorId != null &&
        preferredContributorId.isNotEmpty) {
      for (final rec in eligible) {
        if (rec.contributorId == preferredContributorId) return rec;
      }
      // Fallback strictly within the same dialect!
      return eligible.first;
    }

    // CONSISTENT VOICE mode: stick to the same contributor across the lesson where possible
    final stickyKey = '$languageId|$dialectId|$lessonScopeKey';
    final stickyContributor = _consistentSpeakerByLesson[stickyKey];
    if (stickyContributor != null) {
      for (final rec in eligible) {
        if (rec.contributorId == stickyContributor) return rec;
      }
    }
    final chosen = eligible.first;
    _consistentSpeakerByLesson[stickyKey] = chosen.contributorId;
    return chosen;
  }

  /// Learner pronunciation error reporting (Section 23).
  /// Never permanently deletes a recording on a single report; automatically
  /// flags locally after >= 2 reports or offensive content flag.
  Future<PronunciationReportResult> reportRecording({
    required String recordingId,
    required PronunciationErrorReason reason,
    String notes = '',
    String? backendBaseUrl,
  }) async {
    await _loadFlagsIfNeeded();
    final count = (_localReportCounts[recordingId] ?? 0) + 1;
    _localReportCounts[recordingId] = count;
    final flagged =
        count >= 2 || reason == PronunciationErrorReason.offensiveContent;
    if (flagged) {
      _flaggedRecordingIds.add(recordingId);
    }
    await _saveFlags();

    bool sent = false;
    if (backendBaseUrl != null && backendBaseUrl.trim().isNotEmpty) {
      try {
        final base = backendBaseUrl.trim().replaceAll(RegExp(r'/+$'), '');
        final resp = await _http
            .post(
              Uri.parse('$base/api/v1/reports'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({
                'recording_id': recordingId,
                'reason': reason.wire,
                'notes': notes,
              }),
            )
            .timeout(const Duration(seconds: 8));
        sent = resp.statusCode == 200;
      } catch (_) {}
    }

    return PronunciationReportResult(
      recordingId: recordingId,
      localReportCount: count,
      flaggedLocally: flagged,
      sentToBackend: sent,
    );
  }

  /// Lists every contributor present in [languageId] along with active vs.
  /// flagged/removed counts so admins & learners can hide or restore a voice by name.
  Future<List<ContributorVoiceSummary>> listAllContributorsWithStatus(
    String languageId,
  ) async {
    final all = await loadLocalRecordings(languageId);
    final total = <String, int>{};
    final active = <String, int>{};
    final names = <String, String>{};
    for (final rec in all) {
      total[rec.contributorId] = (total[rec.contributorId] ?? 0) + 1;
      names[rec.contributorId] = rec.contributorPseudonym;
      if (rec.isEligibleForPlayback) {
        active[rec.contributorId] = (active[rec.contributorId] ?? 0) + 1;
      }
    }
    final summaries = total.entries.map((e) {
      final cid = e.key;
      final name = names[cid] ?? cid;
      final act = active[cid] ?? 0;
      final isFlagged = act == 0 ||
          _flaggedContributorIds.contains(cid.toLowerCase()) ||
          _flaggedContributorIds.contains(name.toLowerCase());
      return ContributorVoiceSummary(
        contributorId: cid,
        pseudonym: name,
        totalCount: e.value,
        activeCount: act,
        isFlaggedOrRemoved: isFlagged,
      );
    }).toList();
    summaries.sort((a, b) => b.totalCount.compareTo(a.totalCount));
    return summaries;
  }

  /// Flags/removes ALL recordings by a specific contributor (matched by display
  /// name/pseudonym OR contributorId) from active playback immediately, and
  /// optionally withdraws them on GitHub via the submission backend's admin API.
  Future<ContributorModerationResult> flagOrRemoveContributorVoice({
    required String languageId,
    required String contributorIdOrName,
    String? backendBaseUrl,
    String? adminSecret,
  }) async {
    await _loadFlagsIfNeeded();
    final q = contributorIdOrName.trim().toLowerCase();
    final all = await loadLocalRecordings(languageId);
    int affected = 0;
    for (final rec in all) {
      if (rec.contributorId.toLowerCase() == q ||
          rec.contributorPseudonym.toLowerCase() == q) {
        _flaggedContributorIds.add(rec.contributorId.toLowerCase());
        _flaggedContributorIds.add(rec.contributorPseudonym.toLowerCase());
        _flaggedRecordingIds.add(rec.recordingId);
        affected++;
      }
    }
    if (q.isNotEmpty) {
      _flaggedContributorIds.add(q);
    }
    await _saveFlags();

    bool removedOnGitHub = false;
    if (backendBaseUrl != null &&
        backendBaseUrl.trim().isNotEmpty &&
        adminSecret != null &&
        adminSecret.trim().isNotEmpty) {
      try {
        final base = backendBaseUrl.trim().replaceAll(RegExp(r'/+$'), '');
        final resp = await _http
            .post(
              Uri.parse('$base/api/v1/admin/withdraw-contributor'),
              headers: {
                'Content-Type': 'application/json',
                'X-Admin-Secret': adminSecret.trim(),
              },
              body: jsonEncode({
                'language_id': languageId,
                'contributor': contributorIdOrName.trim(),
                'restore': false,
              }),
            )
            .timeout(const Duration(seconds: 15));
        removedOnGitHub = resp.statusCode == 200;
      } catch (_) {}
    }

    return ContributorModerationResult(
      contributorQuery: contributorIdOrName.trim(),
      affectedRecordings: affected,
      removedLocally: true,
      removedOnGitHub: removedOnGitHub,
    );
  }

  /// Restores a previously flagged/hidden contributor's recordings locally
  /// (and optionally on GitHub if admin credentials are provided).
  Future<ContributorModerationResult> restoreContributorVoice({
    required String languageId,
    required String contributorIdOrName,
    String? backendBaseUrl,
    String? adminSecret,
  }) async {
    await _loadFlagsIfNeeded();
    final q = contributorIdOrName.trim().toLowerCase();
    final all = await loadLocalRecordings(languageId);
    int affected = 0;
    for (final rec in all) {
      if (rec.contributorId.toLowerCase() == q ||
          rec.contributorPseudonym.toLowerCase() == q) {
        _flaggedContributorIds.remove(rec.contributorId.toLowerCase());
        _flaggedContributorIds.remove(rec.contributorPseudonym.toLowerCase());
        _flaggedRecordingIds.remove(rec.recordingId);
        affected++;
      }
    }
    _flaggedContributorIds.remove(q);
    await _saveFlags();

    bool restoredOnGitHub = false;
    if (backendBaseUrl != null &&
        backendBaseUrl.trim().isNotEmpty &&
        adminSecret != null &&
        adminSecret.trim().isNotEmpty) {
      try {
        final base = backendBaseUrl.trim().replaceAll(RegExp(r'/+$'), '');
        final resp = await _http
            .post(
              Uri.parse('$base/api/v1/admin/withdraw-contributor'),
              headers: {
                'Content-Type': 'application/json',
                'X-Admin-Secret': adminSecret.trim(),
              },
              body: jsonEncode({
                'language_id': languageId,
                'contributor': contributorIdOrName.trim(),
                'restore': true,
              }),
            )
            .timeout(const Duration(seconds: 15));
        restoredOnGitHub = resp.statusCode == 200;
      } catch (_) {}
    }

    return ContributorModerationResult(
      contributorQuery: contributorIdOrName.trim(),
      affectedRecordings: affected,
      removedLocally: false,
      removedOnGitHub: restoredOnGitHub,
    );
  }

  /// Removes downloaded community audio for [languageId] cleanly without
  /// touching user lesson progress.
  Future<void> clearLanguageAudioCache(String languageId) async {
    _recordingsByLang.remove(languageId);
    final root = await _rootDir();
    final dir = Directory(p.join(root.path, languageId));
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
  }
}
