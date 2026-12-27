import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/community_pronunciation_models.dart';
import '../utils/wav_audio_inspector.dart';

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

/// Manages LILON's GitHub-backed Master Language Catalog (`siwakotiutsav/lilon`
/// `language_packs/catalog.json`), ETag conditional updates, incremental
/// checksum-verified offline audio downloads, 3 community voice playback modes,
/// and learner error reporting.
///
/// - Never polls continuously (checks on startup, course open, contribute open, or refresh).
/// - Never requires a new APK when new community recordings are published.
/// - Preserves existing learning progress and previously cached offline audio.
class WeeklySyncReport {
  final bool ranCheck;
  final bool catalogChanged;
  final DateTime? lastCheckedAtUtc;
  final IncrementalSyncResult? audioSyncResult;

  const WeeklySyncReport({
    required this.ranCheck,
    required this.catalogChanged,
    this.lastCheckedAtUtc,
    this.audioSyncResult,
  });
}

class VoicePackSyncSnapshot {
  final String languageId;
  final int installedClipsCount;
  final int availableOnGitHubCount;
  final int totalLanguageVocabCount;
  final DateTime? lastCheckedAtUtc;
  final bool autoCheckDaily;

  const VoicePackSyncSnapshot({
    required this.languageId,
    required this.installedClipsCount,
    required this.availableOnGitHubCount,
    this.totalLanguageVocabCount = 0,
    this.lastCheckedAtUtc,
    this.autoCheckDaily = false,
  });
}

/// Inspected metadata for a locally cached community voice clip shown in the
/// "Browse / Test Downloaded Voices" audition panel.
class CachedVoiceAuditionItem {
  final CommunityRecordingEntry recording;
  final String localPath;
  final bool exists;
  final int fileSizeBytes;
  final int sampleRate;
  final int channels;
  final int bitsPerSample;
  final double durationSeconds;
  final String? validationError;

  const CachedVoiceAuditionItem({
    required this.recording,
    required this.localPath,
    required this.exists,
    required this.fileSizeBytes,
    required this.sampleRate,
    required this.channels,
    required this.bitsPerSample,
    required this.durationSeconds,
    this.validationError,
  });

  bool get isPlayable => exists && validationError == null && fileSizeBytes > 44;
}

/// Result of checking whether community voice clips are available to download
/// for a specific opened lesson / active language (strictly language-isolated).
class LessonVoiceAvailability {
  final String languageId;
  final int missingForLessonCount;
  final int missingForLanguageCount;
  final int totalPublishedForLanguage;
  final int installedForLanguageCount;

  const LessonVoiceAvailability({
    required this.languageId,
    required this.missingForLessonCount,
    required this.missingForLanguageCount,
    required this.totalPublishedForLanguage,
    required this.installedForLanguageCount,
  });

  static const LessonVoiceAvailability none = LessonVoiceAvailability(
    languageId: '',
    missingForLessonCount: 0,
    missingForLanguageCount: 0,
    totalPublishedForLanguage: 0,
    installedForLanguageCount: 0,
  );

  /// Exact clip count to present in the non-blocking lesson download banner.
  /// Prefers lesson-specific missing clips; falls back to language-level
  /// missing clips when the active language has published voices but 0 cached yet.
  int get promptClipCount => missingForLessonCount > 0
      ? missingForLessonCount
      : (installedForLanguageCount == 0 ? missingForLanguageCount : 0);

  bool get hasDownloadableVoices => promptClipCount > 0;
  bool get isLessonSpecific => missingForLessonCount > 0;
}

class ManualVoiceUpdateResult {
  final int newlyDownloadedCount;
  final int alreadyCachedCount;
  final int failedCount;
  final String message;

  const ManualVoiceUpdateResult({
    required this.newlyDownloadedCount,
    required this.alreadyCachedCount,
    required this.failedCount,
    required this.message,
  });
}

class CommunityCatalogService {
  static const String defaultMasterCatalogUrl =
      'https://raw.githubusercontent.com/siwakotiutsav/lilon/main/language_packs/catalog.json';
  static const String bundledSnapshotAsset =
      'assets/community_catalog_snapshot.json';
  static const Duration weeklySyncInterval = Duration(days: 7);
  static const Duration dailySyncInterval = Duration(hours: 24);

  final String masterCatalogUrl;
  final http.Client _http;
  final Future<Directory> Function()? _dirResolver;
  final Future<String> Function(String assetPath)? _assetStringLoader;
  final math.Random _random;
  final DateTime Function() _clock;

  MasterLanguageCatalog? _cachedCatalog;
  String? _catalogEtag;
  bool _lastFetchReturnedFresh200 = false;
  final Map<String, List<CommunityRecordingEntry>> _recordingsByLang = {};
  final Map<String, String> _consistentSpeakerByLesson = {};
  final Map<String, int> _localReportCounts = {};
  final Set<String> _flaggedRecordingIds = {};
  final Set<String> _flaggedContributorIds = {};
  final Map<String, ScoredCommunityEntry> _feedbackScores = {};
  final Map<String, List<CommunityRecordingEntry>> _remoteManifestCache = {};

