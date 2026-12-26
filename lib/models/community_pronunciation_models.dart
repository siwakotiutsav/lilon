/// Playback mode for published community human pronunciation recordings (Section 18).
enum CommunityVoiceMode {
  consistent(
    id: 'consistent',
    label: 'Consistent Voice',
    description: 'Prefers the same community contributor throughout a lesson where available.',
  ),
  randomCommunity(
    id: 'random',
    label: 'Random Community Voice',
    description: 'Randomly selects an eligible recording from the same language and dialect.',
  ),
  preferredContributor(
    id: 'preferred',
    label: 'Preferred Contributor',
    description: 'Uses your chosen contributor when available, falling back within the same dialect.',
  );

  final String id;
  final String label;
  final String description;

  const CommunityVoiceMode({
    required this.id,
    required this.label,
    required this.description,
  });

  static CommunityVoiceMode fromId(String? id) {
    for (final v in values) {
      if (v.id == id) return v;
    }
    return CommunityVoiceMode.consistent;
  }
}

enum PronunciationErrorReason {
  incorrectPronunciation('incorrect_pronunciation', 'Incorrect pronunciation'),
  wrongDialect('wrong_dialect', 'Wrong dialect / variety'),
  wrongWordAssociation('wrong_word_association', 'Wrong word association'),
  poorAudioQuality('poor_audio_quality', 'Poor audio quality / noise'),
  offensiveContent('offensive_content', 'Offensive or inappropriate content');

  final String wire;
  final String label;

  const PronunciationErrorReason(this.wire, this.label);
}

enum PublicationStatus {
  draftLocal('DRAFT_LOCAL'),
  pendingValidation('PENDING_VALIDATION'),
  communityContributed('COMMUNITY_CONTRIBUTED'),
  nativeSpeakerVerified('NATIVE_SPEAKER_VERIFIED'),
  flagged('FLAGGED'),
  withdrawn('WITHDRAWN');

  final String wire;
  const PublicationStatus(this.wire);

  static PublicationStatus fromWire(String? raw) {
    for (final s in values) {
      if (s.wire == (raw ?? '').toUpperCase()) return s;
    }
    return PublicationStatus.draftLocal;
  }

  bool get isPlayablePublished =>
      this == PublicationStatus.communityContributed ||
      this == PublicationStatus.nativeSpeakerVerified;
}

class ContributorConsent {
  final bool publicPlayback;
  final bool packRedistribution;
  final bool offlineDownload;
  final bool noAiTrainingAcknowledged;
  final bool offlineCopyDisclosureAcknowledged;
  final String license;

  const ContributorConsent({
    this.publicPlayback = false,
    this.packRedistribution = false,
    this.offlineDownload = false,
    this.noAiTrainingAcknowledged = false,
    this.offlineCopyDisclosureAcknowledged = false,
    this.license = 'CC-BY-4.0',
  });

  bool get isComplete =>
      publicPlayback &&
      packRedistribution &&
      offlineDownload &&
      noAiTrainingAcknowledged &&
      offlineCopyDisclosureAcknowledged;

  Map<String, dynamic> toJson() => {
        'public_playback': publicPlayback,
        'pack_redistribution': packRedistribution,
        'offline_download': offlineDownload,
        'no_ai_training_acknowledged': noAiTrainingAcknowledged,
        'offline_copy_disclosure_acknowledged':
            offlineCopyDisclosureAcknowledged,
        'license': license,
      };

  factory ContributorConsent.fromJson(Map<String, dynamic> json) {
    return ContributorConsent(
      publicPlayback: (json['public_playback'] as bool?) ?? false,
      packRedistribution: (json['pack_redistribution'] as bool?) ?? false,
      offlineDownload: (json['offline_download'] as bool?) ?? false,
      noAiTrainingAcknowledged:
          (json['no_ai_training_acknowledged'] as bool?) ?? false,
      offlineCopyDisclosureAcknowledged:
          (json['offline_copy_disclosure_acknowledged'] as bool?) ?? false,
      license: (json['license'] as String?) ?? 'CC-BY-4.0',
    );
  }
}

