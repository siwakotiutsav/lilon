import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

enum RecordingReviewStatus {
  pendingReview,
  approved,
  rejected;

  String get wireValue => switch (this) {
        RecordingReviewStatus.pendingReview => 'PENDING_REVIEW',
        RecordingReviewStatus.approved => 'APPROVED',
        RecordingReviewStatus.rejected => 'REJECTED',
      };

  static RecordingReviewStatus fromWire(String raw) {
    return switch (raw.toUpperCase()) {
      'APPROVED' => RecordingReviewStatus.approved,
      'REJECTED' => RecordingReviewStatus.rejected,
      _ => RecordingReviewStatus.pendingReview,
    };
  }
}

/// Contributor-recorded native pronunciation submission with explicit consent,
/// dialect tagging, license choice, and separate reviewer approval gate.
/// Submissions NEVER publish automatically without review.
class NativeRecordingSubmission {
  final String submissionId;
  final String languageId;
  final String dialectId;
  final String wordId;
  final String text;
  final String translation;
  final String audioPath;
  final String sha256;
  final String contributorAlias;
  final String license; // 'CC0-1.0' | 'CC-BY-4.0'
  final bool consentConfirmed;
  final int createdAt;
  final RecordingReviewStatus reviewStatus;
  final String? reviewerNotes;
  final int? reviewedAt;

  const NativeRecordingSubmission({
    required this.submissionId,
    required this.languageId,
    required this.dialectId,
    required this.wordId,
    required this.text,
    required this.translation,
    required this.audioPath,
    required this.sha256,
    required this.contributorAlias,
    required this.license,
    required this.consentConfirmed,
    required this.createdAt,
    this.reviewStatus = RecordingReviewStatus.pendingReview,
    this.reviewerNotes,
    this.reviewedAt,
  });

  NativeRecordingSubmission copyWith({
    RecordingReviewStatus? reviewStatus,
    String? reviewerNotes,
    int? reviewedAt,
  }) {
    return NativeRecordingSubmission(
      submissionId: submissionId,
      languageId: languageId,
      dialectId: dialectId,
      wordId: wordId,
      text: text,
      translation: translation,
      audioPath: audioPath,
      sha256: sha256,
      contributorAlias: contributorAlias,
      license: license,
      consentConfirmed: consentConfirmed,
      createdAt: createdAt,
      reviewStatus: reviewStatus ?? this.reviewStatus,
      reviewerNotes: reviewerNotes ?? this.reviewerNotes,
      reviewedAt: reviewedAt ?? this.reviewedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'submission_id': submissionId,
        'language_id': languageId,
        'dialect_id': dialectId,
        'word_id': wordId,
        'text': text,
        'translation': translation,
        'audio_path': audioPath,
        'sha256': sha256,
        'contributor_alias': contributorAlias,
        'license': license,
        'consent_confirmed': consentConfirmed,
        'created_at': createdAt,
        'review_status': reviewStatus.wireValue,
        'reviewer_notes': reviewerNotes,
        'reviewed_at': reviewedAt,
      };

  factory NativeRecordingSubmission.fromJson(Map<String, dynamic> json) {
    return NativeRecordingSubmission(
      submissionId: (json['submission_id'] as String?) ?? '',
      languageId: (json['language_id'] as String?) ?? '',
      dialectId: (json['dialect_id'] as String?) ?? '',
      wordId: (json['word_id'] as String?) ?? '',
      text: (json['text'] as String?) ?? '',
      translation: (json['translation'] as String?) ?? '',
      audioPath: (json['audio_path'] as String?) ?? '',
      sha256: (json['sha256'] as String?) ?? '',
      contributorAlias: (json['contributor_alias'] as String?) ?? 'Anonymous',
      license: (json['license'] as String?) ?? 'CC-BY-4.0',
      consentConfirmed: (json['consent_confirmed'] as bool?) ?? false,
      createdAt: (json['created_at'] as int?) ?? 0,
      reviewStatus: RecordingReviewStatus.fromWire(
        (json['review_status'] as String?) ?? 'PENDING_REVIEW',
      ),
      reviewerNotes: json['reviewer_notes'] as String?,
      reviewedAt: json['reviewed_at'] as int?,
    );
  }
}

/// Offline-first store managing community native-speaker pronunciation
/// submissions and reviewer approvals/rejections.
class NativeRecordingStore {
  final Future<Directory> Function()? _dirResolver;