  CommunityCatalogService({
    this.masterCatalogUrl = defaultMasterCatalogUrl,
    http.Client? httpClient,
    Future<Directory> Function()? directoryResolver,
    Future<String> Function(String assetPath)? assetStringLoader,
    math.Random? random,
    DateTime Function()? clock,
  })  : _http = httpClient ?? http.Client(),
        _dirResolver = directoryResolver,
        _assetStringLoader = assetStringLoader,
        _random = random ?? math.Random(),
        _clock = clock ?? DateTime.now;

  MasterLanguageCatalog? get cachedCatalog => _cachedCatalog;

  bool get hasCustomDirectoryResolver => _dirResolver != null;

  bool isLanguageLoadedInMemory(String languageId) =>
      _recordingsByLang.containsKey(languageId);

  List<CommunityRecordingEntry> cachedRecordingsFor(String languageId) {
    return List.unmodifiable(_recordingsByLang[languageId] ?? const []);
  }

  Future<Directory> _rootDir() async {
    final base = _dirResolver != null
        ? await _dirResolver()
        : await getApplicationSupportDirectory();
    final dir = Directory(p.join(base.path, 'lilon_community_audio'));
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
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
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return File(p.join(dir.path, 'pronunciations.json'));
  }

  Future<File> _flagsFile() async {
    final root = await _rootDir();
    return File(p.join(root.path, 'flagged_recordings.json'));
  }

  Future<File> _syncStateFile() async {
    final root = await _rootDir();
    return File(p.join(root.path, 'sync_state.json'));
  }

  Future<File> _feedbackFile() async {
    final root = await _rootDir();
    return File(p.join(root.path, 'community_feedback.json'));
  }

  Future<File> _correctionsFile() async {
    final root = await _rootDir();
    return File(p.join(root.path, 'single_word_corrections.json'));
  }

  Future<Map<String, dynamic>> _readSyncStateMap() async {
    final f = await _syncStateFile();
    if (!f.existsSync()) return <String, dynamic>{};
    try {
      return Map<String, dynamic>.from(
        jsonDecode(f.readAsStringSync()) as Map<String, dynamic>,
      );
    } catch (_) {
      return <String, dynamic>{};
    }
  }

  Future<void> _writeSyncStateMap(Map<String, dynamic> map) async {
    final f = await _syncStateFile();
    f.writeAsStringSync(jsonEncode(map), flush: true);
  }

  Future<DateTime?> getLastCatalogCheckAt() async {
    final decoded = await _readSyncStateMap();
    final iso = decoded['last_catalog_check_at'] as String?;
    if (iso == null || iso.isEmpty) return null;
    return DateTime.tryParse(iso)?.toUtc();
  }

  Future<void> setLastCatalogCheckAt(DateTime timestampUtc) async {
    final map = await _readSyncStateMap();
    map['last_catalog_check_at'] = timestampUtc.toUtc().toIso8601String();
    map['last_catalog_check_ms'] = timestampUtc.toUtc().millisecondsSinceEpoch;
    await _writeSyncStateMap(map);
  }

  /// Optional daily voice check preference (defaults to `false` so zero
  /// automatic daily voice downloads occur unless explicitly turned ON).
  Future<bool> getAutoCheckVoicesDaily() async {
    final map = await _readSyncStateMap();
    return (map['auto_check_voices_daily'] as bool?) ?? false;
  }

  Future<void> setAutoCheckVoicesDaily(bool enabled) async {
    final map = await _readSyncStateMap();
    map['auto_check_voices_daily'] = enabled;
    await _writeSyncStateMap(map);
  }

  /// Persisted voice preference — defaults to `true` (Community Voice Best /
  /// Highest-Rated) for every user unless explicitly overridden in Settings.
  Future<bool> getPreferCommunityVoice() async {
    final map = await _readSyncStateMap();
    return (map['prefer_community_voice'] as bool?) ?? true;
  }

  Future<void> setPreferCommunityVoice(bool prefer) async {
    final map = await _readSyncStateMap();
    map['prefer_community_voice'] = prefer;
    await _writeSyncStateMap(map);
  }

  Future<CommunityVoiceMode> getCommunityVoiceMode() async {
    final map = await _readSyncStateMap();
    return CommunityVoiceMode.fromId(map['community_voice_mode'] as String?);
  }

  Future<void> setCommunityVoiceMode(CommunityVoiceMode mode) async {
    final map = await _readSyncStateMap();
    map['community_voice_mode'] = mode.id;
    await _writeSyncStateMap(map);
  }

  Future<String?> getPreferredCommunityContributorId() async {
    final map = await _readSyncStateMap();
    final id = (map['preferred_community_contributor_id'] as String?)?.trim();
    return (id == null || id.isEmpty) ? null : id;
  }

  Future<void> setPreferredCommunityContributorId(String? contributorId) async {
    final map = await _readSyncStateMap();
    if (contributorId == null || contributorId.trim().isEmpty) {
      map.remove('preferred_community_contributor_id');
    } else {
      map['preferred_community_contributor_id'] = contributorId.trim();
    }
    await _writeSyncStateMap(map);
  }

