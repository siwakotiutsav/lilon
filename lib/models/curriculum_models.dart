import 'language_models.dart';

enum ExerciseType {
  wordBank,
  multipleChoice,
  listening,
  speaking,
  matchPairs,
  fillBlank,
  conjugation;

  static ExerciseType fromString(String value) {
    switch (value) {
      case 'word_bank':
      case 'free_text':
        // All free-text translation items route cleanly to tactile Word Bank tiles
        return ExerciseType.wordBank;
      case 'multiple_choice':
        return ExerciseType.multipleChoice;
      case 'listening':
        return ExerciseType.listening;
      case 'speaking':
        return ExerciseType.speaking;
      case 'match_pairs':
        return ExerciseType.matchPairs;
      case 'fill_blank':
        return ExerciseType.fillBlank;
      case 'conjugation':
        return ExerciseType.conjugation;
      default:
        return ExerciseType.multipleChoice;
    }
  }
}

class CefrSection {
  final String id;
  final String code;
  final String title;
  final String subtitle;
  final String colorHex;
  final List<CurriculumUnit> units;

  const CefrSection({
    required this.id,
    required this.code,
    required this.title,
    required this.subtitle,
    required this.colorHex,
    required this.units,
  });

  factory CefrSection.fromJson(Map<String, dynamic> json) {
    final code = json['code'] as String;
    return CefrSection(
      id: json['id'] as String,
      code: code,
      title: json['title'] as String,
      subtitle: json['subtitle'] as String,
      colorHex: json['color'] as String? ?? '#58CC02',
      units: (json['units'] as List<dynamic>)
          .map((u) => CurriculumUnit.fromJson(u as Map<String, dynamic>, code))
          .toList(),
    );
  }
}

class CurriculumUnit {
  final String id;
  final String sectionCode;
  final int order;
  final String title;
  final String description;
  final String icon;
  final String colorHex;
  final UnitGuidebook guidebook;
  final List<VocabItem> vocabulary;
  final List<Lesson> lessons;

  const CurriculumUnit({
    required this.id,
    required this.sectionCode,
    required this.order,
    required this.title,
    required this.description,
    required this.icon,
    required this.colorHex,
    required this.guidebook,
    required this.vocabulary,
    required this.lessons,
  });

  factory CurriculumUnit.fromJson(
    Map<String, dynamic> json,
    String sectionCode,
  ) {
    final unitId = json['id'] as String;
    return CurriculumUnit(
      id: unitId,
      sectionCode: sectionCode,
      order: json['order'] as int,
      title: json['title'] as String,
      description: json['description'] as String,
      icon: json['icon'] as String? ?? 'star',
      colorHex: json['color'] as String? ?? '#58CC02',
      guidebook: UnitGuidebook.fromJson(
        json['guidebook'] as Map<String, dynamic>,
      ),
      vocabulary: (json['vocabulary'] as List<dynamic>)
          .map(
            (v) => VocabItem.fromJson(
              v as Map<String, dynamic>,
              unitId: unitId,
              cefr: sectionCode,
            ),
          )
          .toList(),
      lessons: (json['lessons'] as List<dynamic>)
          .map(
            (l) => Lesson.fromJson(
              l as Map<String, dynamic>,
              unitId: unitId,
            ),
          )
          .toList(),
    );
  }
}

class UnitGuidebook {
  final String overview;
  final List<GrammarRule> grammarRules;
  final List<ConjugationTable> conjugationTables;
  final List<KeyPhrase> keyPhrases;
  final List<String> tips;

  const UnitGuidebook({
    required this.overview,
    required this.grammarRules,
    required this.conjugationTables,
    required this.keyPhrases,
    required this.tips,
  });

  factory UnitGuidebook.fromJson(Map<String, dynamic> json) {
    return UnitGuidebook(
      overview: json['overview'] as String? ?? '',
      grammarRules: (json['grammar_rules'] as List<dynamic>? ?? [])
          .map((g) => GrammarRule.fromJson(g as Map<String, dynamic>))
          .toList(),
      conjugationTables: (json['conjugation_tables'] as List<dynamic>? ?? [])
          .map((c) => ConjugationTable.fromJson(c as Map<String, dynamic>))
          .toList(),
      keyPhrases: (json['key_phrases'] as List<dynamic>? ?? [])
          .map((k) => KeyPhrase.fromJson(k as Map<String, dynamic>))
          .toList(),
      tips: (json['tips'] as List<dynamic>? ?? [])
          .map((e) => e as String)
          .toList(),
    );
  }
}

class GrammarRule {
  final String title;
  final String explanation;
  final String exampleEs;
  final String exampleEn;

  const GrammarRule({
    required this.title,
    required this.explanation,
    required this.exampleEs,
    required this.exampleEn,
  });