class ContributorSession {
  final String contributorId; // Unique internal ID (handles duplicate names safely)
  final String displayId; // Display-only identifier e.g. 'LILON-Utsav' (NOT a password/token)
  final String pseudonym;
  final String privateEmail; // Stored strictly locally/privately — NEVER published!
  final String spokenLanguageId;
  final String spokenDialectId;
  final String preferredMascotId;
  final String sessionToken;
  final String backendUrl;
  final bool inviteVerified;

  const ContributorSession({
    required this.contributorId,
    this.displayId = '',
    required this.pseudonym,
    this.privateEmail = '',
    this.spokenLanguageId = 'ne',
    this.spokenDialectId = 'ne-NP',
    this.preferredMascotId = 'parrot',
    this.sessionToken = '',
    this.backendUrl = '',
    this.inviteVerified = false,
  });

  /// Formats a human-readable display identifier (`LILON-Name`).
  /// Display-only — never used as a security credential.
  static String formatDisplayId(String name) {
    final cleaned = name.trim().replaceAll(RegExp(r'[^A-Za-z0-9]+'), '');
    final base = cleaned.isEmpty ? 'Contributor' : cleaned;
    return 'LILON-${base.length > 24 ? base.substring(0, 24) : base}';
  }

  String get effectiveDisplayId =>
      displayId.isNotEmpty ? displayId : formatDisplayId(pseudonym);

  ContributorSession copyWith({
    String? contributorId,
    String? displayId,
    String? pseudonym,
    String? privateEmail,
    String? spokenLanguageId,
    String? spokenDialectId,
    String? preferredMascotId,
    String? sessionToken,
    String? backendUrl,
    bool? inviteVerified,
  }) {
    return ContributorSession(
      contributorId: contributorId ?? this.contributorId,
      displayId: displayId ?? this.displayId,
      pseudonym: pseudonym ?? this.pseudonym,
      privateEmail: privateEmail ?? this.privateEmail,
      spokenLanguageId: spokenLanguageId ?? this.spokenLanguageId,
      spokenDialectId: spokenDialectId ?? this.spokenDialectId,
      preferredMascotId: preferredMascotId ?? this.preferredMascotId,
      sessionToken: sessionToken ?? this.sessionToken,
      backendUrl: backendUrl ?? this.backendUrl,
      inviteVerified: inviteVerified ?? this.inviteVerified,
    );
  }

  /// Persists locally on device ONLY. Never serialize privateEmail into public manifests!
  Map<String, dynamic> toJson() => {
        'contributor_id': contributorId,
        'display_id': effectiveDisplayId,
        'pseudonym': pseudonym,
        'private_email': privateEmail,
        'spoken_language_id': spokenLanguageId,
        'spoken_dialect_id': spokenDialectId,
        'preferred_mascot_id': preferredMascotId,
        'session_token': sessionToken,
        'backend_url': backendUrl,
        'invite_verified': inviteVerified,
      };

  factory ContributorSession.fromJson(Map<String, dynamic> json) {
    final alias = (json['pseudonym'] as String?) ?? 'Contributor';
    return ContributorSession(
      contributorId: (json['contributor_id'] as String?) ?? '',
      displayId:
          (json['display_id'] as String?) ?? formatDisplayId(alias),
      pseudonym: alias,
      privateEmail: (json['private_email'] as String?) ?? '',
      spokenLanguageId: (json['spoken_language_id'] as String?) ?? 'ne',
      spokenDialectId: (json['spoken_dialect_id'] as String?) ?? 'ne-NP',
      preferredMascotId: (json['preferred_mascot_id'] as String?) ?? 'parrot',
      sessionToken: (json['session_token'] as String?) ?? '',
      backendUrl: (json['backend_url'] as String?) ?? '',
      inviteVerified: (json['invite_verified'] as bool?) ?? false,
    );
  }
}

class CommunityRecordingEntry {
  final String recordingId;
  final String contributorId;
  final String contributorPseudonym;
  final String preferredMascotId;
  final String languageId;
  final String dialectId;
  final String wordId;
  final String itemType; // 'vocabulary' | 'sentence'
  final String text;
  final String audioUrl;
  final String? localPath;
  final String sha256;
  final double durationSec;
  final int sizeBytes;
  final String submittedAtUtc;
  final String validationStatus;
  final PublicationStatus publicationStatus;
  final bool withdrawn;
  final bool flagged;