  Future<bool> isVoiceBannerDismissed(String languageId) async {
    final map = await _readSyncStateMap();
    final dismissed =
        (map['dismissed_voice_banners'] as List<dynamic>? ?? const [])
            .map((e) => e.toString())
            .toSet();
    return dismissed.contains(languageId);
  }

  Future<void> dismissVoiceBanner(String languageId) async {
    final map = await _readSyncStateMap();
    final dismissed =
        (map['dismissed_voice_banners'] as List<dynamic>? ?? const [])
            .map((e) => e.toString())
            .toSet();
    dismissed.add(languageId);
    map['dismissed_voice_banners'] = dismissed.toList();
    await _writeSyncStateMap(map);
  }

  bool hasCommunityVoicesAvailableFor(String languageId) {
    final cached = _recordingsByLang[languageId];
    if (cached != null && cached.any((r) => r.isEligibleForPlayback)) {
      return true;
    }
    final summary = _cachedCatalog?.byLanguageId(languageId);
    return (summary?.publishedRecordingCount ?? 0) > 0;
  }

  /// Verifies a cached community `.wav` clip's RIFF/WAVE header and optional
  /// SHA-256 digest right before playback. If the clip is missing on disk or
  /// fails validation, deletes any corrupt file and (when [allowNetworkRepair]
  /// is true) attempts a fast re-download from `audioUrl`. Never returns a
  /// corrupt or unverified path!
  Future<String?> verifyOrRepairCachedClip(
    CommunityRecordingEntry rec, {
    bool allowNetworkRepair = true,
  }) async {
    final root = await _rootDir();
    final targetPath = (rec.localPath != null && rec.localPath!.isNotEmpty)
        ? rec.localPath!
        : p.join(root.path, rec.languageId, 'clips', '${rec.recordingId}.wav');
    final file = File(targetPath);

    bool valid = false;
    if (await file.exists()) {
      try {
        final bytes = await file.readAsBytes();
        WavAudioInspector.inspectBytes(bytes, path: targetPath);
        if (rec.sha256.isEmpty || sha256.convert(bytes).toString() == rec.sha256) {
          valid = true;
        }
      } catch (_) {
        valid = false;
      }
    }
    if (valid) return targetPath;

    // Delete corrupt cached file immediately so corrupt bytes are NEVER played
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {}

    if (!allowNetworkRepair || rec.audioUrl.isEmpty) return null;
    try {
      final resp = await _http
          .get(Uri.parse(rec.audioUrl))
          .timeout(const Duration(seconds: 5));
      if (resp.statusCode != 200) return null;
      final bytes = resp.bodyBytes;
      WavAudioInspector.inspectBytes(bytes, path: targetPath);
      if (rec.sha256.isNotEmpty &&
          sha256.convert(bytes).toString() != rec.sha256) {
        return null;
      }
      await file.parent.create(recursive: true);
      await file.writeAsBytes(bytes, flush: true);
      // Persist hydrated localPath in memory so future taps are instant
      final list = _recordingsByLang[rec.languageId];
      if (list != null) {
        _recordingsByLang[rec.languageId] = list
            .map(
              (e) => e.recordingId == rec.recordingId
                  ? e.copyWith(localPath: targetPath)
                  : e,
            )
            .toList();
      }
      return targetPath;
    } catch (_) {
      return null;
    }
  }

