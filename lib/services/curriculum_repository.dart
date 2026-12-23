import 'dart:convert';

import 'package:flutter/services.dart';

import '../models/curriculum_models.dart';

class CurriculumRepository {
  static const List<String> sectionAssetPaths = [
    'assets/curriculum/section_a1.json',
    'assets/curriculum/section_a2.json',
    'assets/curriculum/section_b1.json',
    'assets/curriculum/section_b2.json',
    'assets/curriculum/section_c1.json',
  ];

  List<CefrSection> _sections = [];
  final Map<String, CurriculumUnit> _unitsById = {};
  final Map<String, Lesson> _lessonsById = {};
  final Map<String, VocabItem> _vocabById = {};
  final List<VocabItem> _allVocab = [];
  final List<ConjugationTable> _allConjugationTables = [];

  List<CefrSection> get sections => _sections;
  List<VocabItem> get allVocab => _allVocab;
  List<ConjugationTable> get allConjugationTables => _allConjugationTables;

  List<CurriculumUnit> get allUnits =>
      _sections.expand((s) => s.units).toList(growable: false);

  List<Lesson> get allLessons =>
      allUnits.expand((u) => u.lessons).toList(growable: false);

  CurriculumUnit? unitById(String id) => _unitsById[id];
  Lesson? lessonById(String id) => _lessonsById[id];
  VocabItem? vocabById(String id) => _vocabById[id];

  Future<void> loadAll() async {
    final loaded = <CefrSection>[];
    _unitsById.clear();
    _lessonsById.clear();
    _vocabById.clear();
    _allVocab.clear();
    _allConjugationTables.clear();

    for (final path in sectionAssetPaths) {
      final raw = await rootBundle.loadString(path);
      final jsonMap = jsonDecode(raw) as Map<String, dynamic>;
      final section = CefrSection.fromJson(jsonMap);
      loaded.add(section);

      for (final unit in section.units) {
        _unitsById[unit.id] = unit;
        for (final table in unit.guidebook.conjugationTables) {
          _allConjugationTables.add(table);
        }
        for (final vocab in unit.vocabulary) {
          _vocabById[vocab.id] = vocab;
          _allVocab.add(vocab);
        }
        for (final lesson in unit.lessons) {
          _lessonsById[lesson.id] = lesson;
        }
      }
    }

    _sections = loaded;
  }
}
