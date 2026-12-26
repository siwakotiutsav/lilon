import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

const _owner = 'siwakotiutsav';

class _LangSpec {
  final String languageId;
  final String slug;
  final String repo;
  final String name;
  final String nativeName;
  final String iso;
  final List<Map<String, String>> dialects;
  final String sourceType; // 'nepali_asset' | 'pack_dir' | 'empty'
  final String? packDir;

  const _LangSpec({
    required this.languageId,
    required this.slug,
    required this.repo,
    required this.name,
    required this.nativeName,
    required this.iso,
    required this.dialects,
    required this.sourceType,
    this.packDir,
  });
}

const _languages = <_LangSpec>[
  _LangSpec(
    languageId: 'ne',
    slug: 'nepali',
    repo: 'lilon-lang-nepali',
    name: 'Nepali',
    nativeName: 'नेपाली',
    iso: 'ne',
    dialects: [
      {'dialect_id': 'ne-NP', 'name': 'Standard Nepali (Kathmandu)'},
    ],
    sourceType: 'nepali_asset',
  ),
  _LangSpec(
    languageId: 'tamang',
    slug: 'tamang',
    repo: 'lilon-lang-tamang',
    name: 'Tamang',
    nativeName: 'तामाङ',
    iso: 'tdg/taj',
    dialects: [
      {'dialect_id': 'tamang_western', 'name': 'Western Tamang (Sahu, tdg)'},
      {'dialect_id': 'tamang_eastern', 'name': 'Eastern Tamang (taj)'},
    ],
    sourceType: 'pack_dir',
    packDir: 'tamang',
  ),
  _LangSpec(
    languageId: 'nepal_bhasa',
    slug: 'nepal-bhasa',
    repo: 'lilon-lang-nepal-bhasa',
    name: 'Nepal Bhasa (Newari)',
    nativeName: 'नेपाल भाषा',
    iso: 'new',
    dialects: [
      {'dialect_id': 'new_kathmandu_patan', 'name': 'Kathmandu–Patan (Yen–Yala)'},
      {'dialect_id': 'new_bhaktapur', 'name': 'Bhaktapur (Khwopa)'},
      {'dialect_id': 'new_dolakha', 'name': 'Dolakha Newar'},
    ],
    sourceType: 'pack_dir',
    packDir: 'nepal_bhasa',
  ),
  _LangSpec(
    languageId: 'maithili',
    slug: 'maithili',
    repo: 'lilon-lang-maithili',
    name: 'Maithili',
    nativeName: 'मैथिली',
    iso: 'mai',
    dialects: [
      {'dialect_id': 'mai_nepal_standard', 'name': 'Nepal Maithili (Janakpur)'},
    ],
    sourceType: 'pack_dir',
    packDir: 'maithili',
  ),
  _LangSpec(
    languageId: 'bhojpuri',
    slug: 'bhojpuri',
    repo: 'lilon-lang-bhojpuri',
    name: 'Bhojpuri',
    nativeName: 'भोजपुरी',
    iso: 'bho',
    dialects: [
      {'dialect_id': 'bho_nepal', 'name': 'Nepal Bhojpuri'},
    ],
    sourceType: 'empty',
  ),
  _LangSpec(
    languageId: 'awadhi',
    slug: 'awadhi',
    repo: 'lilon-lang-awadhi',
    name: 'Awadhi',
    nativeName: 'अवधी',
    iso: 'awa',
    dialects: [
      {'dialect_id': 'awa_nepal', 'name': 'Nepal Awadhi'},
    ],
    sourceType: 'empty',
  ),
  _LangSpec(
    languageId: 'tharu',
    slug: 'tharu',
    repo: 'lilon-lang-tharu',
    name: 'Tharu',
    nativeName: 'थारू',
    iso: 'tkt/thl/thr/the/thq',
    dialects: [
      {'dialect_id': 'tharu_kathoriya', 'name': 'Kathoriya Tharu (Kailali, tkt)'},
      {'dialect_id': 'tharu_dangaura', 'name': 'Dangaura Tharu (Dang, thl)'},
      {'dialect_id': 'tharu_rana', 'name': 'Rana Tharu (thr)'},
      {'dialect_id': 'tharu_chitwania', 'name': 'Chitwania Tharu (the)'},
      {'dialect_id': 'tharu_kochila', 'name': 'Kochila / Eastern Tharu (thq)'},
    ],
    sourceType: 'pack_dir',
    packDir: 'tharu',
  ),
  _LangSpec(
    languageId: 'limbu',
    slug: 'limbu',
    repo: 'lilon-lang-limbu',
    name: 'Limbu (Yakthung)',
    nativeName: 'लिम्बु / ᤕᤠᤰᤌᤢᤱ',
    iso: 'lif',
    dialects: [
      {'dialect_id': 'limbu_panthare', 'name': 'Panthare Limbu'},
      {'dialect_id': 'limbu_phedappe', 'name': 'Phedappe Limbu'},
    ],
    sourceType: 'empty',
  ),
  _LangSpec(
    languageId: 'gurung',
    slug: 'gurung',
    repo: 'lilon-lang-gurung',
    name: 'Gurung (Tamu)',
    nativeName: 'गुरुङ / तमु क्यी',
    iso: 'gvr',
    dialects: [
      {'dialect_id': 'gurung_western', 'name': 'Western Gurung (Kaski/Syangja)'},
      {'dialect_id': 'gurung_eastern', 'name': 'Eastern Gurung (Lamjung/Gorkha)'},
    ],
    sourceType: 'empty',
  ),
  _LangSpec(
    languageId: 'magar',
    slug: 'magar',
    repo: 'lilon-lang-magar',
    name: 'Magar',
    nativeName: 'मगर',
    iso: 'mgp/mrd/kjl',
    dialects: [
      {'dialect_id': 'magar_eastern_dhut', 'name': 'Eastern Magar (Dhut, mgp)'},
      {'dialect_id': 'magar_western_dhut', 'name': 'Western Magar (Dhut, mrd)'},
      {'dialect_id': 'magar_kham', 'name': 'Kham Magar (kjl)'},
    ],
    sourceType: 'empty',
  ),
  _LangSpec(
    languageId: 'sherpa',
    slug: 'sherpa',
    repo: 'lilon-lang-sherpa',
    name: 'Sherpa',
    nativeName: 'शेर्पा',
    iso: 'xsr',
    dialects: [
      {'dialect_id': 'sherpa_solukhumbu', 'name': 'Solukhumbu Sherpa'},
    ],
    sourceType: 'empty',
  ),
  _LangSpec(
    languageId: 'doteli',
    slug: 'doteli',
    repo: 'lilon-lang-doteli',
    name: 'Doteli',
    nativeName: 'डोटेली',
    iso: 'dty',
    dialects: [
      {'dialect_id': 'doteli_standard', 'name': 'Standard Doteli'},
    ],
    sourceType: 'empty',
  ),
  _LangSpec(
    languageId: 'santali',
    slug: 'santali',
    repo: 'lilon-lang-santali',
    name: 'Santali',
    nativeName: 'सन्ताली / ᱥᱟᱱᱛᱟᱲᱤ',
    iso: 'sat',
    dialects: [
      {'dialect_id': 'santali_nepal', 'name': 'Nepal Santali (Jhapa/Morang)'},
    ],
    sourceType: 'empty',
  ),
  _LangSpec(
    languageId: 'rajbanshi',
    slug: 'rajbanshi',
    repo: 'lilon-lang-rajbanshi',
    name: 'Rajbanshi',
    nativeName: 'राजवंशी',
    iso: 'rjs',
    dialects: [
      {'dialect_id': 'rajbanshi_nepal', 'name': 'Nepal Rajbanshi'},
    ],
    sourceType: 'empty',
  ),
  _LangSpec(
    languageId: 'bantawa',
    slug: 'bantawa',
    repo: 'lilon-lang-bantawa',
    name: 'Bantawa (Rai)',
    nativeName: 'बान्तवा राई',
    iso: 'bap',
    dialects: [
      {'dialect_id': 'bantawa_bhojpur', 'name': 'Bhojpur Bantawa'},
    ],
    sourceType: 'empty',
  ),
  _LangSpec(
    languageId: 'sunuwar',
    slug: 'sunuwar',
    repo: 'lilon-lang-sunuwar',
    name: 'Sunuwar (Koints)',
    nativeName: 'सुनुवार / कोइँच',
    iso: 'suz',
    dialects: [
      {'dialect_id': 'sunuwar_koints', 'name': 'Koints Sunuwar'},
    ],
    sourceType: 'empty',
  ),
  _LangSpec(
    languageId: 'chepang',
    slug: 'chepang',
    repo: 'lilon-lang-chepang',
    name: 'Chepang',
    nativeName: 'चेपाङ',
    iso: 'cdm',
    dialects: [
      {'dialect_id': 'chepang_central', 'name': 'Central Chepang'},
    ],
    sourceType: 'empty',
  ),
  _LangSpec(
    languageId: 'dhimal',
    slug: 'dhimal',
    repo: 'lilon-lang-dhimal',
    name: 'Dhimal',
    nativeName: 'धिमाल',
    iso: 'dhi',
    dialects: [
      {'dialect_id': 'dhimal_eastern', 'name': 'Eastern Dhimal'},
      {'dialect_id': 'dhimal_western', 'name': 'Western Dhimal'},
    ],
    sourceType: 'empty',
  ),
  _LangSpec(
    languageId: 'thakali',
    slug: 'thakali',
    repo: 'lilon-lang-thakali',
    name: 'Thakali',
    nativeName: 'थकाली',
    iso: 'ths',
    dialects: [
      {'dialect_id': 'thakali_thak_khola', 'name': 'Thak Khola Thakali'},
    ],
    sourceType: 'empty',
  ),
  _LangSpec(
    languageId: 'sanskrit',
    slug: 'sanskrit',
    repo: 'lilon-lang-sanskrit',
    name: 'Sanskrit',
    nativeName: 'संस्कृतम्',
    iso: 'sa',
    dialects: [
      {'dialect_id': 'sanskrit_classical', 'name': 'Classical Sanskrit'},
    ],
    sourceType: 'empty',
  ),
];