  /// Checks whether published community voice clips exist for [languageId]
  /// (strictly isolated to [languageId] ONLY — never touches other languages)
  /// that are not yet validly cached on disk for the opened lesson.
  Future<LessonVoiceAvailability> checkMissingVoicesForLesson({
    required String languageId,
    required String dialectId,
    Set<String> lessonVocabIds = const {},
    Set<String> lessonTexts = const {},
    bool forceRefreshManifest = false,
  }) async {
    if (languageId.isEmpty) return LessonVoiceAvailability.none;
    final local = await loadLocalRecordings(languageId);
    final validCachedIds = <String>{};
    for (final rec in local) {
      if (rec.languageId != languageId || !rec.isEligibleForPlayback) continue;
      final lp = rec.localPath;
      if (lp == null || lp.isEmpty) continue;
      final f = File(lp);
      if (!f.existsSync()) continue;
      try {
        WavAudioInspector.inspectFile(lp);
        validCachedIds.add(rec.recordingId);
      } catch (_) {}
    }

    MasterLanguageCatalog? catalog = _cachedCatalog;
    try {
      catalog ??= await fetchMasterCatalog(forceRefresh: false);
    } catch (_) {
      catalog = _cachedCatalog;
    }
    final summary = catalog?.byLanguageId(languageId);
    if (summary == null || summary.publishedRecordingCount <= 0) {
      return LessonVoiceAvailability(
        languageId: languageId,
        missingForLessonCount: 0,
        missingForLanguageCount: 0,
        totalPublishedForLanguage: 0,
        installedForLanguageCount: validCachedIds.length,
      );
    }

    List<CommunityRecordingEntry>? remoteEntries =
        forceRefreshManifest ? null : _remoteManifestCache[languageId];
    if (remoteEntries == null && summary.pronunciationsManifestUrl.isNotEmpty) {
      try {
        final resp = await _http
            .get(Uri.parse(summary.pronunciationsManifestUrl))
            .timeout(const Duration(seconds: 8));
        if (resp.statusCode == 200) {
          final manifestJson = jsonDecode(resp.body) as Map<String, dynamic>;
          remoteEntries = CommunityRecordingEntry.deduplicateAndRank(
            (manifestJson['recordings'] as List<dynamic>? ?? const [])
                .map(
                  (e) => CommunityRecordingEntry.fromJson(
                    e as Map<String, dynamic>,
                  ),
                )
                .where(
                  (e) =>
                      e.languageId == languageId &&
                      e.isEligibleForPlayback &&
                      e.audioUrl.isNotEmpty,
                )
                .toList(),
          );
          _remoteManifestCache[languageId] = remoteEntries;
        }
      } catch (_) {
        // Offline or unreachable — fall back gracefully without blocking lesson UI
      }
    }

    if (remoteEntries == null || remoteEntries.isEmpty) {
      final fallbackMissing =
          math.max(0, summary.publishedRecordingCount - validCachedIds.length);
      return LessonVoiceAvailability(
        languageId: languageId,
        missingForLessonCount: 0,
        missingForLanguageCount: fallbackMissing,
        totalPublishedForLanguage: summary.publishedRecordingCount,
        installedForLanguageCount: validCachedIds.length,
      );
    }

    final normLessonTexts = lessonTexts
        .map(_normalizeMatchText)
        .where((s) => s.isNotEmpty)
        .toSet();
    final missingLanguage = <CommunityRecordingEntry>[];
    final missingLesson = <CommunityRecordingEntry>[];
    for (final rec in remoteEntries) {
      if (rec.languageId != languageId) continue;
      if (validCachedIds.contains(rec.recordingId)) continue;
      missingLanguage.add(rec);
      final dialectMatches =
          dialectId.isEmpty || rec.dialectId.isEmpty || rec.dialectId == dialectId;
      if (!dialectMatches) continue;
      final idMatch =
          rec.wordId.isNotEmpty && lessonVocabIds.contains(rec.wordId);
      final textMatch = rec.text.isNotEmpty &&
          normLessonTexts.contains(_normalizeMatchText(rec.text));
      if (idMatch || textMatch) {
        missingLesson.add(rec);
      }
    }

    return LessonVoiceAvailability(
      languageId: languageId,
      missingForLessonCount: missingLesson.length,
      missingForLanguageCount: missingLanguage.length,
      totalPublishedForLanguage: remoteEntries.length,
      installedForLanguageCount: validCachedIds.length,
    );
  }

  /// Downloads missing SHA-256 & RIFF/WAVE-verified community clips strictly
  /// for [languageId], prioritizing [priorityVocabIds]/[priorityTexts] first so
  /// the opened lesson gets real human pronunciation immediately without
  /// restarting the lesson.
  Future<IncrementalSyncResult> downloadMissingVoicesForLesson({
    required String languageId,
    Set<String> priorityVocabIds = const {},
    Set<String> priorityTexts = const {},
    void Function(int processed, int total)? onClipProgress,
  }) async {
    return syncLanguageAudioIncremental(
      languageId,
      priorityVocabIds: priorityVocabIds,
      priorityTexts: priorityTexts,
      onClipProgress: onClipProgress,
    );
  }

  Future<DateTime?> getLastDailyVoiceCheckAt() async {
    final map = await _readSyncStateMap();
    final iso = map['last_daily_voice_check_at'] as String?;
    if (iso == null || iso.isEmpty) return null;
    return DateTime.tryParse(iso)?.toUtc();
  }

  /// Returns `true` ONLY when `"Auto-check for new voices daily"` is ON and
  /// >= 24 hours have passed since the last daily check.
  Future<bool> shouldRunDailyVoiceCheck({DateTime? now}) async {
    if (!await getAutoCheckVoicesDaily()) return false;
    final last = await getLastDailyVoiceCheckAt();
    if (last == null) return true;
    final current = (now ?? _clock()).toUtc();
    return current.difference(last) >= dailySyncInterval;
  }

  /// Runs a lightweight conditional ETag check once every 24h ONLY when
  /// `"Auto-check for new voices daily"` is enabled. When OFF, makes zero
  /// network requests.
  Future<WeeklySyncReport> checkDailyVoicesIfEnabled({
    required List<String> activeLanguageIds,
  }) async {
    final now = _clock().toUtc();
    if (!await shouldRunDailyVoiceCheck(now: now)) {
      return WeeklySyncReport(
        ranCheck: false,
        catalogChanged: false,
        lastCheckedAtUtc: await getLastDailyVoiceCheckAt(),
      );
    }

    _lastFetchReturnedFresh200 = false;
    await fetchMasterCatalog(forceRefresh: false);

    final map = await _readSyncStateMap();
    map['last_daily_voice_check_at'] = now.toIso8601String();
    map['last_catalog_check_at'] = now.toIso8601String();
    map['last_catalog_check_ms'] = now.millisecondsSinceEpoch;
    await _writeSyncStateMap(map);

    IncrementalSyncResult? lastAudioRes;
    if (_lastFetchReturnedFresh200) {
      for (final langId in activeLanguageIds.toSet()) {
        if (langId.isEmpty) continue;
        try {
          lastAudioRes = await syncLanguageAudioIncremental(langId);
        } catch (_) {}
      }
    }

    return WeeklySyncReport(
      ranCheck: true,
      catalogChanged: _lastFetchReturnedFresh200,
      lastCheckedAtUtc: now,
      audioSyncResult: lastAudioRes,
    );
  }