  factory GrammarRule.fromJson(Map<String, dynamic> json) {
    return GrammarRule(
      title: json['title'] as String? ?? '',
      explanation: json['explanation'] as String? ?? '',
      exampleEs: json['example_es'] as String? ?? '',
      exampleEn: json['example_en'] as String? ?? '',
    );
  }
}

class ConjugationTable {
  final String verb;
  final String meaning;
  final String tense;
  final List<ConjugationRow> rows;

  const ConjugationTable({
    required this.verb,
    required this.meaning,
    required this.tense,
    required this.rows,
  });

  factory ConjugationTable.fromJson(Map<String, dynamic> json) {
    return ConjugationTable(
      verb: json['verb'] as String? ?? '',
      meaning: json['meaning'] as String? ?? '',
      tense: json['tense'] as String? ?? 'Present',
      rows: (json['rows'] as List<dynamic>? ?? [])
          .map((r) => ConjugationRow.fromJson(r as Map<String, dynamic>))
          .toList(),
    );
  }
}

class ConjugationRow {
  final String pronoun;
  final String form;

  const ConjugationRow({required this.pronoun, required this.form});

  factory ConjugationRow.fromJson(Map<String, dynamic> json) {
    return ConjugationRow(
      pronoun: json['pronoun'] as String? ?? '',
      form: json['form'] as String? ?? '',
    );
  }
}

class KeyPhrase {
  final String spanish;
  final String english;
  final String note;

  const KeyPhrase({
    required this.spanish,
    required this.english,
    this.note = '',
  });

  factory KeyPhrase.fromJson(Map<String, dynamic> json) {
    return KeyPhrase(
      spanish: json['es'] as String? ?? '',
      english: json['en'] as String? ?? '',
      note: json['note'] as String? ?? '',
    );
  }
}

class VocabItem {
  final String id;
  final String spanish;
  final String english;
  final String nepali;
  final String partOfSpeech;
  final String pronunciation;
  final String exampleEs;
  final String exampleEn;
  final String unitId;
  final String cefr;
  final String source;
  final String verificationStatus;
  final AudioClipMetadata? audio;
  final AudioClipMetadata? sentenceAudio;

  const VocabItem({
    required this.id,
    required this.spanish,
    required this.english,
    this.nepali = '',
    required this.partOfSpeech,
    required this.pronunciation,
    required this.exampleEs,
    required this.exampleEn,
    required this.unitId,
    required this.cefr,
    this.source = '',
    this.verificationStatus = '',
    this.audio,
    this.sentenceAudio,
  });

  factory VocabItem.fromJson(
    Map<String, dynamic> json, {
    required String unitId,
    required String cefr,
  }) {
    final rawAudio = json['audio'];
    final rawSentAudio = json['sentence_audio'];
    return VocabItem(
      id: json['id'] as String,
      spanish: json['es'] as String,
      english: json['en'] as String,
      nepali: json['ne'] as String? ?? '',
      partOfSpeech: json['pos'] as String? ?? 'phrase',
      pronunciation: json['phonetic'] as String? ?? '',
      exampleEs: json['example_es'] as String? ?? '',
      exampleEn: json['example_en'] as String? ?? '',
      unitId: unitId,
      cefr: cefr,
      source: json['source'] as String? ?? '',
      verificationStatus: json['verification_status'] as String? ?? '',
      audio: rawAudio is Map<String, dynamic>
          ? AudioClipMetadata.fromJson(rawAudio)
          : null,
      sentenceAudio: rawSentAudio is Map<String, dynamic>
          ? AudioClipMetadata.fromJson(rawSentAudio)
          : null,
    );
  }
}

class Lesson {
  final String id;
  final String unitId;
  final int order;
  final String title;
  final String subtitle;
  final int xpReward;
  final List<Exercise> exercises;

  const Lesson({
    required this.id,
    required this.unitId,
    required this.order,
    required this.title,
    required this.subtitle,
    required this.xpReward,
    required this.exercises,
  });