String _extractTemplate(String pySrc, String varName) {
  final tripleSingle = "$varName = r'''";
  final tripleDouble = '$varName = """';
  int start = pySrc.indexOf(tripleSingle);
  String delim = "'''";
  if (start >= 0) {
    start += tripleSingle.length;
  } else {
    start = pySrc.indexOf(tripleDouble);
    if (start < 0) throw StateError('Template $varName not found');
    start += tripleDouble.length;
    delim = '"""';
  }
  final end = pySrc.indexOf(delim, start);
  if (end < 0) throw StateError('Unterminated template $varName');
  return pySrc.substring(start, end);
}

String _prettyJson(Object obj) =>
    '${const JsonEncoder.withIndent('  ').convert(obj)}\n';

Map<String, dynamic> _loadContent(String lilonRoot, _LangSpec spec) {
  final primaryDialect = spec.dialects.first['dialect_id']!;
  final vocabItems = <Map<String, dynamic>>[];
  final lessons = <dynamic>[];
  final grammar = <dynamic>[];
  final exercises = <dynamic>[];
  dynamic sources;
  dynamic licenses;

  if (spec.sourceType == 'nepali_asset') {
    final pack = jsonDecode(
      File(p.join(lilonRoot, 'assets', 'language_packs', 'ne_np_beginner_v1.json'))
          .readAsStringSync(),
    ) as Map<String, dynamic>;
    for (final sec in (pack['sections'] as List? ?? const [])) {
      for (final unit in ((sec as Map)['units'] as List? ?? const [])) {
        final u = unit as Map<String, dynamic>;
        for (final rawV in (u['vocabulary'] as List? ?? const [])) {
          final v = rawV as Map<String, dynamic>;
          vocabItems.add({
            'word_id': v['id'],
            'language': spec.languageId,
            'dialect': primaryDialect,
            'category': u['title'] ?? 'Foundations',
            'item_type': 'vocabulary',
            'text': v['spanish'],
            'transliteration': v['pronunciation'] ?? '',
            'translation': v['english'],
            'example_sentence': v['example_es'] ?? '',
            'example_translation': v['example_en'] ?? '',
            'pronunciations': <dynamic>[],
          });
          final exEs = (v['example_es'] as String? ?? '').trim();
          if (exEs.isNotEmpty) {
            vocabItems.add({
              'word_id': '${v['id']}_sentence',
              'language': spec.languageId,
              'dialect': primaryDialect,
              'category': u['title'] ?? 'Foundations',
              'item_type': 'sentence',
              'text': exEs,
              'transliteration': '',
              'translation': v['example_en'] ?? '',
              'pronunciations': <dynamic>[],
            });
          }
        }
        for (final rawL in (u['lessons'] as List? ?? const [])) {
          final l = rawL as Map<String, dynamic>;
          final exList = (l['exercises'] as List? ?? const []);
          lessons.add({
            'unit_id': u['id'],
            'lesson_id': l['id'],
            'title': l['title'],
            'exercise_count': exList.length,
          });
          exercises.addAll(exList);
        }
        final gb = u['guidebook'] as Map<String, dynamic>? ?? const {};
        grammar.addAll((gb['grammar_rules'] as List? ?? const []));
      }
    }
    sources = pack['sources'] ?? [
      {'name': 'LILON Nepali Beginner Foundations'},
    ];
    licenses = [
      {'license': 'CC-BY-4.0 / LILON Noncommercial Educational Content'},
    ];
  } else if (spec.sourceType == 'pack_dir') {
    final pdir = p.join(lilonRoot, 'language_packs', spec.packDir!);
    final rawVocab = jsonDecode(File(p.join(pdir, 'vocabulary.json')).readAsStringSync());
    final entries = rawVocab is Map ? (rawVocab['vocabulary'] as List? ?? const []) : (rawVocab as List);
    for (int i = 0; i < entries.length; i++) {
      final v = entries[i] as Map<String, dynamic>;
      final wid = (v['word_id'] ?? v['id'] ?? '${spec.languageId}_${(i + 1).toString().padLeft(4, '0')}').toString();
      vocabItems.add({
        'word_id': wid,
        'language': spec.languageId,
        'dialect': (v['dialect'] as String?) ?? primaryDialect,
        'category': (v['category'] ?? v['unit_title'] ?? 'Core Vocabulary').toString(),
        'item_type': v['part_of_speech'] == 'phrase' ? 'sentence' : 'vocabulary',
        'text': (v['original_word'] ?? v['word'] ?? v['text'] ?? '').toString(),
        'transliteration': (v['transliteration'] ?? '').toString(),
        'translation': (v['english_meaning'] ?? v['translation'] ?? '').toString(),
        'nepali_meaning': (v['nepali_meaning'] ?? '').toString(),
        'source': (v['source'] ?? '').toString(),
        'pronunciations': <dynamic>[],
      });
    }
    final rawLessons = jsonDecode(File(p.join(pdir, 'lessons.json')).readAsStringSync());
    lessons.addAll(rawLessons is Map ? (rawLessons['lessons'] as List? ?? const []) : (rawLessons as List));
    final rawGrammar = jsonDecode(File(p.join(pdir, 'grammar.json')).readAsStringSync());
    grammar.addAll(rawGrammar is Map ? (rawGrammar['grammar'] as List? ?? const []) : (rawGrammar as List));
    final rawEx = jsonDecode(File(p.join(pdir, 'exercises.json')).readAsStringSync());
    exercises.addAll(rawEx is Map ? (rawEx['exercises'] as List? ?? const []) : (rawEx as List));
    sources = jsonDecode(File(p.join(pdir, 'sources.json')).readAsStringSync());
    licenses = jsonDecode(File(p.join(pdir, 'licenses.json')).readAsStringSync());
  } else {
    sources = {
      'sources': <dynamic>[],
      'note': 'Community linguistic documentation needed — no invented entries.',
    };
    licenses = {
      'licenses': <dynamic>[],
      'policy': 'Noncommercial open educational redistribution; no AI voice training.',
    };
  }

  return {
    'vocab_items': vocabItems,
    'lessons': lessons,
    'grammar': grammar,
    'exercises': exercises,
    'sources': sources,
    'licenses': licenses,
  };
}