  Future<VoicePackSyncSnapshot> getVoicePackSyncSnapshot(
    String languageId,
  ) async {
    final local = await loadLocalRecordings(languageId);
    final installed = local
        .where(
          (r) =>
              r.languageId == languageId &&
              r.isEligibleForPlayback &&
              r.localPath != null &&
              File(r.localPath!).existsSync(),
        )
        .length;
    final summary = _cachedCatalog?.byLanguageId(languageId);
    final available = summary?.publishedRecordingCount ?? 0;
    final totalVocab = summary?.vocabularyCount ?? 0;
    return VoicePackSyncSnapshot(
      languageId: languageId,
      installedClipsCount: installed,
      availableOnGitHubCount: math.max(available, installed),
      totalLanguageVocabCount: totalVocab,
      lastCheckedAtUtc: await getLastCatalogCheckAt(),
      autoCheckDaily: await getAutoCheckVoicesDaily(),
    );
  }

  /// Lists every locally cached voice clip STRICTLY for [languageId],
  /// inspected read-only via [WavAudioInspector] for the Voice Cache & Audition panel.
  Future<List<CachedVoiceAuditionItem>> listAuditionableCachedVoices(
    String languageId,
  ) async {
    final local = await loadLocalRecordings(languageId);
    final items = <CachedVoiceAuditionItem>[];
    for (final rec in local) {
      if (rec.languageId != languageId || !rec.isEligibleForPlayback) continue;
      final path = rec.localPath;
      if (path == null || path.isEmpty) continue;
      final file = File(path);
      final exists = file.existsSync();
      if (!exists) continue;
      try {
        final info = WavAudioInspector.inspectFile(path);
        items.add(
          CachedVoiceAuditionItem(
            recording: rec,
            localPath: info.path,
            exists: true,
            fileSizeBytes: info.fileSizeBytes,
            sampleRate: info.sampleRate,
            channels: info.channels,
            bitsPerSample: info.bitsPerSample,
            durationSeconds: info.durationSeconds,
          ),
        );
      } catch (e) {
        items.add(
          CachedVoiceAuditionItem(
            recording: rec,
            localPath: path,
            exists: true,
            fileSizeBytes: file.lengthSync(),
            sampleRate: 0,
            channels: 0,
            bitsPerSample: 0,
            durationSeconds: 0.0,
            validationError: e.toString(),
          ),
        );
      }
    }
    return items;
  }

  /// Explicit one-tap `"Update Voices"` action: ignores ETag cooldown, fetches
  /// the latest `language_packs/catalog.json`, incrementally downloads new
  /// SHA-256-verified clips, and refreshes in-memory playback immediately.
  Future<ManualVoiceUpdateResult> updateVoicesNow({
    required List<String> languageIds,
    void Function(String status)? onStatus,
    void Function(double progress, String status)? onProgress,
  }) async {
    onStatus?.call('Checking community voice catalog...');
    onProgress?.call(0.1, 'Checking community voice catalog...');
    final now = _clock().toUtc();
    await fetchMasterCatalog(forceRefresh: true);
    await setLastCatalogCheckAt(now);

    int totalNew = 0;
    int totalCached = 0;
    int totalFailed = 0;

    final targets = languageIds.where((id) => id.isNotEmpty).toSet().toList();
    for (int idx = 0; idx < targets.length; idx++) {
      final langId = targets[idx];
      final baseRatio = 0.15 + (0.8 * idx / math.max(1, targets.length));
      onStatus?.call('Checking new clips for $langId...');
      onProgress?.call(baseRatio, 'Scanning $langId voice releases...');
      try {
        final res = await syncLanguageAudioIncremental(
          langId,
          onClipProgress: (done, total) {
            final frac = total > 0 ? done / total : 1.0;
            final ratio = (baseRatio + (0.8 / math.max(1, targets.length)) * frac)
                .clamp(0.15, 0.98);
            onProgress?.call(
              ratio,
              'Syncing $langId ($done / $total clips)...',
            );
          },
        );
        totalNew += res.newlyDownloadedCount;
        totalCached += res.skippedAlreadyCachedCount;
        totalFailed += res.failedCount;
        if (res.newlyDownloadedCount > 0) {
          onStatus?.call('Downloaded ${res.newlyDownloadedCount} new clip(s)...');
        }
        // Reload into memory immediately so lessons pick up new audio with no restart
        await loadLocalRecordings(langId);
      } catch (_) {
        totalFailed++;
      }
    }

    final String msg;
    if (totalNew > 0) {
      msg = 'Updated $totalNew voice clip${totalNew == 1 ? '' : 's'}!';
    } else if (totalFailed > 0 && totalCached == 0) {
      msg = _lastFetchReturnedFresh200
          ? 'Catalog loaded, but $totalFailed voice clip${totalFailed == 1 ? '' : 's'} could not be downloaded.'
          : 'Could not reach voice catalog right now. Offline voices remain ready.';
    } else {
      msg = 'Up to date ($totalCached cached clip${totalCached == 1 ? '' : 's'}).';
    }
    onStatus?.call(msg);
    onProgress?.call(1.0, msg);
    return ManualVoiceUpdateResult(
      newlyDownloadedCount: totalNew,
      alreadyCachedCount: totalCached,
      failedCount: totalFailed,
      message: msg,
    );
  }