  factory Lesson.fromJson(
    Map<String, dynamic> json, {
    required String unitId,
  }) {
    return Lesson(
      id: json['id'] as String,
      unitId: unitId,
      order: json['order'] as int? ?? 1,
      title: json['title'] as String,
      subtitle: json['subtitle'] as String? ?? '',
      xpReward: json['xp'] as int? ?? 20,
      exercises: (json['exercises'] as List<dynamic>)
          .map((e) => Exercise.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class MatchPair {
  final String spanish;
  final String english;

  const MatchPair({required this.spanish, required this.english});

  factory MatchPair.fromJson(Map<String, dynamic> json) {
    return MatchPair(
      spanish: json['es'] as String,
      english: json['en'] as String,
    );
  }
}

class Exercise {
  final String id;
  final ExerciseType type;
  final String prompt;
  final String promptLang; // 'es' or 'en'
  final String audioText;
  final String correctAnswer;
  final List<String> acceptedAnswers;
  final List<String> wordBank;
  final List<String> options;
  final int correctIndex;
  final String iconEmoji;
  final List<MatchPair> pairs;
  final String sentenceBefore;
  final String sentenceAfter;
  final String translation;
  final String verb;
  final String verbMeaning;
  final String tense;
  final List<ConjugationRow> conjugationRows;
  final List<int> blankIndices;
  final List<String> conjugationChoices;
  final String hint;
  final String explanation;
  final String vocabId;

  const Exercise({
    required this.id,
    required this.type,
    this.prompt = '',
    this.promptLang = 'es',
    this.audioText = '',
    this.correctAnswer = '',
    this.acceptedAnswers = const [],
    this.wordBank = const [],
    this.options = const [],
    this.correctIndex = 0,
    this.iconEmoji = '',
    this.pairs = const [],
    this.sentenceBefore = '',
    this.sentenceAfter = '',
    this.translation = '',
    this.verb = '',
    this.verbMeaning = '',
    this.tense = '',
    this.conjugationRows = const [],
    this.blankIndices = const [],
    this.conjugationChoices = const [],
    this.hint = '',
    this.explanation = '',
    this.vocabId = '',
  });

  factory Exercise.fromJson(Map<String, dynamic> json) {
    final type = ExerciseType.fromString(json['type'] as String? ?? '');
    final answer = json['answer'] as String? ?? '';
    final promptLang = json['prompt_lang'] as String? ?? 'es';
    var wordBank = (json['word_bank'] as List<dynamic>? ?? [])
        .map((e) => e as String)
        .toList();

    // Safeguard: if a converted free_text item has no word_bank, synthesize one
    // from the target sentence plus believable distractors.
    if ((type == ExerciseType.wordBank || type == ExerciseType.listening) &&
        wordBank.isEmpty &&
        answer.isNotEmpty) {
      wordBank = _synthesizeWordBank(
        answer: answer,
        isSpanishAnswer: promptLang == 'en' || type == ExerciseType.listening,
      );
    }

    return Exercise(
      id: json['id'] as String? ?? '',
      type: type,
      prompt: json['prompt'] as String? ?? '',
      promptLang: promptLang,
      audioText: json['audio_text'] as String? ?? '',
      correctAnswer: answer,
      acceptedAnswers: (json['accepted'] as List<dynamic>? ?? [])
          .map((e) => e as String)
          .toList(),
      wordBank: wordBank,
      options: (json['options'] as List<dynamic>? ?? [])
          .map((e) => e as String)
          .toList(),
      correctIndex: json['correct_index'] as int? ?? 0,
      iconEmoji: json['emoji'] as String? ?? '',
      pairs: (json['pairs'] as List<dynamic>? ?? [])
          .map((p) => MatchPair.fromJson(p as Map<String, dynamic>))
          .toList(),
      sentenceBefore: json['before'] as String? ?? '',
      sentenceAfter: json['after'] as String? ?? '',
      translation: json['translation'] as String? ?? '',
      verb: json['verb'] as String? ?? '',
      verbMeaning: json['verb_meaning'] as String? ?? '',
      tense: json['tense'] as String? ?? '',
      conjugationRows: (json['rows'] as List<dynamic>? ?? [])
          .map((r) => ConjugationRow.fromJson(r as Map<String, dynamic>))
          .toList(),
      blankIndices: (json['blanks'] as List<dynamic>? ?? [])
          .map((e) => e as int)
          .toList(),
      conjugationChoices: (json['choices'] as List<dynamic>? ?? [])
          .map((e) => e as String)
          .toList(),
      hint: json['hint'] as String? ?? '',
      explanation: json['explanation'] as String? ?? '',
      vocabId: json['vocab_id'] as String? ?? '',
    );
  }

  static List<String> _synthesizeWordBank({
    required String answer,
    required bool isSpanishAnswer,
  }) {
    final cleaned = answer
        .replaceAll(RegExp(r'[¿?¡!.,;:]'), '')
        .trim();
    final tokens = cleaned
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    final bank = List<String>.from(tokens);
    final lowerSet = tokens.map((w) => w.toLowerCase()).toSet();

    const esDistractors = [
      'siempre',
      'pero',
      'muy',
      'también',
      'porque',
      'ahora',
      'mucho',
      'donde',
    ];
    const enDistractors = [
      'always',
      'very',
      'also',
      'today',
      'never',
      'because',
      'here',
      'more',
    ];
    final pool = isSpanishAnswer ? esDistractors : enDistractors;
    int added = 0;
    for (final d in pool) {
      if (added >= 3) break;
      if (lowerSet.add(d.toLowerCase())) {
        bank.add(d);
        added++;
      }
    }

    // Deterministic shuffle based on answer hash
    final seed = answer.codeUnits.fold<int>(7, (acc, c) => acc * 31 + c);
    for (int i = bank.length - 1; i > 0; i--) {
      final j = (seed + i * 17).abs() % (i + 1);
      final tmp = bank[i];
      bank[i] = bank[j];
      bank[j] = tmp;
    }
    return bank;
  }
}