  const CommunityRecordingEntry({
    required this.recordingId,
    required this.contributorId,
    this.contributorPseudonym = 'Community Contributor',
    this.preferredMascotId = 'parrot',
    required this.languageId,
    required this.dialectId,
    required this.wordId,
    this.itemType = 'vocabulary',
    this.text = '',
    this.audioUrl = '',
    this.localPath,
    this.sha256 = '',
    this.durationSec = 0.0,
    this.sizeBytes = 0,
    this.submittedAtUtc = '',
    this.validationStatus = 'TECHNICAL_PASS',
    this.publicationStatus = PublicationStatus.communityContributed,
    this.withdrawn = false,
    this.flagged = false,
  });

  bool get isEligibleForPlayback =>
      publicationStatus.isPlayablePublished && !withdrawn && !flagged;

  CommunityRecordingEntry copyWith({
    String? localPath,
    bool? withdrawn,
    bool? flagged,
    PublicationStatus? publicationStatus,
  }) {
    return CommunityRecordingEntry(
      recordingId: recordingId,
      contributorId: contributorId,
      contributorPseudonym: contributorPseudonym,
      preferredMascotId: preferredMascotId,
      languageId: languageId,
      dialectId: dialectId,
      wordId: wordId,
      itemType: itemType,
      text: text,
      audioUrl: audioUrl,
      localPath: localPath ?? this.localPath,
      sha256: sha256,
      durationSec: durationSec,
      sizeBytes: sizeBytes,
      submittedAtUtc: submittedAtUtc,
      validationStatus: validationStatus,
      publicationStatus: publicationStatus ?? this.publicationStatus,
      withdrawn: withdrawn ?? this.withdrawn,
      flagged: flagged ?? this.flagged,
    );
  }

  Map<String, dynamic> toJson() => {
        'recording_id': recordingId,
        'contributor_id': contributorId,
        'contributor_pseudonym': contributorPseudonym,
        'preferred_mascot_id': preferredMascotId,
        'language_id': languageId,
        'dialect_id': dialectId,
        'word_id': wordId,
        'item_type': itemType,
        'text': text,
        'download_url': audioUrl,
        'local_path': localPath,
        'sha256': sha256,
        'duration_sec': durationSec,
        'size_bytes': sizeBytes,
        'submitted_at_utc': submittedAtUtc,
        'validation_status': validationStatus,
        'publication_status': publicationStatus.wire,
        'withdrawn': withdrawn,
        'flagged': flagged,
      };

  factory CommunityRecordingEntry.fromJson(Map<String, dynamic> json) {
    return CommunityRecordingEntry(
      recordingId: (json['recording_id'] as String?) ?? '',
      contributorId: (json['contributor_id'] as String?) ?? '',
      contributorPseudonym:
          (json['contributor_pseudonym'] as String?) ?? 'Community Contributor',
      preferredMascotId: (json['preferred_mascot_id'] as String?) ?? 'parrot',
      languageId: (json['language_id'] as String?) ?? '',
      dialectId: (json['dialect_id'] as String?) ?? '',
      wordId: (json['word_id'] as String?) ?? '',
      itemType: (json['item_type'] as String?) ?? 'vocabulary',
      text: (json['text'] as String?) ?? '',
      audioUrl: (json['download_url'] as String?) ??
          (json['audio_url'] as String?) ??
          '',
      localPath: json['local_path'] as String?,
      sha256: (json['sha256'] as String?) ?? '',
      durationSec: ((json['duration_sec'] as num?) ?? 0.0).toDouble(),
      sizeBytes: (json['size_bytes'] as int?) ?? 0,
      submittedAtUtc: (json['submitted_at_utc'] as String?) ?? '',
      validationStatus: (json['validation_status'] as String?) ?? 'TECHNICAL_PASS',
      publicationStatus:
          PublicationStatus.fromWire(json['publication_status'] as String?),
      withdrawn: (json['withdrawn'] as bool?) ?? false,
      flagged: (json['flagged'] as bool?) ?? false,
    );
  }
}

class CommunityPromptItem {
  final String wordId;
  final String languageId;
  final String dialectId;
  final String category;
  final String itemType; // 'vocabulary' | 'sentence'
  final String text;
  final String transliteration;
  final String translation;
  final int publishedRecordingCount;
  final int priorityTier; // 1..5 per Section 8
  final bool reservedByOther;