  NativeRecordingStore({Future<Directory> Function()? directoryResolver})
      : _dirResolver = directoryResolver;

  Future<Directory> _rootDir() async {
    final base = _dirResolver != null
        ? await _dirResolver()
        : await getApplicationSupportDirectory();
    final dir = Directory(p.join(base.path, 'lilon_native_contributions'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<File> _indexFile() async {
    final root = await _rootDir();
    return File(p.join(root.path, 'submissions_index.json'));
  }

  Future<List<NativeRecordingSubmission>> loadAll() async {
    final file = await _indexFile();
    if (!await file.exists()) return [];
    final raw = jsonDecode(await file.readAsString()) as List<dynamic>;
    return raw
        .map((e) =>
            NativeRecordingSubmission.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<void> _saveAll(List<NativeRecordingSubmission> list) async {
    final file = await _indexFile();
    final encoded = const JsonEncoder.withIndent('  ')
        .convert(list.map((s) => s.toJson()).toList());
    await file.writeAsString(encoded, flush: true);
  }

  /// Persists a contributor recording ONLY if explicit speaker consent is
  /// confirmed and the recorded WAV file exists. Always starts as PENDING_REVIEW.
  Future<NativeRecordingSubmission> submitRecording({
    required String languageId,
    required String dialectId,
    required String wordId,
    required String text,
    required String translation,
    required String tempAudioPath,
    required String contributorAlias,
    required String license,
    required bool consentConfirmed,
  }) async {
    if (!consentConfirmed) {
      throw StateError(
        'Explicit speaker consent is required before submitting audio.',
      );
    }
    final srcFile = File(tempAudioPath);
    if (!await srcFile.exists()) {
      throw FileSystemException('Recorded audio file missing', tempAudioPath);
    }

    final root = await _rootDir();
    final langDir = Directory(p.join(root.path, languageId, dialectId));
    if (!await langDir.exists()) {
      await langDir.create(recursive: true);
    }

    final now = DateTime.now().millisecondsSinceEpoch;
    final subId = '${languageId}_${wordId}_$now';
    final destPath = p.join(langDir.path, '$subId.wav');
    final bytes = await srcFile.readAsBytes();
    await File(destPath).writeAsBytes(bytes, flush: true);
    final digest = sha256.convert(bytes).toString();

    final submission = NativeRecordingSubmission(
      submissionId: subId,
      languageId: languageId,
      dialectId: dialectId,
      wordId: wordId,
      text: text,
      translation: translation,
      audioPath: destPath,
      sha256: digest,
      contributorAlias: contributorAlias.trim().isEmpty
          ? 'Community Contributor'
          : contributorAlias.trim(),
      license: license,
      consentConfirmed: true,
      createdAt: now,
      reviewStatus: RecordingReviewStatus.pendingReview,
    );

    final all = await loadAll();
    all.insert(0, submission);
    await _saveAll(all);
    return submission;
  }

  /// Reviewer action: explicitly approve or reject a pending submission.
  Future<NativeRecordingSubmission> reviewSubmission({
    required String submissionId,
    required RecordingReviewStatus decision,
    String? reviewerNotes,
  }) async {
    final all = await loadAll();
    final idx = all.indexWhere((s) => s.submissionId == submissionId);
    if (idx < 0) {
      throw StateError('Submission $submissionId not found.');
    }
    final updated = all[idx].copyWith(
      reviewStatus: decision,
      reviewerNotes: reviewerNotes?.trim(),
      reviewedAt: DateTime.now().millisecondsSinceEpoch,
    );
    all[idx] = updated;
    await _saveAll(all);
    return updated;
  }

  /// Exports approved recordings for a language as a clean JSON bundle ready
  /// for community contribution to `audio_packs/<lang>/`.
  Future<String> exportApprovedManifestJson(String languageId) async {
    final all = await loadAll();
    final approved = all
        .where((s) =>
            s.languageId == languageId &&
            s.reviewStatus == RecordingReviewStatus.approved)
        .toList();
    return const JsonEncoder.withIndent('  ').convert({
      'language_id': languageId,
      'exported_at_utc': DateTime.now().toUtc().toIso8601String(),
      'approved_count': approved.length,
      'entries': approved.map((e) => e.toJson()).toList(),
    });
  }
}
