import '../models/curriculum_models.dart';

class LessonTeachCard {
  final VocabItem vocab;
  final String? grammarNote;

  const LessonTeachCard({
    required this.vocab,
    this.grammarNote,
  });
}

class LessonVocabHelper {
  /// Selects 4–5 focused vocabulary teaching cards for a given lesson,
  /// prioritizing words directly tested in the lesson's exercises and match pairs,
  /// and enriches each with a concise 1-line grammar note when relevant.
  static List<LessonTeachCard> buildTeachCards(
    CurriculumUnit unit,
    Lesson lesson, {
    int targetCount = 5,
  }) {
    final vocabById = {for (final v in unit.vocabulary) v.id: v};
    final vocabBySpanish = {
      for (final v in unit.vocabulary) v.spanish.toLowerCase(): v,
    };

    final selected = <VocabItem>[];
    final seenIds = <String>{};

    void addIfNew(VocabItem? item) {
      if (item == null) return;
      if (seenIds.add(item.id)) {
        selected.add(item);
      }
    }

    // 1. Pull words referenced by this lesson's exercises
    for (final ex in lesson.exercises) {
      if (ex.vocabId.isNotEmpty) {
        addIfNew(vocabById[ex.vocabId]);
      }
      for (final pair in ex.pairs) {
        addIfNew(vocabBySpanish[pair.spanish.toLowerCase()]);
      }
    }

    // 2. Top up to targetCount (4–5 cards) from the unit's vocabulary slice
    if (unit.vocabulary.isNotEmpty) {
      final startOffset = ((lesson.order - 1) * 2) % unit.vocabulary.length;
      for (int i = 0; i < unit.vocabulary.length && selected.length < targetCount; i++) {
        addIfNew(unit.vocabulary[(startOffset + i) % unit.vocabulary.length]);
      }
    }

    final trimmed = selected.take(targetCount).toList();
    return List.generate(trimmed.length, (idx) {
      final item = trimmed[idx];
      return LessonTeachCard(
        vocab: item,
        grammarNote: _grammarNoteFor(item, unit, idx),
      );
    });
  }

  static String? _grammarNoteFor(
    VocabItem v,
    CurriculumUnit unit,
    int index,
  ) {
    final lower = v.spanish.trim().toLowerCase();
    final pos = v.partOfSpeech.toLowerCase();

    // High-value Spanish exceptions & gender/article rules
    if (lower == 'el agua') {
      return 'Grammar: "agua" is feminine, but uses "el" in singular for smooth sound ("el agua fría").';
    }
    if (lower == 'el idioma' || lower == 'el problema' || lower == 'el tema') {
      return 'Grammar: Nouns ending in -ma from Greek are masculine ("el idioma").';
    }
    if (lower.startsWith('el ')) {
      return 'Grammar: Masculine singular noun — pairs with "el / un" and masculine adjectives.';
    }
    if (lower.startsWith('la ')) {
      return 'Grammar: Feminine singular noun — pairs with "la / una" and feminine adjectives (-a).';
    }
    if (lower.startsWith('los ')) {
      return 'Grammar: Masculine plural noun ("los") — adjectives also take plural -s/-es.';
    }
    if (lower.startsWith('las ')) {
      return 'Grammar: Feminine plural noun ("las") — adjectives match in feminine plural (-as).';
    }
    if (pos == 'verb' && lower.endsWith('se')) {
      return 'Grammar: Reflexive verb — place me / te / se / nos before the conjugated verb.';
    }
    if (lower.contains('soy') || lower.contains('ser')) {
      return 'Grammar: Uses SER for permanent identity, origin, professions, or time.';
    }
    if (lower.contains('estoy') || lower.contains('estar')) {
      return 'Grammar: Uses ESTAR for location, feelings, and temporary states.';
    }
    if (lower.startsWith('por ')) {
      return 'Grammar: Fixed POR expression — POR marks cause, duration, path, or exchange.';
    }
    if (lower.startsWith('para ')) {
      return 'Grammar: Uses PARA — PARA points toward goals, recipients, or deadlines.';
    }
    if (lower.contains('ojalá') || lower.endsWith(' que')) {
      return 'Grammar: Triggers the subjunctive mood when followed by a change of subject.';
    }
    if (pos == 'idiom' || pos == 'slang') {
      return 'Usage: Figurative everyday expression — learn it as a whole chunk rather than word-for-word.';
    }
    if (pos == 'adjective') {
      return 'Grammar: Spanish adjectives usually follow the noun and match its gender and number.';
    }

    // Fallback to a concise rule from this unit's guidebook on the first couple of cards
    if (unit.guidebook.grammarRules.isNotEmpty && index < 2) {
      final rule =
          unit.guidebook.grammarRules[index % unit.guidebook.grammarRules.length];
      return 'Tip: ${rule.title}.';
    }
    return null;
  }
}