  const CommunityPromptItem({
    required this.wordId,
    required this.languageId,
    required this.dialectId,
    required this.category,
    required this.itemType,
    required this.text,
    this.transliteration = '',
    required this.translation,
    this.publishedRecordingCount = 0,
    this.priorityTier = 1,
    this.reservedByOther = false,
  });

  String get priorityBadge {
    switch (priorityTier) {
      case 1:
        return 'MISSING WORD (P1)';
      case 2:
        return 'MISSING SENTENCE (P2)';
      case 3:
        return '1 VOICE ONLY (P3)';
      case 4:
        return '1 SENTENCE VOICE (P4)';
      default:
        return 'ALT VOICE (P5)';
    }
  }
}

class DialectCoverageStats {
  final String dialectId;
  final int totalVerifiedWords;
  final int coveredUniqueWords;
  final int totalRecordings;

  const DialectCoverageStats({
    required this.dialectId,
    required this.totalVerifiedWords,
    required this.coveredUniqueWords,
    required this.totalRecordings,
  });

  int get missingWordCount =>
      (totalVerifiedWords - coveredUniqueWords).clamp(0, totalVerifiedWords);

  double get coveragePercent => totalVerifiedWords <= 0
      ? 0.0
      : (coveredUniqueWords / totalVerifiedWords) * 100.0;
}

/// Pure, deterministic prioritization & coverage engine implementing Sections 6, 7, 8, and 21.
class ContributionPriorityEngine {
  static const int standardMinimumBatch = 20;

  /// Enforces the 20-recording minimum per batch, with an automatic exception
  /// when fewer than 20 verified prompts remain uncovered — NEVER fabricates words.
  static int minimumBatchSize({required int remainingUncoveredPrompts}) {
    if (remainingUncoveredPrompts <= 0) return standardMinimumBatch;
    return remainingUncoveredPrompts >= standardMinimumBatch
        ? standardMinimumBatch
        : remainingUncoveredPrompts;
  }

  /// Calculates coverage strictly using UNIQUE vocabulary IDs for [dialectId].
  /// Multiple contributors recording the same word NEVER inflate coverage %.
  static DialectCoverageStats computeUniqueCoverage({
    required Set<String> verifiedWordIds,
    required List<CommunityRecordingEntry> recordings,
    required String dialectId,
  }) {
    final dialectActive = recordings
        .where((r) => r.dialectId == dialectId && r.isEligibleForPlayback)
        .toList();
    final uniqueCovered = dialectActive
        .map((r) => r.wordId)
        .where(verifiedWordIds.contains)
        .toSet();
    return DialectCoverageStats(
      dialectId: dialectId,
      totalVerifiedWords: verifiedWordIds.length,
      coveredUniqueWords: uniqueCovered.length,
      totalRecordings: dialectActive.length,
    );
  }

  /// Orders prompts strictly by Section 8 priority within [dialectId]:
  ///   P1: Verified vocabulary with 0 published recordings
  ///   P2: Verified sentences with 0 published recordings
  ///   P3: Vocabulary with exactly 1 published recording
  ///   P4: Sentences with exactly 1 published recording
  ///   P5: Vocabulary/sentences with 2+ recordings (alternative voices)
  /// Items currently reserved by another active contributor are deprioritized
  /// within their tier without permanently locking them.
  static List<CommunityPromptItem> prioritizePrompts({
    required List<CommunityPromptItem> prompts,
    required List<CommunityRecordingEntry> publishedRecordings,
    required String dialectId,
    Set<String> reservedByOtherWordIds = const {},
    String? categoryFilter,
  }) {
    final countsByWord = <String, int>{};
    for (final rec in publishedRecordings) {
      if (rec.dialectId != dialectId || !rec.isEligibleForPlayback) continue;
      countsByWord[rec.wordId] = (countsByWord[rec.wordId] ?? 0) + 1;
    }

    final enriched = <CommunityPromptItem>[];
    for (final item in prompts) {
      if (categoryFilter != null &&
          categoryFilter.isNotEmpty &&
          categoryFilter != 'All' &&
          item.category != categoryFilter) {
        continue;
      }
      final c = countsByWord[item.wordId] ?? 0;
      final isSentence = item.itemType == 'sentence';
      final int tier;
      if (c == 0) {
        tier = isSentence ? 2 : 1;
      } else if (c == 1) {
        tier = isSentence ? 4 : 3;
      } else {
        tier = 5;
      }
      enriched.add(
        CommunityPromptItem(
          wordId: item.wordId,
          languageId: item.languageId,
          dialectId: dialectId,
          category: item.category,
          itemType: item.itemType,
          text: item.text,
          transliteration: item.transliteration,
          translation: item.translation,
          publishedRecordingCount: c,
          priorityTier: tier,
          reservedByOther: reservedByOtherWordIds.contains(item.wordId),
        ),
      );
    }

    enriched.sort((a, b) {
      if (a.priorityTier != b.priorityTier) {
        return a.priorityTier.compareTo(b.priorityTier);
      }
      if (a.reservedByOther != b.reservedByOther) {
        return a.reservedByOther ? 1 : -1;
      }
      if (a.publishedRecordingCount != b.publishedRecordingCount) {
        return a.publishedRecordingCount.compareTo(b.publishedRecordingCount);
      }
      return a.wordId.compareTo(b.wordId);
    });
    return enriched;
  }
}