  /// Returns `true` if no sync has occurred yet or >= 7 days have elapsed.
  Future<bool> shouldRunWeeklySync({DateTime? now}) async {
    final last = await getLastCatalogCheckAt();
    if (last == null) return true;
    final current = (now ?? _clock()).toUtc();
    return current.difference(last) >= weeklySyncInterval;
  }

  /// Automatically runs a conditional ETag catalog check once every 7 days
  /// (storing `last_catalog_check_at` locally) and incrementally downloads
  /// only new/changed SHA-256-verified clips for [activeLanguageId].
  Future<WeeklySyncReport> checkWeeklySyncIfDue({
    String? activeLanguageId,
    bool force = false,
  }) async {
    final now = _clock().toUtc();
    final due = force || await shouldRunWeeklySync(now: now);
    if (!due) {
      return WeeklySyncReport(
        ranCheck: false,
        catalogChanged: false,
        lastCheckedAtUtc: await getLastCatalogCheckAt(),
      );
    }

    _lastFetchReturnedFresh200 = false;
    await fetchMasterCatalog(forceRefresh: force);
    await setLastCatalogCheckAt(now);

    IncrementalSyncResult? audioRes;
    if (_lastFetchReturnedFresh200 &&
        activeLanguageId != null &&
        activeLanguageId.isNotEmpty) {
      try {
        audioRes = await syncLanguageAudioIncremental(activeLanguageId);
      } catch (_) {}
    }

    return WeeklySyncReport(
      ranCheck: true,
      catalogChanged: _lastFetchReturnedFresh200,
      lastCheckedAtUtc: now,
      audioSyncResult: audioRes,
    );
  }

  Future<void> _loadFeedbackIfNeeded() async {
    if (_feedbackScores.isNotEmpty) return;
    final f = await _feedbackFile();
    if (!f.existsSync()) return;
    try {
      final decoded = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
      decoded.forEach((k, v) {
        if (v is Map<String, dynamic>) {
          _feedbackScores[k] = ScoredCommunityEntry.fromJson(v);
        }
      });
    } catch (_) {}
  }

  Future<void> _saveFeedback() async {
    final f = await _feedbackFile();
    f.writeAsStringSync(
      jsonEncode(
        _feedbackScores.map((k, v) => MapEntry(k, v.toJson())),
      ),
      flush: true,
    );
  }

