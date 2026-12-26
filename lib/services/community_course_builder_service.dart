import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/community_pronunciation_models.dart';
import '../models/language_models.dart';
import 'community_catalog_service.dart';
import 'community_submission_service.dart';

/// Canonical, strictly ordered English/Nepali skeleton item (ZERO randomization).
class CanonicalSkeletonWord {
  final int orderIndex;
  final String vocabId;
  final String unitId;
  final String unitTitle;
  final String lessonId;
  final String lessonTitle;
  final String englishText;
  final String nepaliText;
  final String nepaliPhonetic;
  final String partOfSpeech;

  const CanonicalSkeletonWord({
    required this.orderIndex,
    required this.vocabId,
    required this.unitId,
    required this.unitTitle,
    required this.lessonId,
    required this.lessonTitle,
    required this.englishText,
    required this.nepaliText,
    this.nepaliPhonetic = '',
    this.partOfSpeech = 'phrase',
  });
}

class CustomLanguageSpec {
  final String languageId;
  final String name;
  final String nativeName;
  final String dialectId;
  final String dialectName;
  final String iso6393;
  final String region;

  const CustomLanguageSpec({
    required this.languageId,
    required this.name,
    required this.nativeName,
    required this.dialectId,
    required this.dialectName,
    this.iso6393 = '',
    this.region = 'Nepal',
  });

  Map<String, dynamic> toJson() => {
        'language_id': languageId,
        'name': name,
        'native_name': nativeName,
        'dialect_id': dialectId,
        'dialect_name': dialectName,
        'iso_639_3': iso6393,
        'region': region,
      };

  factory CustomLanguageSpec.fromJson(Map<String, dynamic> json) {
    return CustomLanguageSpec(
      languageId: (json['language_id'] as String?) ?? '',
      name: (json['name'] as String?) ?? '',
      nativeName: (json['native_name'] as String?) ?? '',
      dialectId: (json['dialect_id'] as String?) ?? '',
      dialectName: (json['dialect_name'] as String?) ?? '',
      iso6393: (json['iso_639_3'] as String?) ?? '',
      region: (json['region'] as String?) ?? 'Nepal',
    );
  }
}

class CommunityWordContribution {
  final String vocabId;
  final int orderIndex;
  final String unitId;
  final String unitTitle;
  final String lessonId;
  final String lessonTitle;
  final String englishSource;
  final String nepaliSource;
  final String translatedText;
  final String phoneticHint;
  final String? localAudioPath;
  final String audioSha256;
  final double audioDurationSec;
  final int audioSizeBytes;
  final bool skipped;

  const CommunityWordContribution({
    required this.vocabId,
    required this.orderIndex,
    required this.unitId,
    required this.unitTitle,
    required this.lessonId,
    required this.lessonTitle,
    required this.englishSource,
    required this.nepaliSource,
    required this.translatedText,
    this.phoneticHint = '',
    this.localAudioPath,
    this.audioSha256 = '',
    this.audioDurationSec = 0.0,
    this.audioSizeBytes = 0,
    this.skipped = false,
  });

  bool get hasTranslation => translatedText.trim().isNotEmpty && !skipped;
  bool get hasAudio => localAudioPath != null && localAudioPath!.isNotEmpty;

  Map<String, dynamic> toJson() => {
        'vocab_id': vocabId,
        'order_index': orderIndex,
        'unit_id': unitId,
        'unit_title': unitTitle,
        'lesson_id': lessonId,
        'lesson_title': lessonTitle,
        'english_source': englishSource,
        'nepali_source': nepaliSource,
        'translated_text': translatedText,
        'phonetic_hint': phoneticHint,
        'local_audio_path': localAudioPath,
        'audio_sha256': audioSha256,
        'audio_duration_sec': audioDurationSec,
        'audio_size_bytes': audioSizeBytes,
        'skipped': skipped,
      };

