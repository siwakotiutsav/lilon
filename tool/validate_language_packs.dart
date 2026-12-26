import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

/// Automated Language Content Validator for LILON.
///
/// Validates both the structured GitHub database directories in
/// `language_packs/<lang>/` and the compiled offline bundles in
/// `assets/language_packs/*.json`, writing an honest `validation_report.json`
/// for each language.
///
/// IMPORTANT: Passing automated validation confirms structural, schema,
/// Unicode, distractor, and attribution integrity — it does NOT constitute
/// native-speaker linguistic verification.

const allowedVerificationStates = {
  'IMPORTED',
  'SOURCE_CHECKED',
  'LINGUIST_REVIEW_REQUIRED',
  'DRAFT_NEEDS_REVIEW',
  'PENDING_REVIEW',
  'COMMUNITY_CREATED',
  'VERIFIED',
  'NATIVE_SPEAKER_VERIFIED',
  'PUBLISHED',
};

const allowedExerciseTypes = {
  'word_bank',
  'multiple_choice',
  'listening',
  'speaking',
  'match_pairs',
  'fill_blank',
  'conjugation',
};

String norm(String s) => s
    .toLowerCase()
    .replaceAll(RegExp(r'[^\p{L}\p{N}\s]', unicode: true), '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

bool hasInvalidUnicode(String s) {
  if (s.contains('\uFFFD')) return true;
  if (RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]').hasMatch(s)) return true;
  return false;
}

Map<String, dynamic> validateLanguageFolder(Directory dir, String repoRoot) {
  final folderName = dir.path.split(Platform.pathSeparator).last;
  final errors = <String>[];
  final warnings = <String>[];

  final manifestFile = File('${dir.path}${Platform.pathSeparator}manifest.json');
  if (manifestFile.existsSync()) {
    final preview = jsonDecode(manifestFile.readAsStringSync()) as Map<String, dynamic>;
    if (preview['playable_lessons'] == false || preview['availability'] == 'coming_soon') {
      return {
        'folder': folderName,
        'language_id': preview['language_id'],
        'dialect_id': (preview['dialects'] is List && (preview['dialects'] as List).isNotEmpty)
            ? (preview['dialects'] as List).first['dialect_id']
            : '',
        'verification_status': 'COMING_SOON_PLACEHOLDER',
        'playable_lessons': false,
        'automated_checks_passed': true,
        'counts_checked': {'vocabulary': 0, 'lessons': 0, 'exercises': 0},
        'error_count': 0,
        'warning_count': 0,
        'errors': <String>[],
        'warnings': <String>[],
      };
    }
  }

  const requiredFiles = [
    'manifest.json',
    'vocabulary.json',
    'grammar.json',
    'lessons.json',
    'exercises.json',
    'sources.json',
    'licenses.json',
  ];

  for (final f in requiredFiles) {
    if (!File('${dir.path}${Platform.pathSeparator}$f').existsSync()) {
      errors.add('Missing required file: $f');
    }
  }
  if (errors.isNotEmpty) {
    return {'folder': folderName, 'passed': false, 'errors': errors, 'warnings': warnings};
  }

  final manifest = jsonDecode(
    File('${dir.path}${Platform.pathSeparator}manifest.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final vocabFile = jsonDecode(
    File('${dir.path}${Platform.pathSeparator}vocabulary.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final grammarFile = jsonDecode(
    File('${dir.path}${Platform.pathSeparator}grammar.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final lessonsFile = jsonDecode(
    File('${dir.path}${Platform.pathSeparator}lessons.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final exercisesFile = jsonDecode(
    File('${dir.path}${Platform.pathSeparator}exercises.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final sourcesFile = jsonDecode(
    File('${dir.path}${Platform.pathSeparator}sources.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final licensesFile = jsonDecode(
    File('${dir.path}${Platform.pathSeparator}licenses.json').readAsStringSync(),
  ) as Map<String, dynamic>;

  final langId = manifest['language_id'] as String? ?? '';
  final dialectId = manifest['dialect_id'] as String? ?? '';
  final verificationStatus = manifest['verification_status'] as String? ?? '';

  if (langId.isEmpty) errors.add('manifest.language_id is empty');
  if (dialectId.isEmpty) errors.add('manifest.dialect_id is empty');
  if (!allowedVerificationStates.contains(verificationStatus)) {
    errors.add('Invalid verification_status: $verificationStatus');
  }

  // Check dialect & language consistency across all JSON files
  for (final pair in [
    ('vocabulary.json', vocabFile),
    ('grammar.json', grammarFile),
    ('lessons.json', lessonsFile),
    ('exercises.json', exercisesFile),
    ('sources.json', sourcesFile),
    ('licenses.json', licensesFile),
  ]) {
    if (pair.$2['language_id'] != langId) {
      errors.add('${pair.$1} language_id mismatch (${pair.$2['language_id']} != $langId)');
    }
    if (pair.$2['dialect_id'] != dialectId) {
      errors.add('${pair.$1} dialect_id mismatch (${pair.$2['dialect_id']} != $dialectId)');
    }
  }

  // Sources & licenses check
  final sources = sourcesFile['sources'] as List<dynamic>? ?? [];
  final licenses = licensesFile['licenses'] as List<dynamic>? ?? [];
  if (sources.isEmpty) errors.add('sources.json has no sources');
  if (licenses.isEmpty) errors.add('licenses.json has no licenses');
  final validSourceIds = sources
      .map((s) => (s as Map<String, dynamic>)['source_id'] as String? ?? '')
      .where((id) => id.isNotEmpty)
      .toSet();

  // Vocabulary checks: missing translations, duplicates, Unicode, source attribution
  final vocabEntries = vocabFile['entries'] as List<dynamic>? ?? [];
  final vocabIds = <String>{};
  final seenTargets = <String>{};
  final seenEnglish = <String>{};

  for (final raw in vocabEntries) {
    final v = raw as Map<String, dynamic>;
    final wid = v['word_id'] as String? ?? '';
    final orig = v['original_word'] as String? ?? '';
    final eng = v['english_meaning'] as String? ?? '';
    final src = v['source'] as String? ?? '';
    final lic = v['license'] as String? ?? '';

    if (wid.isEmpty || !vocabIds.add(wid)) {
      errors.add('Duplicate or empty word_id: $wid');
    }
    if (orig.trim().isEmpty || eng.trim().isEmpty) {
      errors.add('Missing translation in vocab $wid');
    }
    if (hasInvalidUnicode(orig) || hasInvalidUnicode(eng)) {
      errors.add('Invalid Unicode in vocab $wid');
    }
    if (!seenTargets.add(norm(orig))) {
      errors.add('Duplicate normalized target word in vocab $wid ($orig)');
    }
    if (!seenEnglish.add(norm(eng))) {
      errors.add('Duplicate normalized English gloss in vocab $wid ($eng)');
    }
    if (src.isEmpty || !validSourceIds.contains(src)) {
      errors.add('Missing or unregistered source attribution in vocab $wid ($src)');
    }
    if (lic.isEmpty) {
      errors.add('Missing license in vocab $wid');
    }
  }

  // Capabilities & audio checks
  final caps = manifest['capabilities'] as Map<String, dynamic>? ?? {};
  final hasAudio = (caps['native_audio_available'] == true) || (caps['tts_supported'] == true);
  final hasAsr = caps['asr_supported'] == true;

  // Lesson & Exercise checks
  final lessons = lessonsFile['lessons'] as List<dynamic>? ?? [];
  final exercises = exercisesFile['exercises'] as List<dynamic>? ?? [];
  final exerciseIds = <String>{};

  for (final raw in lessons) {
    final l = raw as Map<String, dynamic>;
    final lid = l['lesson_id'] as String? ?? '';
    final vIds = (l['vocabulary_ids'] as List<dynamic>? ?? []).cast<String>();
    if (vIds.isEmpty) errors.add('Lesson $lid has no vocabulary_ids');
    for (final vid in vIds) {
      if (!vocabIds.contains(vid)) {
        errors.add('Broken vocab reference $vid in lesson $lid');
      }
    }
  }

  for (final raw in exercises) {
    final ex = raw as Map<String, dynamic>;
    final exId = ex['id'] as String? ?? '';
    final type = ex['type'] as String? ?? '';
    final vid = ex['vocab_id'] as String? ?? '';

    if (exId.isEmpty || !exerciseIds.add(exId)) {
      errors.add('Duplicate or empty exercise id: $exId');
    }
    if (!allowedExerciseTypes.contains(type)) {
      errors.add('Unsupported exercise type "$type" in $exId');
    }
    if (type == 'listening' && !hasAudio) {
      errors.add('Listening exercise $exId present when audio/TTS is unsupported');
    }
    if (type == 'speaking' && !hasAsr) {
      errors.add('Speaking exercise $exId present when ASR is unsupported');
    }
    if (vid.isNotEmpty && !vocabIds.contains(vid)) {
      errors.add('Broken vocab_id "$vid" in exercise $exId');
    }

    if (type == 'multiple_choice') {
      final opts = (ex['options'] as List<dynamic>? ?? []).cast<String>();
      final idx = ex['correct_index'] as int? ?? -1;
      if (opts.length < 2 || idx < 0 || idx >= opts.length) {
        errors.add('Invalid multiple_choice answer key in $exId');
      } else {
        final normOpts = opts.map(norm).toSet();
        if (normOpts.length != opts.length) {
          errors.add('Duplicate/colliding distractors in multiple_choice $exId: $opts');
        }
      }
    } else if (type == 'match_pairs') {
      final pairs = ex['pairs'] as List<dynamic>? ?? [];
      if (pairs.length < 2) {
        errors.add('Too few match_pairs in $exId');
      } else {
        final lhs = <String>{};
        final rhs = <String>{};
        for (final p in pairs) {
          final m = p as Map<String, dynamic>;
          final a = norm(m['es'] as String? ?? '');
          final b = norm(m['en'] as String? ?? '');
          if (a.isEmpty || b.isEmpty) {
            errors.add('Empty match_pair entry in $exId');
          }
          if (!lhs.add(a) || !rhs.add(b)) {
            errors.add('Duplicate pair value in match_pairs $exId');
          }
        }
      }
    } else if (type == 'word_bank') {
      final ans = (ex['answer'] as String? ?? '').trim();
      final bank = (ex['word_bank'] as List<dynamic>? ?? []).cast<String>();
      if (ans.isEmpty || bank.isEmpty) {
        errors.add('Missing answer or word_bank in $exId');
      }
    } else if (type == 'fill_blank') {
      final ans = (ex['answer'] as String? ?? '').trim();
      final opts = (ex['options'] as List<dynamic>? ?? []).cast<String>();
      if (ans.isEmpty || !opts.contains(ans)) {
        errors.add('fill_blank answer missing from options in $exId');
      }
      if (opts.map(norm).toSet().length != opts.length) {
        errors.add('Colliding options in fill_blank $exId');
      }
    }
  }

  // Verify bundled asset pack SHA-256 and parseability
  final assetRel = manifest['bundled_pack_asset'] as String? ?? '';
  final assetFile = File('$repoRoot${Platform.pathSeparator}${assetRel.replaceAll('/', Platform.pathSeparator)}');
  if (!assetFile.existsSync()) {
    errors.add('Bundled pack asset missing: $assetRel');
  } else {
    final raw = assetFile.readAsStringSync();
    final actualSha = sha256.convert(utf8.encode(raw)).toString();
    if (actualSha != manifest['pack_sha256']) {
      errors.add('SHA-256 mismatch between manifest and $assetRel');
    }
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    if ((decoded['language_info'] as Map?)?['language_id'] != langId) {
      errors.add('Bundled pack language_id mismatch in $assetRel');
    }
    if ((decoded['language_info'] as Map?)?['dialect_id'] != dialectId) {
      errors.add('Bundled pack dialect_id mismatch in $assetRel');
    }
  }

  if (manifest['native_speaker_verified'] != true) {
    warnings.add(
      'Content is $verificationStatus (source-checked from open linguistic corpora) and still requires native-speaker & linguist review before promotion to NATIVE_SPEAKER_VERIFIED.',
    );
  }

  final report = {
    'language_id': langId,
    'dialect_id': dialectId,
    'validated_at_utc': DateTime.now().toUtc().toIso8601String(),
    'automated_checks_passed': errors.isEmpty,
    'automated_validation_is_not_linguistic_verification': true,
    'verification_status': verificationStatus,
    'native_speaker_verified': manifest['native_speaker_verified'] == true,
    'counts_checked': {
      'vocabulary': vocabEntries.length,
      'lessons': lessons.length,
      'exercises': exercises.length,
      'sources': sources.length,
      'licenses': licenses.length,
    },
    'error_count': errors.length,
    'warning_count': warnings.length,
    'errors': errors,
    'warnings': warnings,
  };

  File('${dir.path}${Platform.pathSeparator}validation_report.json')
      .writeAsStringSync(const JsonEncoder.withIndent('  ').convert(report));
  return report;
}

void main() {
  final repoRoot = Directory.current.path;
  final packsRoot = Directory('$repoRoot${Platform.pathSeparator}language_packs');
  if (!packsRoot.existsSync()) {
    stderr.writeln('ERROR: language_packs/ directory not found.');
    exit(1);
  }

  bool allPassed = true;
  final dirs = packsRoot
      .listSync()
      .whereType<Directory>()
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));

  for (final d in dirs) {
    final report = validateLanguageFolder(d, repoRoot);
    final passed = report['automated_checks_passed'] == true;
    if (!passed) allPassed = false;
    final counts = report['counts_checked'] as Map<String, dynamic>? ?? {};
    stdout.writeln(
      '[${passed ? 'PASS' : 'FAIL'}] ${report['language_id']} (${report['dialect_id']}): '
      'vocab=${counts['vocabulary']}, lessons=${counts['lessons']}, exercises=${counts['exercises']}, '
      'errors=${report['error_count']}, warnings=${report['warning_count']}, '
      'status=${report['verification_status']}',
    );
    for (final err in (report['errors'] as List<dynamic>? ?? [])) {
      stderr.writeln('   ERROR: $err');
    }
  }

  if (!allPassed) {
    exit(1);
  }
  stdout.writeln(
    'ALL LANGUAGE PACKS PASSED AUTOMATED STRUCTURAL & ATTRIBUTION VALIDATION.',
  );
}