  /// Records a binary 👍 (`isUpvote: true`) or 👎 (`isUpvote: false`) learner
  /// vote (never a 1–5 star rating), updates net_score locally, and optionally
  /// forwards the signal to the single-repo backend.
  Future<ScoredCommunityEntry> recordBinaryFeedback({
    required String entryId,
    required String targetType,
    required String languageId,
    required String dialectId,
    required String vocabId,
    required bool isUpvote,
    String? backendBaseUrl,
  }) async {
    await _loadFeedbackIfNeeded();
    final prev = _feedbackScores[entryId] ??
        ScoredCommunityEntry(
          entryId: entryId,
          targetType: targetType,
          languageId: languageId,
          dialectId: dialectId,
          vocabId: vocabId,
        );

    int up = prev.upvotes;
    int down = prev.downvotes;
    if (prev.learnerVote == 'up' && !isUpvote) {
      up = math.max(0, up - 1);
      down += 1;
    } else if (prev.learnerVote == 'down' && isUpvote) {
      down = math.max(0, down - 1);
      up += 1;
    } else if (prev.learnerVote == null) {
      if (isUpvote) {
        up += 1;
      } else {
        down += 1;
      }
    }

    final updated = prev.copyWith(
      upvotes: up,
      downvotes: down,
      learnerVote: isUpvote ? 'up' : 'down',
    );
    _feedbackScores[entryId] = updated;
    await _saveFeedback();

    // Reflect score into loaded in-memory recordings when applicable
    final recs = _recordingsByLang[languageId];
    if (recs != null) {
      _recordingsByLang[languageId] = recs
          .map(
            (r) => r.recordingId == entryId
                ? r.copyWith(upvotes: up, downvotes: down)
                : r,
          )
          .toList();
    }

    if (backendBaseUrl != null && backendBaseUrl.trim().isNotEmpty) {
      try {
        final base = backendBaseUrl.trim().replaceAll(RegExp(r'/+$'), '');
        await _http
            .post(
              Uri.parse('$base/api/v1/feedback'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({
                'entry_id': entryId,
                'target_type': targetType,
                'language_id': languageId,
                'dialect_id': dialectId,
                'vocab_id': vocabId,
                'vote': isUpvote ? 'up' : 'down',
              }),
            )
            .timeout(const Duration(seconds: 90));
      } catch (_) {}
    }

    return updated;
  }

  Future<ScoredCommunityEntry?> getFeedbackScore(String entryId) async {
    await _loadFeedbackIfNeeded();
    return _feedbackScores[entryId];
  }

  /// Stores a single-word translation/phonetic correction submitted via the
  /// 👎 Needs Improvement bottom sheet (v4.0.0 Section 4.2 Option 1).
  Future<void> queueSingleWordCorrection({
    required String languageId,
    required String dialectId,
    required String vocabId,
    required String correctedText,
    String phoneticHint = '',
  }) async {
    final f = await _correctionsFile();
    final existing = <dynamic>[];
    if (f.existsSync()) {
      try {
        existing.addAll(jsonDecode(f.readAsStringSync()) as List<dynamic>);
      } catch (_) {}
    }
    existing.add({
      'language_id': languageId,
      'dialect_id': dialectId,
      'vocab_id': vocabId,
      'corrected_text': correctedText.trim(),
      'phonetic_hint': phoneticHint.trim(),
      'submitted_at_utc': _clock().toUtc().toIso8601String(),
      'status': 'PENDING_REVIEW',
    });
    f.writeAsStringSync(jsonEncode(existing), flush: true);
  }

  /// Aggregates strictly public contributor attributions across all locally
  /// cached language manifests & submission history. NEVER emits emails!
  Future<List<PublicContributorAttribution>>
      collectPublicContributorAttributions({
    List<ContributionHistoryRecord> historyRecords = const [],
  }) async {
    final root = await _rootDir();
    final map = <String, PublicContributorAttribution>{};

    if (root.existsSync()) {
      for (final entity in root.listSync()) {
        if (entity is! Directory) continue;
        final langId = p.basename(entity.path);
        final recs = await loadLocalRecordings(langId);
        for (final rec in recs) {
          if (rec.withdrawn) continue;
          final key = '${rec.contributorId}|${rec.languageId}|${rec.dialectId}';
          final existing = map[key];
          if (existing == null) {
            map[key] = PublicContributorAttribution(
              contributorId: rec.contributorId,
              displayName: rec.displayAttributionName,
              languageId: rec.languageId,
              dialectId: rec.dialectId,
              preferredMascotId: rec.preferredMascotId,
              voiceCategory: rec.voiceCategory,
              recordingCount: 1,
              batchCount: 1,
            );
          } else {
            map[key] = PublicContributorAttribution(
              contributorId: existing.contributorId,
              displayName: existing.displayName,
              languageId: existing.languageId,
              dialectId: existing.dialectId,
              preferredMascotId: existing.preferredMascotId,
              voiceCategory: existing.voiceCategory,
              recordingCount: existing.recordingCount + 1,
              batchCount: math.max(
                existing.batchCount,
                ((existing.recordingCount + 1) / 20).ceil(),
              ),
            );
          }
        }
      }
    }

    for (final h in historyRecords) {
      final key = '${h.contributorId}|${h.languageId}|${h.dialectId}';
      if (!map.containsKey(key)) {
        map[key] = PublicContributorAttribution(
          contributorId: h.contributorId,
          displayName: ContributorSession.formatDisplayId(h.contributorId),
          languageId: h.languageId,
          dialectId: h.dialectId,
          recordingCount: h.publishedCount,
          batchCount: 1,
        );
      }
    }

    final list = map.values.toList()
      ..sort((a, b) => b.recordingCount.compareTo(a.recordingCount));
    return list;
  }

  /// Applies v4.0.0 Smart Voice Capping & Diversity Pruning (top 3 male,
  /// top 3 female, top 2 child, top 1 other) to locally cached recordings.
  Future<VoicePruneResult> pruneLocalLanguageRecordings(
    String languageId,
  ) async {
    final current = await loadLocalRecordings(languageId);
    final result = CommunityVoicePruner.pruneRecordings(current);
    _recordingsByLang[languageId] = result.kept;
    final file = await _langManifestFile(languageId);
    file.writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert({
        'schema_version': 1,
        'language_id': languageId,
        'recordings': result.kept.map((e) => e.toJson()).toList(),
      }),
      flush: true,
    );
    return result;
  }