void _run(List<String> cmd, String cwd) {
  final res = Process.runSync(cmd.first, cmd.sublist(1), workingDirectory: cwd);
  if (res.exitCode != 0) {
    throw ProcessException(cmd.first, cmd.sublist(1), '${res.stdout}\n${res.stderr}', res.exitCode);
  }
}

void main(List<String> args) {
  final lilonRoot = Directory.current.path;
  final push = args.contains('--push');
  String outBase = p.join(Directory.systemTemp.path, 'lilon_multi_repos');
  for (int i = 0; i < args.length - 1; i++) {
    if (args[i] == '--out-dir') outBase = args[i + 1];
  }

  final pySrc = File(p.join(lilonRoot, 'tool', 'bootstrap_language_repos.py')).readAsStringSync();
  final validateAudioPy = _extractTemplate(pySrc, 'VALIDATE_AUDIO_PY');
  final buildAudioPackPy = _extractTemplate(pySrc, 'BUILD_AUDIO_PACK_PY');
  final updateCatalogPy = _extractTemplate(pySrc, 'UPDATE_CATALOG_PY');
  final validateYml = _extractTemplate(pySrc, 'VALIDATE_WORKFLOW_YML');
  final publishYml = _extractTemplate(pySrc, 'PUBLISH_WORKFLOW_YML');
  final mergeCatalogPy = _extractTemplate(pySrc, 'MERGE_CATALOG_PY');
  final masterWorkflowYml = _extractTemplate(pySrc, 'MASTER_CATALOG_WORKFLOW_YML');

  Directory(outBase).createSync(recursive: true);
  final now = DateTime.now().toUtc().toIso8601String();
  final catalogEntries = <Map<String, dynamic>>[];

  for (final spec in _languages) {
    final repoDir = Directory(p.join(outBase, spec.repo));
    if (repoDir.existsSync()) repoDir.deleteSync(recursive: true);
    Directory(p.join(repoDir.path, 'language')).createSync(recursive: true);
    Directory(p.join(repoDir.path, 'scripts')).createSync(recursive: true);
    Directory(p.join(repoDir.path, '.github', 'workflows')).createSync(recursive: true);

    final content = _loadContent(lilonRoot, spec);
    final vocabItems = content['vocab_items'] as List<Map<String, dynamic>>;
    final lessons = content['lessons'] as List;
    final fullRepo = '$_owner/${spec.repo}';

    final manifest = {
      'schema_version': 1,
      'language_id': spec.languageId,
      'language_name': spec.name,
      'native_name': spec.nativeName,
      'iso_code': spec.iso,
      'repository': fullRepo,
      'content_version': '1.0.0',
      'dialects': spec.dialects,
      'policy': {
        'authentic_human_recordings_only': true,
        'no_ai_voice_training': true,
        'minimum_batch_recordings': 20,
        'dialect_isolation_enforced': true,
      },
      'updated_at_utc': now,
    };

    File(p.join(repoDir.path, 'language', 'manifest.json')).writeAsStringSync(_prettyJson(manifest));
    File(p.join(repoDir.path, 'language', 'vocabulary.json')).writeAsStringSync(
      _prettyJson({'language_id': spec.languageId, 'count': vocabItems.length, 'items': vocabItems}),
    );
    File(p.join(repoDir.path, 'language', 'lessons.json')).writeAsStringSync(
      _prettyJson({'language_id': spec.languageId, 'count': lessons.length, 'lessons': lessons}),
    );
    File(p.join(repoDir.path, 'language', 'grammar.json')).writeAsStringSync(
      _prettyJson({'language_id': spec.languageId, 'topics': content['grammar']}),
    );
    File(p.join(repoDir.path, 'language', 'exercises.json')).writeAsStringSync(
      _prettyJson({'language_id': spec.languageId, 'count': (content['exercises'] as List).length, 'exercises': content['exercises']}),
    );
    final pronJsonStr = _prettyJson({
      'schema_version': 1,
      'language_id': spec.languageId,
      'audio_pack_version': '1.0.0',
      'recordings': <dynamic>[],
      'withdrawn_recording_ids': <dynamic>[],
      'updated_at_utc': now,
    });
    File(p.join(repoDir.path, 'language', 'pronunciations.json')).writeAsStringSync(pronJsonStr);
    File(p.join(repoDir.path, 'language', 'contributors.json')).writeAsStringSync(
      _prettyJson({'language_id': spec.languageId, 'contributors': <dynamic>[]}),
    );
    File(p.join(repoDir.path, 'language', 'sources.json')).writeAsStringSync(_prettyJson(content['sources']));
    File(p.join(repoDir.path, 'language', 'licenses.json')).writeAsStringSync(_prettyJson(content['licenses']));

    File(p.join(repoDir.path, 'scripts', 'validate_audio.py')).writeAsStringSync(validateAudioPy);
    File(p.join(repoDir.path, 'scripts', 'build_audio_pack.py')).writeAsStringSync(buildAudioPackPy);
    File(p.join(repoDir.path, 'scripts', 'update_catalog.py')).writeAsStringSync(updateCatalogPy);
    File(p.join(repoDir.path, '.github', 'workflows', 'validate.yml')).writeAsStringSync(validateYml);
    File(p.join(repoDir.path, '.github', 'workflows', 'publish.yml')).writeAsStringSync(publishYml);
    File(p.join(repoDir.path, 'README.md')).writeAsStringSync(
      '# LILON Language Repository — ${spec.name} (${spec.nativeName})\n\n'
      'Part of **LILON — Learn Indigenous Languages of Nepal** ("Speak Your Roots.").\n\n'
      '- **Language ID:** `${spec.languageId}` (ISO `${spec.iso}`)\n'
      '- **Verified vocabulary entries:** `${vocabItems.length}`\n'
      '- **Verified lessons:** `${lessons.length}`\n'
      '- **Master Catalog:** https://github.com/$_owner/lilon-languages\n'
      '- **App Repository:** https://github.com/$_owner/lilon\n\n'
      '## Policy\n'
      '- Authentic human pronunciation recordings published as `COMMUNITY_CONTRIBUTED` after automated technical validation.\n'
      '- Contributed recordings are **never** used for AI voice training or voice cloning.\n'
      '- Published audio packs are distributed via GitHub Releases, keeping Git history lightweight.\n',
    );

    final pronSha = sha256.convert(utf8.encode(pronJsonStr)).toString();
    final dialectStats = spec.dialects.map((d) {
      final did = d['dialect_id']!;
      final vCount = vocabItems.where((i) => i['dialect'] == did).length;
      return {
        'dialect_id': did,
        'name': d['name']!,
        'verified_vocabulary_count': vCount,
        'covered_unique_words': 0,
        'published_recording_count': 0,
        'pronunciation_coverage_percent': 0.0,
      };
    }).toList();

    catalogEntries.add({
      'language_id': spec.languageId,
      'language_name': spec.name,
      'native_name': spec.nativeName,
      'iso_code': spec.iso,
      'repository': fullRepo,
      'available_dialects': dialectStats,
      'latest_content_version': '1.0.0',
      'latest_audio_version': '1.0.0',
      'vocabulary_count': vocabItems.map((e) => e['word_id']).toSet().length,
      'lesson_count': lessons.length,
      'published_recording_count': 0,
      'covered_unique_word_count': 0,
      'pronunciation_coverage_percent': 0.0,
      'download': {
        'pronunciations_manifest_url': 'https://raw.githubusercontent.com/$fullRepo/main/language/pronunciations.json',
        'vocabulary_url': 'https://raw.githubusercontent.com/$fullRepo/main/language/vocabulary.json',
        'latest_release_api_url': 'https://api.github.com/repos/$fullRepo/releases/latest',
      },
      'checksums': {
        'pronunciations_json_sha256': pronSha,
        'audio_pack_zip_sha256': '',
      },
      'updated_at_utc': now,
    });
  }

  // Write master catalog repo: lilon-languages
  final masterDir = Directory(p.join(outBase, 'lilon-languages'));
  if (masterDir.existsSync()) masterDir.deleteSync(recursive: true);
  Directory(p.join(masterDir.path, 'scripts')).createSync(recursive: true);
  Directory(p.join(masterDir.path, '.github', 'workflows')).createSync(recursive: true);

  final catalogDoc = {
    'schema_version': 1,
    'catalog_version': 1,
    'project': 'LILON — Learn Indigenous Languages of Nepal',
    'owner': _owner,
    'updated_at_utc': now,
    'policy': {
      'coverage_metric': 'unique_vocabulary_ids_per_language_and_dialect',
      'no_ai_voice_training': true,
      'publication_status_default': 'COMMUNITY_CONTRIBUTED',
    },
    'languages': catalogEntries,
  };
  File(p.join(masterDir.path, 'catalog.json')).writeAsStringSync(_prettyJson(catalogDoc));
  File(p.join(masterDir.path, 'scripts', 'merge_catalog_update.py')).writeAsStringSync(mergeCatalogPy);
  File(p.join(masterDir.path, '.github', 'workflows', 'update-catalog.yml')).writeAsStringSync(masterWorkflowYml);
  File(p.join(masterDir.path, 'README.md')).writeAsStringSync(
    '# LILON Master Language Catalog (`lilon-languages`)\n\n'
    'Machine-readable registry for all 20 Nepal language repositories in **LILON — Learn Indigenous Languages of Nepal**.\n\n'
    '- Raw catalog endpoint: `https://raw.githubusercontent.com/$_owner/lilon-languages/main/catalog.json`\n'
    '- Automatically updated via GitHub Actions `repository_dispatch` whenever a language repository publishes a validated community audio pack release.\n'
    '- Coverage is calculated strictly by unique vocabulary IDs per language and dialect.\n',
  );

  // Also bundle an offline snapshot copy inside lilon's assets for offline startup fallback!
  File(p.join(lilonRoot, 'assets', 'community_catalog_snapshot.json'))
      .writeAsStringSync(_prettyJson(catalogDoc));

  stdout.writeln('Generated 1 master catalog + ${catalogEntries.length} language repos in $outBase');

  if (push) {
    final listRes = Process.runSync('gh', ['repo', 'list', _owner, '--limit', '100', '--json', 'name']);
    if (listRes.exitCode != 0) {
      stderr.writeln('gh repo list failed: ${listRes.stderr}');
      exit(1);
    }
    final existing = (jsonDecode(listRes.stdout as String) as List)
        .map((e) => (e as Map)['name'] as String)
        .toSet();

    void initAndPush(String dirPath, String repoName, String description) {
      _run(['git', 'init', '-b', 'main'], dirPath);
      _run(['git', 'config', 'user.name', 'Utsav Siwakoti'], dirPath);
      _run(['git', 'config', 'user.email', 'siwakotiutsav@users.noreply.github.com'], dirPath);
      _run(['git', 'add', '-A'], dirPath);
      _run(['git', 'commit', '-m', 'chore: initialize LILON community language repository'], dirPath);
      if (existing.contains(repoName)) {
        stdout.writeln('SKIPPED_EXISTING:$_owner/$repoName');
        return;
      }
      _run([
        'gh',
        'repo',
        'create',
        '$_owner/$repoName',
        '--public',
        '--description',
        description,
        '--source=.',
        '--remote=origin',
        '--push',
      ], dirPath);
      stdout.writeln('CREATED_AND_PUSHED:$_owner/$repoName');
    }

    initAndPush(
      masterDir.path,
      'lilon-languages',
      'LILON Master Language Catalog — Machine-readable index for all 20 Nepal language repositories',
    );
    for (final spec in _languages) {
      initAndPush(
        p.join(outBase, spec.repo),
        spec.repo,
        'LILON Community Language & Pronunciation Repository — ${spec.name} (${spec.iso})',
      );
    }
  }
}