  factory CommunityWordContribution.fromJson(Map<String, dynamic> json) {
    return CommunityWordContribution(
      vocabId: (json['vocab_id'] as String?) ?? '',
      orderIndex: (json['order_index'] as int?) ?? 0,
      unitId: (json['unit_id'] as String?) ?? '',
      unitTitle: (json['unit_title'] as String?) ?? '',
      lessonId: (json['lesson_id'] as String?) ?? '',
      lessonTitle: (json['lesson_title'] as String?) ?? '',
      englishSource: (json['english_source'] as String?) ?? '',
      nepaliSource: (json['nepali_source'] as String?) ?? '',
      translatedText: (json['translated_text'] as String?) ?? '',
      phoneticHint: (json['phonetic_hint'] as String?) ?? '',
      localAudioPath: json['local_audio_path'] as String?,
      audioSha256: (json['audio_sha256'] as String?) ?? '',
      audioDurationSec: ((json['audio_duration_sec'] as num?) ?? 0.0).toDouble(),
      audioSizeBytes: (json['audio_size_bytes'] as int?) ?? 0,
      skipped: (json['skipped'] as bool?) ?? false,
    );
  }
}

class CommunityCourseDraft {
  final CustomLanguageSpec targetLanguage;
  final String sourceLanguageCode; // 'en' | 'ne'
  final String contributorId;
  final List<CommunityWordContribution> entries;
  final int updatedAtMs;

  const CommunityCourseDraft({
    required this.targetLanguage,
    required this.sourceLanguageCode,
    required this.contributorId,
    required this.entries,
    required this.updatedAtMs,
  });

  List<CommunityWordContribution> get completedEntries =>
      entries.where((e) => e.hasTranslation).toList();

  Map<String, dynamic> toJson() => {
        'target_language': targetLanguage.toJson(),
        'source_language_code': sourceLanguageCode,
        'contributor_id': contributorId,
        'entries': entries.map((e) => e.toJson()).toList(),
        'updated_at_ms': updatedAtMs,
      };

  factory CommunityCourseDraft.fromJson(Map<String, dynamic> json) {
    return CommunityCourseDraft(
      targetLanguage: CustomLanguageSpec.fromJson(
        json['target_language'] as Map<String, dynamic>? ?? const {},
      ),
      sourceLanguageCode: (json['source_language_code'] as String?) ?? 'en',
      contributorId: (json['contributor_id'] as String?) ?? '',
      entries: (json['entries'] as List<dynamic>? ?? const [])
          .map(
            (e) => CommunityWordContribution.fromJson(e as Map<String, dynamic>),
          )
          .toList(),
      updatedAtMs: (json['updated_at_ms'] as int?) ?? 0,
    );
  }
}

class CommunityCourseBuildResult {
  final String languageId;
  final String dialectId;
  final int translatedWordCount;
  final int voicedWordCount;
  final String origin;
  final String status;
  final String localPackJsonPath;
  final bool uploadedToBackend;
  final Map<String, dynamic> generatedPackPayload;

  const CommunityCourseBuildResult({
    required this.languageId,
    required this.dialectId,
    required this.translatedWordCount,
    required this.voicedWordCount,
    required this.origin,
    required this.status,
    required this.localPackJsonPath,
    required this.uploadedToBackend,
    required this.generatedPackPayload,
  });
}

/// Community Course & Language Builder Service (v4.0.0 Section 2).
///
/// SINGLE-REPO RULE: Generates artifacts strictly matching LILON's existing
/// `language_packs/<lang>/` & `audio_packs/<lang>/` schema inside
/// `siwakotiutsav/lilon` with `origin: "community_created"` and initial status
/// `"COMMUNITY_CREATED"` / `"PENDING_REVIEW"`.
///
/// CRITICAL SAFETY CONSTRAINT: Strictly locks out the 6 already-playable
/// courses so community builder submissions can NEVER alter or overwrite them.
class CommunityCourseBuilderService {
  /// The 6 already-playable/complete courses that MUST NEVER be modified or
  /// overwritten by Community Course Builder submissions.
  static const Set<String> lockedCompleteLanguageIds = {
    'es',
    'ne',
    'nepal_bhasa',
    'tamang',
    'maithili',
    'tharu',
  };

  /// All IDs, ISO codes, dialect IDs, and canonical names for the 6 locked courses.
  static const Set<String> lockedCompleteIdentifiers = {
    'es',
    'es-mx',
    'es-es',
    'spanish',
    'español',
    'ne',
    'ne-np',
    'nepali',
    'नेपाली',
    'nepal_bhasa',
    'nepal-bhasa',
    'nepal bhasa',
    'new',
    'new_kathmandu_patan',
    'newari',
    'tamang',
    'tdg',
    'tamang_western',
    'eastern_tamang',
    'western_tamang',
    'maithili',
    'mai',
    'mai_nepal_standard',
    'tharu',
    'tkt',
    'tharu_kathoriya',
  };

  static const String canonicalSkeletonAsset =
      'assets/language_packs/ne_np_beginner_v1.json';