  Future<void> _loadFlagsIfNeeded() async {
    if (_flaggedRecordingIds.isNotEmpty ||
        _flaggedContributorIds.isNotEmpty ||
        _localReportCounts.isNotEmpty) {
      return;
    }
    final f = await _flagsFile();
    if (!f.existsSync()) return;
    try {
      final decoded = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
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
    f.writeAsStringSync(
      jsonEncode({
        'flagged': _flaggedRecordingIds.toList(),
        'flagged_contributors': _flaggedContributorIds.toList(),
        'counts': _localReportCounts,
      }),
      flush: true,
    );
  }

  /// Fetches the Master Language Catalog from
  /// `https://raw.githubusercontent.com/siwakotiutsav/lilon/main/language_packs/catalog.json`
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
        _lastFetchReturnedFresh200 = true;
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
    if (!file.existsSync()) {
      _recordingsByLang[languageId] = const [];
      return const [];
    }
    try {
      final decoded = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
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
    final deduped = CommunityRecordingEntry.deduplicateAndRank([
      ...existing,
      ...incoming,
    ]);
    _recordingsByLang[languageId] = deduped;
    final file = await _langManifestFile(languageId);
    file.writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert({
        'schema_version': 1,
        'language_id': languageId,
        'audio_pack_version': audioVersion,
        'recordings': deduped.map((e) => e.toJson()).toList(),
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
    Set<String> priorityVocabIds = const {},
    Set<String> priorityTexts = const {},
    void Function(int processed, int total)? onClipProgress,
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
    var remoteEntries = CommunityRecordingEntry.deduplicateAndRank(
      (manifestJson['recordings'] as List<dynamic>? ?? const [])
          .map((e) => CommunityRecordingEntry.fromJson(e as Map<String, dynamic>))
          // Strictly isolate by active languageId — never download or cache another language!
          .where((e) => e.languageId == languageId && e.isEligibleForPlayback)
          .toList(),
    );
    _remoteManifestCache[languageId] = remoteEntries;

    if (priorityVocabIds.isNotEmpty || priorityTexts.isNotEmpty) {
      final normPriorityTexts = priorityTexts
          .map(_normalizeMatchText)
          .where((s) => s.isNotEmpty)
          .toSet();
      final high = <CommunityRecordingEntry>[];
      final rest = <CommunityRecordingEntry>[];
      for (final rec in remoteEntries) {
        final isPri = (rec.wordId.isNotEmpty &&
                priorityVocabIds.contains(rec.wordId)) ||
            (rec.text.isNotEmpty &&
                normPriorityTexts.contains(_normalizeMatchText(rec.text)));
        if (isPri) {
          high.add(rec);
        } else {
          rest.add(rec);
        }
      }
      remoteEntries = [...high, ...rest];
    }

    final root = await _rootDir();
    final audioDir = Directory(p.join(root.path, languageId, 'clips'));
    if (!await audioDir.exists()) {
      await audioDir.create(recursive: true);
    }

    int downloaded = 0;
    int skipped = 0;
    int failed = 0;
    final hydrated = <CommunityRecordingEntry>[];

    for (int i = 0; i < remoteEntries.length; i++) {
      final rec = remoteEntries[i];
      onClipProgress?.call(i + 1, remoteEntries.length);
      final localClip = File(p.join(audioDir.path, '${rec.recordingId}.wav'));
      if (await localClip.exists()) {
        final existingBytes = await localClip.readAsBytes();
        final existingSha = sha256.convert(existingBytes).toString();
        bool headerOk = true;
        try {
          WavAudioInspector.inspectBytes(existingBytes, path: localClip.path);
        } catch (_) {
          headerOk = false;
        }
        if (headerOk && (rec.sha256.isEmpty || existingSha == rec.sha256)) {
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
        try {
          WavAudioInspector.inspectBytes(bytes, path: localClip.path);
        } catch (_) {
          failed++;
          continue;
        }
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
  /// Supports both exact `wordId` matching and normalized `targetText` fallback
  /// so quizzes, listening prompts, and flashcards also use community voices.
  CommunityRecordingEntry? selectCommunityRecordingFromMemory({
    required String languageId,
    required String dialectId,
    String? wordId,
    String? targetText,
    required CommunityVoiceMode mode,
    String? preferredContributorId,
    String lessonScopeKey = 'default',
  }) {
    final loaded = _recordingsByLang[languageId];
    if (loaded == null || loaded.isEmpty) return null;
    final all = _applyLocalFlags(loaded);
    if (wordId != null && wordId.isNotEmpty) {
      final byId = _pickEligibleRecording(
        all: all,
        languageId: languageId,
        dialectId: dialectId,
        wordId: wordId,
        mode: mode,
        preferredContributorId: preferredContributorId,
        lessonScopeKey: lessonScopeKey,
      );
      if (byId != null) return byId;
    }
    if (targetText != null && targetText.trim().isNotEmpty) {
      final normTarget = _normalizeMatchText(targetText);
      if (normTarget.isNotEmpty) {
        for (final rec in all) {
          if (rec.languageId == languageId &&
              rec.dialectId == dialectId &&
              rec.isEligibleForPlayback &&
              rec.text.isNotEmpty &&
              _normalizeMatchText(rec.text) == normTarget) {
            final picked = _pickEligibleRecording(
              all: all,
              languageId: languageId,
              dialectId: dialectId,
              wordId: rec.wordId,
              mode: mode,
              preferredContributorId: preferredContributorId,
              lessonScopeKey: lessonScopeKey,
            );
            if (picked != null) return picked;
          }
        }
      }
    }
    return null;
  }

  static String _normalizeMatchText(String raw) {
    return raw
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[.,!?।¿¡"“”]+'), '')
        .replaceAll(RegExp(r'\s+'), ' ');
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
    final eligible = CommunityRecordingEntry.deduplicateAndRank(
      all
          .where(
            (r) =>
                r.languageId == languageId &&
                r.dialectId == dialectId &&
                r.wordId == wordId &&
                r.isEligibleForPlayback &&
                ((r.localPath != null && File(r.localPath!).existsSync()) ||
                    r.audioUrl.isNotEmpty),
          )
          .toList(),
    );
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
            .timeout(const Duration(seconds: 90));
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
            .timeout(const Duration(seconds: 90));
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
            .timeout(const Duration(seconds: 90));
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
