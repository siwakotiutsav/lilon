import 'dart:convert';

import 'package:flutter/services.dart';

import '../models/curriculum_models.dart';
import '../models/language_models.dart';
import 'language_pack_manager.dart';

/// Lazy-loading multilingual curriculum repository.
///
/// Loads ONLY the active language pack into memory so the app never keeps
/// every language database in RAM. Preserves the existing Spanish A1–C1
/// curriculum loader 100% intact.
class CurriculumRepository {
  static const List<String> sectionAssetPaths = [
    'assets/curriculum/section_a1.json',
    'assets/curriculum/section_a2.json',
    'assets/curriculum/section_b1.json',
    'assets/curriculum/section_b2.json',
    'assets/curriculum/section_c1.json',
  ];

  String _activeLanguageId = 'es';
  String _packVersion = '2.1.0';
  String _packDialectId = 'es-MX';
  String _packDialectName = 'Latin American Spanish (Mexico)';
  String _packAttribution = 'LILON Curated Spanish A1–C1 Course';
  ContentVerificationStatus _verificationStatus =
      ContentVerificationStatus.published;

  List<CefrSection> _sections = [];
  final Map<String, CurriculumUnit> _unitsById = {};
  final Map<String, Lesson> _lessonsById = {};
  final Map<String, VocabItem> _vocabById = {};
  final List<VocabItem> _allVocab = [];
  final List<ConjugationTable> _allConjugationTables = [];

  String get activeLanguageId => _activeLanguageId;
  String get packVersion => _packVersion;
  String get packDialectId => _packDialectId;
  String get packDialectName => _packDialectName;
  String get packAttribution => _packAttribution;
  ContentVerificationStatus get verificationStatus => _verificationStatus;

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

  void _clearInMemory() {
    _sections = [];
    _unitsById.clear();
    _lessonsById.clear();
    _vocabById.clear();
    _allVocab.clear();
    _allConjugationTables.clear();
  }

  void _indexSections(List<CefrSection> loaded) {
    for (final section in loaded) {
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

  /// Backward-compatible Spanish loader (preserved for existing code & tests).
  Future<void> loadAll() async {
    await loadForLanguage(languageId: 'es');
  }

  /// Lazily loads ONLY the active language pack into memory.
  Future<void> loadForLanguage({
    required String languageId,
    InstalledLanguagePack? installedPack,
    LanguagePackManager? packManager,
  }) async {
    _clearInMemory();
    _activeLanguageId = languageId;

    if (languageId == 'es') {
      final loaded = <CefrSection>[];
      for (final path in sectionAssetPaths) {
        final raw = await rootBundle.loadString(path);
        final jsonMap = jsonDecode(raw) as Map<String, dynamic>;
        loaded.add(CefrSection.fromJson(jsonMap));
      }
      _packVersion = '2.1.0';
      _packAttribution = 'LILON Curated Spanish A1–C1 Course';
      _verificationStatus = ContentVerificationStatus.published;
      _indexSections(loaded);
      return;
    }

    if (installedPack != null && packManager != null) {
      final payload = await packManager.loadInstalledPackJson(installedPack);
      loadFromPackJson(languageId: languageId, payload: payload);
      return;
    }

    // No verified pack installed for this language yet -> keep empty cleanly
    final spec = LilonLanguageCatalog.maybeById(languageId);
    _packVersion = spec?.packVersion ?? '0.0.0';
    _packAttribution =
        'No verified offline pack installed for ${spec?.name ?? languageId}.';
    _verificationStatus =
        spec?.verificationStatus ?? ContentVerificationStatus.unverified;
  }

  /// Parses an already-loaded modular language pack JSON (also used in tests).
  void loadFromPackJson({
    required String languageId,
    required Map<String, dynamic> payload,
  }) {
    _clearInMemory();
    _activeLanguageId = languageId;

    final langInfo =
        payload['language_info'] as Map<String, dynamic>? ?? const {};
    final verification =
        payload['verification'] as Map<String, dynamic>? ?? const {};

    _packVersion = (langInfo['version'] as String?) ?? '1.0.0';
    _packDialectId = (langInfo['dialect_id'] as String?) ?? '';
    _packDialectName = (langInfo['dialect_name'] as String?) ?? '';
    _packAttribution = (verification['attribution'] as String?) ??
        (verification['reviewer'] as String?) ??
        'Source-Checked LILON Language Pack';

    final statusRaw = (verification['status'] as String?) ?? 'unverified';
    _verificationStatus = ContentVerificationStatus.fromWire(statusRaw);

    final rawSections = payload['sections'] as List<dynamic>? ?? const [];
    final loaded = rawSections
        .map((s) => CefrSection.fromJson(s as Map<String, dynamic>))
        .toList();
    _indexSections(loaded);
  }
}