  final http.Client _http;
  final Future<Directory> Function()? _dirResolver;
  final Future<String> Function(String assetPath)? _assetLoader;

  CommunityCourseBuilderService({
    http.Client? httpClient,
    Future<Directory> Function()? directoryResolver,
    Future<String> Function(String assetPath)? assetLoader,
  })  : _http = httpClient ?? http.Client(),
        _dirResolver = directoryResolver,
        _assetLoader = assetLoader;

  /// Returns `true` if [identifier] refers to any of the 6 locked complete courses.
  static bool isLockedCompleteCourse(String identifier) {
    final norm = identifier
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'\s+'), ' ');
    if (norm.isEmpty) return false;
    final slug = norm.replaceAll(RegExp(r'[^a-z0-9]+'), '_');
    return lockedCompleteLanguageIds.contains(norm) ||
        lockedCompleteLanguageIds.contains(slug) ||
        lockedCompleteIdentifiers.contains(norm) ||
        lockedCompleteIdentifiers.contains(slug);
  }

  /// Throws [StateError] if [languageId], [dialectId], [name], or [iso6393]
  /// matches any of the 6 locked complete courses.
  static void assertCourseEditable({
    required String languageId,
    String dialectId = '',
    String name = '',
    String iso6393 = '',
  }) {
    for (final candidate in [languageId, dialectId, name, iso6393]) {
      if (isLockedCompleteCourse(candidate)) {
        throw StateError(
          'Protected course "$candidate" is already complete and cannot be modified by the Community Course Builder.',
        );
      }
    }
  }

  /// Returns ONLY unbuilt `COMING_SOON` languages from LILON's catalog,
  /// strictly excluding the 6 complete courses.
  static List<LanguageCourseSpec> eligibleComingSoonCourses() {
    return LilonLanguageCatalog.courses.where((course) {
      if (course.hasInstallablePack) return false;
      if (isLockedCompleteCourse(course.languageId)) return false;
      if (isLockedCompleteCourse(course.name)) return false;
      return course.isNepalLanguage;
    }).toList(growable: false);
  }

  static String slugify(String raw) {
    final clean = raw
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return clean.isEmpty ? 'custom_lang' : clean;
  }

  Future<Directory> _workspaceDir() async {
    final base = _dirResolver != null
        ? await _dirResolver()
        : await getApplicationSupportDirectory();
    final dir = Directory(p.join(base.path, 'lilon_community_courses'));
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir;
  }

  Future<File> _draftFile(String languageId, String dialectId) async {
    final dir = await _workspaceDir();
    return File(p.join(dir.path, 'draft_${slugify(languageId)}_${slugify(dialectId)}.json'));
  }

  /// Loads the canonical, non-randomized English/Nepali lesson skeleton
  /// preserving exact `vocab_id`s and unit/lesson order.
  Future<List<CanonicalSkeletonWord>> loadCanonicalDualLanguageSkeleton() async {
    final raw = _assetLoader != null
        ? await _assetLoader(canonicalSkeletonAsset)
        : await rootBundle.loadString(canonicalSkeletonAsset);
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    final ordered = <CanonicalSkeletonWord>[];
    int idx = 0;

    for (final sec in (decoded['sections'] as List<dynamic>? ?? const [])) {
      for (final unit in ((sec as Map)['units'] as List<dynamic>? ?? const [])) {
        final unitMap = unit as Map<String, dynamic>;
        final unitId = (unitMap['id'] as String?) ?? 'u_$idx';
        final unitTitle = (unitMap['title'] as String?) ?? 'Foundations';
        final lessons = unitMap['lessons'] as List<dynamic>? ?? const [];
        final defaultLesson = lessons.isNotEmpty
            ? lessons.first as Map<String, dynamic>
            : const <String, dynamic>{};
        final lessonId = (defaultLesson['id'] as String?) ?? '${unitId}_l1';
        final lessonTitle = (defaultLesson['title'] as String?) ?? unitTitle;

        for (final rawVocab in (unitMap['vocabulary'] as List<dynamic>? ?? const [])) {
          final v = rawVocab as Map<String, dynamic>;
          final vid = (v['id'] as String?) ?? 'skel_v_${idx + 1}';
          final neText = (v['es'] as String? ?? v['spanish'] as String? ?? '').trim();
          final enText = (v['en'] as String? ?? v['english'] as String? ?? '').trim();
          if (neText.isEmpty && enText.isEmpty) continue;
          ordered.add(
            CanonicalSkeletonWord(
              orderIndex: idx++,
              vocabId: vid,
              unitId: unitId,
              unitTitle: unitTitle,
              lessonId: lessonId,
              lessonTitle: lessonTitle,
              englishText: enText,
              nepaliText: neText,
              nepaliPhonetic: (v['phonetic'] as String?) ?? '',
              partOfSpeech: (v['pos'] as String?) ?? 'phrase',
            ),
          );
        }
      }
    }
    return ordered;
  }

  Future<CommunityCourseDraft?> loadDraft(
    String languageId,
    String dialectId,
  ) async {
    final f = await _draftFile(languageId, dialectId);
    if (!f.existsSync()) return null;
    try {
      return CommunityCourseDraft.fromJson(
        jsonDecode(f.readAsStringSync()) as Map<String, dynamic>,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> saveDraft(CommunityCourseDraft draft) async {
    assertCourseEditable(
      languageId: draft.targetLanguage.languageId,
      dialectId: draft.targetLanguage.dialectId,
      name: draft.targetLanguage.name,
      iso6393: draft.targetLanguage.iso6393,
    );
    final f = await _draftFile(
      draft.targetLanguage.languageId,
      draft.targetLanguage.dialectId,
    );
    f.writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert(draft.toJson()),
      flush: true,
    );
  }

  /// Generates a complete, LILON-compatible modular language pack JSON payload
  /// tagged strictly with `origin: "community_created"` and
  /// `status: "COMMUNITY_CREATED"` / `verification_status: "PENDING_REVIEW"`.
  /// Never includes contributor email addresses!
  Map<String, dynamic> buildSingleRepoPackPayload({
    required CustomLanguageSpec target,
    required ContributorSession contributor,
    required List<CommunityWordContribution> completedEntries,
  }) {
    assertCourseEditable(
      languageId: target.languageId,
      dialectId: target.dialectId,
      name: target.name,
      iso6393: target.iso6393,
    );

    final ordered = List<CommunityWordContribution>.from(completedEntries)
      ..sort((a, b) => a.orderIndex.compareTo(b.orderIndex));

    final vocabJson = <Map<String, dynamic>>[];
    final exercisesJson = <Map<String, dynamic>>[];
    final allTargets = ordered.map((e) => e.translatedText.trim()).toList();
    final allEnglish = ordered.map((e) => e.englishSource.trim()).toList();

    for (int i = 0; i < ordered.length; i++) {
      final entry = ordered[i];
      vocabJson.add({
        'id': entry.vocabId,
        'es': entry.translatedText.trim(),
        'en': entry.englishSource.trim(),
        'ne': entry.nepaliSource.trim(),
        'phonetic': entry.phoneticHint.trim(),
        'pos': 'phrase',
        'cefr': 'A1',
        'origin': 'community_created',
        'status': 'COMMUNITY_CREATED',
        'contributor_display_id': contributor.effectiveDisplayId,
      });

      final distractors = allEnglish
          .where((e) => e.isNotEmpty && e != entry.englishSource.trim())
          .take(3)
          .toList();
      while (distractors.length < 2) {
        distractors.add('Option ${distractors.length + 1}');
      }

      exercisesJson.add({
        'id': '${target.languageId}_ex_mc_${entry.vocabId}',
        'type': 'multiple_choice',
        'prompt': 'Select the meaning of "${entry.translatedText.trim()}"',
        'target': entry.englishSource.trim(),
        'options': [entry.englishSource.trim(), ...distractors],
        'correct_index': 0,
        'explanation':
            '${entry.translatedText.trim()} means "${entry.englishSource.trim()}" (${entry.nepaliSource.trim()}).',
        'origin': 'community_created',
      });

      final tileDistractors = allTargets
          .where((t) => t.isNotEmpty && t != entry.translatedText.trim())
          .take(3)
          .toList();
      final targetTokens = entry.translatedText.trim().split(RegExp(r'\s+'));
      exercisesJson.add({
        'id': '${target.languageId}_ex_wb_${entry.vocabId}',
        'type': 'word_bank',
        'prompt': 'Build "${entry.englishSource.trim()}" (${entry.nepaliSource.trim()})',
        'target': entry.translatedText.trim(),
        'word_bank': [...targetTokens, ...tileDistractors],
        'explanation':
            'Community-contributed translation by ${contributor.effectiveDisplayId}.',
        'origin': 'community_created',
      });
    }

    // Add a Match Pairs exercise when at least 3 words exist
    if (ordered.length >= 3) {
      final pairItems = ordered.take(4).toList();
      exercisesJson.add({
        'id': '${target.languageId}_ex_mp_1',
        'type': 'match_pairs',
        'prompt': 'Match the ${target.name} words with their meanings',
        'pairs': pairItems
            .map(
              (e) => {
                'es': e.translatedText.trim(),
                'en': e.englishSource.trim(),
              },
            )
            .toList(),
        'explanation': 'Community-built matching practice.',
        'origin': 'community_created',
      });
    }

    final hasAnyAudio = ordered.any((e) => e.hasAudio);

    return {
      'schema_version': 2,
      'origin': 'community_created',
      'status': 'COMMUNITY_CREATED',
      'language_info': {
        'language_id': target.languageId,
        'name': target.name,
        'native_name': target.nativeName.isNotEmpty ? target.nativeName : target.name,
        'dialect_id': target.dialectId,
        'dialect_name': target.dialectName,
        'iso_639_3': target.iso6393,
        'region': target.region,
        'writing_system': 'Community Script',
        'version': '1.0.0',
      },
      'verification': {
        'status': 'PENDING_REVIEW',
        'origin': 'community_created',
        'reviewer': 'Community-Contributed • Verified by learners, not yet linguist-reviewed',
        'license': 'CC-BY-4.0',
        'sources': ['lilon_community_builder'],
        'attribution':
            'Community-contributed course bootstrapped by ${contributor.effectiveDisplayId}.',
      },
      'capabilities': {
        'language_id': target.languageId,
        'dialect': target.dialectId,
        'text_lessons': true,
        'native_audio_available': hasAnyAudio,
        'offline_tts_available': false,
        'android_tts_available': false,
        'online_tts_available': false,
        'tts_supported': hasAnyAudio,
        'asr_supported': false,
        'pronunciation_scoring': false,
        'notes':
            'Community-created course (origin: community_created). Audio uses authentic human contributor recordings only.',
      },
      'sections': [
        {
          'id': '${target.languageId}_sec_community_1',
          'code': 'A1',
          'title': 'Section 1: ${target.name} Community Foundations',
          'subtitle': 'Community-Contributed • Verified by learners, not yet linguist-reviewed',
          'color': '#8B5CF6',
          'units': [
            {
              'id': '${target.languageId}_u1',
              'order': 1,
              'title': '${target.name} Essentials',
              'description':
                  'Community-built unit aligned to LILON\'s canonical English/Nepali skeleton.',
              'color': '#8B5CF6',
              'icon': 'waving_hand',
              'guidebook': {
                'overview':
                    'Community-Contributed • Verified by learners, not yet linguist-reviewed. Dialect: ${target.dialectName}.',
                'grammar_rules': const [],
                'conjugation_tables': const [],
                'key_phrases': ordered
                    .take(5)
                    .map(
                      (e) => {
                        'es': e.translatedText.trim(),
                        'en': e.englishSource.trim(),
                        'note': e.phoneticHint.trim(),
                      },
                    )
                    .toList(),
                'tips': [
                  'Tap 👍 or 👎 on any word or voice clip to help learners improve accuracy.',
                ],
              },
              'vocabulary': vocabJson,
              'lessons': [
                {
                  'id': '${target.languageId}_u1_l1',
                  'order': 1,
                  'title': '${target.name} Basics 1',
                  'xp_reward': 20,
                  'exercises': exercisesJson,
                },
              ],
            },
          ],
        },
      ],
    };
  }

  /// Submits a 20-word community course batch (with automatic `<20` remaining
  /// exception), saves it locally under `lilon_community_courses/`, registers
  /// any recorded voices in [catalogService], and optionally uploads to the
  /// single-repo backend (`/api/v1/community-courses`).
  Future<CommunityCourseBuildResult> submitCommunityCourseBatch({
    required CustomLanguageSpec target,
    required ContributorSession contributor,
    required List<CommunityWordContribution> entries,
    required ContributorConsent consent,
    required int totalSkeletonRemaining,
    required CommunityCatalogService catalogService,
    CommunitySubmissionService? submissionService,
  }) async {
    assertCourseEditable(
      languageId: target.languageId,
      dialectId: target.dialectId,
      name: target.name,
      iso6393: target.iso6393,
    );

    if (!consent.isComplete) {
      throw StateError(
        'All explicit contributor consent items (including zero AI voice training) are required.',
      );
    }

    final completed = entries.where((e) => e.hasTranslation).toList();
    final requiredMin = ContributionPriorityEngine.minimumBatchSize(
      remainingUncoveredPrompts: totalSkeletonRemaining,
    );
    if (completed.length < requiredMin) {
      throw StateError(
        'Please complete at least $requiredMin words before submitting (currently ${completed.length}).',
      );
    }

    final payload = buildSingleRepoPackPayload(
      target: target,
      contributor: contributor,
      completedEntries: completed,
    );

    final dir = await _workspaceDir();
    final packFile = File(
      p.join(dir.path, '${slugify(target.languageId)}_community_v1.json'),
    );
    final rawJson = const JsonEncoder.withIndent('  ').convert(payload);
    packFile.writeAsStringSync(rawJson, flush: true);

    // Register any recorded voices locally in CommunityCatalogService with mascot + voiceCategory!
    final voicedEntries = <CommunityRecordingEntry>[];
    final nowIso = DateTime.now().toUtc().toIso8601String();
    for (final item in completed) {
      if (!item.hasAudio) continue;
      final recId =
          '${target.languageId}_${target.dialectId}_${item.vocabId}_${contributor.contributorId}_${item.audioSha256.isNotEmpty ? item.audioSha256.substring(0, 6) : 'local'}';
      voicedEntries.add(
        CommunityRecordingEntry(
          recordingId: recId,
          contributorId: contributor.contributorId,
          contributorPseudonym: contributor.effectiveDisplayId,
          preferredMascotId: contributor.preferredMascotId,
          voiceCategory: contributor.voiceCategory,
          languageId: target.languageId,
          dialectId: target.dialectId,
          wordId: item.vocabId,
          itemType: 'vocabulary',
          text: item.translatedText.trim(),
          localPath: item.localAudioPath,
          sha256: item.audioSha256,
          durationSec: item.audioDurationSec,
          sizeBytes: item.audioSizeBytes,
          submittedAtUtc: nowIso,
          validationStatus: 'TECHNICAL_PASS',
          publicationStatus: PublicationStatus.communityCreated,
          origin: 'community_created',
        ),
      );
    }

    if (voicedEntries.isNotEmpty) {
      await catalogService.mergeLocalRecordings(
        target.languageId,
        voicedEntries,
      );
    }

    bool uploaded = false;
    if (contributor.backendUrl.trim().isNotEmpty &&
        contributor.sessionToken.trim().isNotEmpty) {
      try {
        final base = contributor.backendUrl.trim().replaceAll(RegExp(r'/+$'), '');
        final resp = await _http
            .post(
              Uri.parse('$base/api/v1/community-courses'),
              headers: {
                'Content-Type': 'application/json',
                'Authorization': 'Bearer ${contributor.sessionToken}',
              },
              body: jsonEncode({
                'target_language': target.toJson(),
                'origin': 'community_created',
                'status': 'COMMUNITY_CREATED',
                'preferred_mascot_id': contributor.preferredMascotId,
                'voice_category': contributor.voiceCategory.wire,
                'remaining_skeleton_count': totalSkeletonRemaining,
                'consent': consent.toJson(),
                'pack_payload': payload,
                'pack_sha256': sha256.convert(utf8.encode(rawJson)).toString(),
              }),
            )
            .timeout(CommunitySubmissionService.coldStartTimeout);
        uploaded = resp.statusCode == 200;
      } catch (_) {}
    }

    if (submissionService != null) {
      await submissionService.appendContributionHistory(
        ContributionHistoryRecord(
          batchId: 'course_${target.languageId}_${DateTime.now().millisecondsSinceEpoch}',
          languageId: target.languageId,
          dialectId: target.dialectId,
          contributorId: contributor.contributorId,
          submittedCount: completed.length,
          publishedCount: completed.length,
          status: 'COMMUNITY_CONTRIBUTED',
          submittedAtUtc: nowIso,
        ),
      );
    }

    return CommunityCourseBuildResult(
      languageId: target.languageId,
      dialectId: target.dialectId,
      translatedWordCount: completed.length,
      voicedWordCount: voicedEntries.length,
      origin: 'community_created',
      status: 'COMMUNITY_CREATED',
      localPackJsonPath: packFile.path,
      uploadedToBackend: uploaded,
      generatedPackPayload: payload,
    );
  }
}