class DraftBatchRecording {
  final String wordId;
  final String itemType;
  final String text;
  final String translation;
  final String localAudioPath;
  final String sha256;
  final double durationSec;
  final int sizeBytes;
  final int recordedAtMs;

  const DraftBatchRecording({
    required this.wordId,
    required this.itemType,
    required this.text,
    required this.translation,
    required this.localAudioPath,
    required this.sha256,
    required this.durationSec,
    required this.sizeBytes,
    required this.recordedAtMs,
  });

  Map<String, dynamic> toJson() => {
        'word_id': wordId,
        'item_type': itemType,
        'text': text,
        'translation': translation,
        'local_audio_path': localAudioPath,
        'sha256': sha256,
        'duration_sec': durationSec,
        'size_bytes': sizeBytes,
        'recorded_at_ms': recordedAtMs,
      };

  factory DraftBatchRecording.fromJson(Map<String, dynamic> json) {
    return DraftBatchRecording(
      wordId: (json['word_id'] as String?) ?? '',
      itemType: (json['item_type'] as String?) ?? 'vocabulary',
      text: (json['text'] as String?) ?? '',
      translation: (json['translation'] as String?) ?? '',
      localAudioPath: (json['local_audio_path'] as String?) ?? '',
      sha256: (json['sha256'] as String?) ?? '',
      durationSec: ((json['duration_sec'] as num?) ?? 0.0).toDouble(),
      sizeBytes: (json['size_bytes'] as int?) ?? 0,
      recordedAtMs: (json['recorded_at_ms'] as int?) ?? 0,
    );
  }
}

class SavedRecordingBatch {
  final String languageId;
  final String dialectId;
  final String contributorId;
  final List<DraftBatchRecording> recordings;
  final int updatedAtMs;

  const SavedRecordingBatch({
    required this.languageId,
    required this.dialectId,
    required this.contributorId,
    required this.recordings,
    required this.updatedAtMs,
  });

  Map<String, dynamic> toJson() => {
        'language_id': languageId,
        'dialect_id': dialectId,
        'contributor_id': contributorId,
        'recordings': recordings.map((r) => r.toJson()).toList(),
        'updated_at_ms': updatedAtMs,
      };

  factory SavedRecordingBatch.fromJson(Map<String, dynamic> json) {
    return SavedRecordingBatch(
      languageId: (json['language_id'] as String?) ?? '',
      dialectId: (json['dialect_id'] as String?) ?? '',
      contributorId: (json['contributor_id'] as String?) ?? '',
      recordings: (json['recordings'] as List<dynamic>? ?? const [])
          .map((e) => DraftBatchRecording.fromJson(e as Map<String, dynamic>))
          .toList(),
      updatedAtMs: (json['updated_at_ms'] as int?) ?? 0,
    );
  }
}

class ContributionHistoryRecord {
  final String batchId;
  final String languageId;
  final String dialectId;
  final String contributorId;
  final int submittedCount;
  final int publishedCount;
  final String status; // 'COMMUNITY_CONTRIBUTED' | 'QUEUED_LOCAL'
  final String submittedAtUtc;

  const ContributionHistoryRecord({
    required this.batchId,
    required this.languageId,
    required this.dialectId,
    required this.contributorId,
    required this.submittedCount,
    required this.publishedCount,
    required this.status,
    required this.submittedAtUtc,
  });

