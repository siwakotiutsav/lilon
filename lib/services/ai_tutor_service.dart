import '../models/curriculum_models.dart';
import '../models/language_models.dart';
import '../utils/speech_grader.dart';

class TutorReply {
  final String answer;
  final bool groundedInVerifiedResource;
  final List<String> citations;

  const TutorReply({
    required this.answer,
    required this.groundedInVerifiedResource,
    this.citations = const [],
  });
}

/// Retrieval-grounded offline AI Language Tutor for LILON.
///
/// Strictly retrieves answers from verified vocabulary, grammar rules,
/// conjugation tables, cultural notes, and speech capability metadata in the
/// active language pack. NEVER fabricates translations, grammar rules, or
/// pronunciations for under-resourced languages — explicitly acknowledges
/// uncertainty instead.
class AiTutorService {
  TutorReply answerQuestion({
    required String query,
    required LanguageCourseSpec course,
    required DialectVariety dialect,
    required String explanationLanguageCode,
    required List<VocabItem> verifiedVocab,
    required List<CurriculumUnit> verifiedUnits,
    CurriculumUnit? currentUnit,
  }) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      return TutorReply(
        answer:
            'Ask me about a word, grammar rule, pronunciation capability, or cultural note in ${course.name} (${dialect.name}).',
        groundedInVerifiedResource: true,
      );
    }

    final normQuery = SpeechGrader.normalize(trimmed);
    final rawLower = trimmed.toLowerCase();

    // 1. Speech / Pronunciation capability inquiry
    if (rawLower.contains('audio') ||
        rawLower.contains('voice') ||
        rawLower.contains('tts') ||
        rawLower.contains('speak') ||
        rawLower.contains('pronounc')) {
      final caps = dialect.capabilities;
      final buf = StringBuffer()
        ..writeln(
          'Verified speech capabilities for ${course.name} (${dialect.name}):',
        )
        ..writeln('• Text lessons: ${caps.textLessons ? "Available" : "Not yet available"}')
        ..writeln('• Native speaker audio: ${caps.nativeAudio ? "Verified" : "Not yet available"}')
        ..writeln('• Offline TTS: ${caps.ttsVerified ? "Verified (${caps.ttsLocale ?? ''})" : "Not yet verified"}')
        ..writeln('• Offline Speech Recognition (ASR): ${caps.asrVerified ? "Verified (${caps.asrLanguageCode ?? ''})" : "Not yet verified"}')
        ..writeln('• Pronunciation scoring: ${caps.pronunciationScoringVerified ? "Verified" : "Not yet verified"}');
      if (caps.notes.isNotEmpty) {
        buf.writeln('\nNote: ${caps.notes}');
      }
      return TutorReply(
        answer: buf.toString().trim(),
        groundedInVerifiedResource: true,
        citations: ['Speech Capability Registry (${dialect.dialectId})'],
      );
    }

    // 2. Dialect / cultural dress inquiry
    if (rawLower.contains('dialect') ||
        rawLower.contains('variety') ||
        rawLower.contains('dress') ||
        rawLower.contains('clothing') ||
        rawLower.contains('culture')) {
      final buf = StringBuffer()
        ..writeln('${course.name} (${course.nativeName}) — ${dialect.name}')
        ..writeln('Region: ${dialect.region}')
        ..writeln('Writing system: ${course.writingSystem}');
      if (course.culturalNote.isNotEmpty) {
        buf.writeln('\nCultural note: ${course.culturalNote}');
      }
      buf.writeln(
        '\nMascot attire: ${dialect.clothingPack.displayName} — ${dialect.clothingPack.verifiedReference}',
      );
      return TutorReply(
        answer: buf.toString().trim(),
        groundedInVerifiedResource: true,
        citations: ['LILON Catalog (${course.languageId}/${dialect.dialectId})'],
      );
    }

    // 3. If no verified pack is loaded for this language yet, honestly decline to invent facts!
    if (verifiedVocab.isEmpty && verifiedUnits.isEmpty) {
      return TutorReply(
        answer:
            'I do not have verified linguistic resources loaded yet for ${course.name} (${dialect.name}). '
            'To protect linguistic accuracy, LILON will not guess or invent translations, grammar rules, or pronunciations. '
            'Once a community-verified language pack is installed, I can answer from its verified dictionary and grammar notes.',
        groundedInVerifiedResource: false,
        citations: const [],
      );
    }

    // 4. Search verified/source-checked vocabulary (target script, English, Nepali, or pronunciation)
    final isNepaliUi = explanationLanguageCode == 'ne';
    final queryTokens = rawLower
        .split(RegExp(r'[\s,.;:!?()।"\-]+'))
        .where((t) => t.isNotEmpty)
        .toSet();
    final normQueryTokens = normQuery
        .split(' ')
        .where((t) => t.isNotEmpty)
        .toSet();

    bool matchesTerm(String candidate, {required bool normalized}) {
      if (candidate.isEmpty) return false;
      final haystack = normalized ? normQuery : rawLower;
      final tokens = normalized ? normQueryTokens : queryTokens;
      if (haystack == candidate) return true;
      if (tokens.contains(candidate)) return true;
      // Only allow substring matching for multi-word phrases or whole-word boundaries
      if (candidate.contains(' ') && haystack.contains(candidate)) return true;
      return false;
    }

    final matchedVocab = <VocabItem>[];
    for (final v in verifiedVocab) {
      final targetLower = v.spanish.toLowerCase().trim();
      final pronLower = v.pronunciation.toLowerCase().trim();
      final nepLower = v.nepali.toLowerCase().trim();
      final normTarget = SpeechGrader.normalize(v.spanish);
      final normEng = SpeechGrader.normalize(v.english);
      final normNep = SpeechGrader.normalize(v.nepali);

      final directHit = matchesTerm(targetLower, normalized: false) ||
          matchesTerm(normTarget, normalized: true) ||
          (normEng.length >= 3 && matchesTerm(normEng, normalized: true)) ||
          (nepLower.length >= 2 &&
              (matchesTerm(nepLower, normalized: false) ||
                  matchesTerm(normNep, normalized: true))) ||
          (pronLower.length >= 3 && matchesTerm(pronLower, normalized: false));

      if (directHit) {
        matchedVocab.add(v);
        if (matchedVocab.length >= 4) break;
      }
    }

    if (matchedVocab.isNotEmpty) {
      final buf = StringBuffer(
        isNepaliUi
            ? '${course.name} (${dialect.name}) शब्दकोशबाट प्राप्त जानकारी:\n'
            : 'From the ${course.name} (${dialect.name}) language database:\n',
      );
      final cites = <String>[];
      for (final v in matchedVocab) {
        buf.writeln('• ${v.spanish} = ${v.english}');
        if (v.nepali.isNotEmpty) {
          buf.writeln(
            isNepaliUi
                ? '  नेपाली अर्थ: ${v.nepali}'
                : '  Nepali gloss: ${v.nepali}',
          );
        }
        if (v.pronunciation.isNotEmpty && v.pronunciation != v.spanish) {
          buf.writeln(
            isNepaliUi
                ? '  उच्चारण: /${v.pronunciation}/'
                : '  Pronunciation guide: /${v.pronunciation}/',
          );
        }
        if (v.exampleEs.isNotEmpty) {
          buf.writeln('  Example: "${v.exampleEs}" — ${v.exampleEn}');
        }
        if (v.audio != null && v.audio!.audioAvailable) {
          final kind = v.audio!.voiceVerified && !v.audio!.isSynthetic
              ? 'Verified native audio'
              : 'Offline synthetic audio (${v.audio!.ttsModel ?? 'TTS'} • awaiting native review)';
          buf.writeln('  Audio: $kind');
        }
        final srcLabel = v.source.isNotEmpty ? ' • ${v.source}' : '';
        final revLabel = v.verificationStatus == 'LINGUIST_REVIEW_REQUIRED'
            ? ' [Awaiting Native Review]'
            : '';
        cites.add('${v.id}$srcLabel$revLabel');
      }
      return TutorReply(
        answer: buf.toString().trim(),
        groundedInVerifiedResource: true,
        citations: cites,
      );
    }

    // 5. Search verified grammar rules & conjugation tables (prioritize currentUnit)
    final orderedUnits = <CurriculumUnit>[
      if (currentUnit != null) currentUnit,
      ...verifiedUnits.where((u) => u.id != currentUnit?.id),
    ];

    for (final unit in orderedUnits) {
      for (final rule in unit.guidebook.grammarRules) {
        final combined =
            '${rule.title} ${rule.explanation} ${rule.exampleEs} ${rule.exampleEn}'
                .toLowerCase();
        final words = normQuery
            .split(' ')
            .where((w) => w.length >= 4)
            .toList();
        if (words.any((w) => combined.contains(w)) ||
            rawLower.contains('grammar') && unit == currentUnit) {
          final buf = StringBuffer()
            ..writeln('${rule.title} (${unit.title})')
            ..writeln(rule.explanation);
          if (rule.exampleEs.isNotEmpty) {
            buf.writeln('\nVerified example:');
            buf.writeln(
              '• ${rule.exampleEs}${rule.exampleEn.isNotEmpty ? ' — ${rule.exampleEn}' : ''}',
            );
          }
          return TutorReply(
            answer: buf.toString().trim(),
            groundedInVerifiedResource: true,
            citations: ['Guidebook: ${unit.title}'],
          );
        }
      }

      for (final table in unit.guidebook.conjugationTables) {
        final vLower = table.verb.toLowerCase();
        if (rawLower.contains(vLower) ||
            (rawLower.contains('conjugat') && unit == currentUnit)) {
          final buf = StringBuffer()
            ..writeln('${table.verb} — ${table.tense}:');
          for (final r in table.rows) {
            buf.writeln('• ${r.pronoun}: ${r.form}');
          }
          return TutorReply(
            answer: buf.toString().trim(),
            groundedInVerifiedResource: true,
            citations: ['Conjugation Table: ${table.verb}'],
          );
        }
      }
    }

    // 6. Strict uncertainty acknowledgement — NEVER fabricate facts!
    return TutorReply(
      answer:
          'I could not find a verified entry matching "$trimmed" in the installed ${course.name} (${dialect.name}) pack. '
          'Rather than guessing or inventing a translation or grammar rule, try asking about a word from the current unit'
          '${currentUnit != null ? ' ("${currentUnit.title}")' : ''}, or browse the Dictionary & Guidebook.',
      groundedInVerifiedResource: false,
      citations: const [],
    );
  }
}