  Map<String, dynamic> toJson() => {
        'batch_id': batchId,
        'language_id': languageId,
        'dialect_id': dialectId,
        'contributor_id': contributorId,
        'submitted_count': submittedCount,
        'published_count': publishedCount,
        'status': status,
        'submitted_at_utc': submittedAtUtc,
      };

  factory ContributionHistoryRecord.fromJson(Map<String, dynamic> json) {
    return ContributionHistoryRecord(
      batchId: (json['batch_id'] as String?) ?? '',
      languageId: (json['language_id'] as String?) ?? '',
      dialectId: (json['dialect_id'] as String?) ?? '',
      contributorId: (json['contributor_id'] as String?) ?? '',
      submittedCount: (json['submitted_count'] as int?) ?? 0,
      publishedCount: (json['published_count'] as int?) ?? 0,
      status: (json['status'] as String?) ?? 'COMMUNITY_CONTRIBUTED',
      submittedAtUtc: (json['submitted_at_utc'] as String?) ?? '',
    );
  }
}

class LanguageCatalogSummary {
  final String languageId;
  final String languageName;
  final String nativeName;
  final String repository;
  final String latestContentVersion;
  final String latestAudioVersion;
  final int vocabularyCount;
  final int lessonCount;
  final int publishedRecordingCount;
  final int coveredUniqueWordCount;
  final double pronunciationCoveragePercent;
  final String pronunciationsManifestUrl;
  final String pronunciationsJsonSha256;

  const LanguageCatalogSummary({
    required this.languageId,
    required this.languageName,
    required this.nativeName,
    required this.repository,
    required this.latestContentVersion,
    required this.latestAudioVersion,
    required this.vocabularyCount,
    required this.lessonCount,
    required this.publishedRecordingCount,
    required this.coveredUniqueWordCount,
    required this.pronunciationCoveragePercent,
    required this.pronunciationsManifestUrl,
    required this.pronunciationsJsonSha256,
  });

  factory LanguageCatalogSummary.fromJson(Map<String, dynamic> json) {
    final dl = json['download'] as Map<String, dynamic>? ?? const {};
    final cs = json['checksums'] as Map<String, dynamic>? ?? const {};
    return LanguageCatalogSummary(
      languageId: (json['language_id'] as String?) ?? '',
      languageName: (json['language_name'] as String?) ?? '',
      nativeName: (json['native_name'] as String?) ?? '',
      repository: (json['repository'] as String?) ?? '',
      latestContentVersion: (json['latest_content_version'] as String?) ?? '1.0.0',
      latestAudioVersion: (json['latest_audio_version'] as String?) ?? '1.0.0',
      vocabularyCount: (json['vocabulary_count'] as int?) ?? 0,
      lessonCount: (json['lesson_count'] as int?) ?? 0,
      publishedRecordingCount: (json['published_recording_count'] as int?) ?? 0,
      coveredUniqueWordCount: (json['covered_unique_word_count'] as int?) ?? 0,
      pronunciationCoveragePercent:
          ((json['pronunciation_coverage_percent'] as num?) ?? 0.0).toDouble(),
      pronunciationsManifestUrl:
          (dl['pronunciations_manifest_url'] as String?) ?? '',
      pronunciationsJsonSha256:
          (cs['pronunciations_json_sha256'] as String?) ?? '',
    );
  }
}

class MasterLanguageCatalog {
  final int catalogVersion;
  final String updatedAtUtc;
  final List<LanguageCatalogSummary> languages;

  const MasterLanguageCatalog({
    required this.catalogVersion,
    required this.updatedAtUtc,
    required this.languages,
  });

  LanguageCatalogSummary? byLanguageId(String languageId) {
    for (final l in languages) {
      if (l.languageId == languageId) return l;
    }
    return null;
  }

  factory MasterLanguageCatalog.fromJson(Map<String, dynamic> json) {
    return MasterLanguageCatalog(
      catalogVersion: (json['catalog_version'] as int?) ?? 1,
      updatedAtUtc: (json['updated_at_utc'] as String?) ?? '',
      languages: (json['languages'] as List<dynamic>? ?? const [])
          .map((e) => LanguageCatalogSummary.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}
