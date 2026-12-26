import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

const _owner = 'siwakotiutsav';
const _mainRepo = 'siwakotiutsav/lilon';

class _LangMeta {
  final String languageId;
  final String folder;
  final String name;
  final String nativeName;
  final String iso;
  final List<Map<String, String>> dialects;
  final bool hasPlayablePack;
  final String? existingPackDir;
  final String? nepaliAsset;

  const _LangMeta({
    required this.languageId,
    required this.folder,
    required this.name,
    required this.nativeName,
    required this.iso,
    required this.dialects,
    required this.hasPlayablePack,
    this.existingPackDir,
    this.nepaliAsset,
  });
}

const _all20Nepal = <_LangMeta>[
  _LangMeta(
    languageId: 'ne',
    folder: 'nepali',
    name: 'Nepali',
    nativeName: 'नेपाली',
    iso: 'ne',
    dialects: [{'dialect_id': 'ne-NP', 'name': 'Standard Nepali (Kathmandu)'}],
    hasPlayablePack: true,
    nepaliAsset: 'assets/language_packs/ne_np_beginner_v1.json',
  ),
  _LangMeta(
    languageId: 'tamang',
    folder: 'tamang',
    name: 'Tamang',
    nativeName: 'तामाङ',
    iso: 'tdg/taj',
    dialects: [
      {'dialect_id': 'tamang_western', 'name': 'Western Tamang (Sahu, tdg)'},
      {'dialect_id': 'tamang_eastern', 'name': 'Eastern Tamang (taj)'},
    ],
    hasPlayablePack: true,
    existingPackDir: 'tamang',
  ),
  _LangMeta(
    languageId: 'nepal_bhasa',
    folder: 'nepal_bhasa',
    name: 'Nepal Bhasa (Newari)',
    nativeName: 'नेपाल भाषा',
    iso: 'new',
    dialects: [
      {'dialect_id': 'new_kathmandu_patan', 'name': 'Kathmandu–Patan (Yen–Yala)'},
      {'dialect_id': 'new_bhaktapur', 'name': 'Bhaktapur (Khwopa)'},
      {'dialect_id': 'new_dolakha', 'name': 'Dolakha Newar'},
    ],
    hasPlayablePack: true,
    existingPackDir: 'nepal_bhasa',
  ),
  _LangMeta(
    languageId: 'maithili',
    folder: 'maithili',
    name: 'Maithili',
    nativeName: 'मैथिली',
    iso: 'mai',
    dialects: [{'dialect_id': 'mai_nepal_standard', 'name': 'Nepal Maithili (Janakpur)'}],
    hasPlayablePack: true,
    existingPackDir: 'maithili',
  ),
  _LangMeta(
    languageId: 'bhojpuri',
    folder: 'bhojpuri',
    name: 'Bhojpuri',
    nativeName: 'भोजपुरी',
    iso: 'bho',
    dialects: [{'dialect_id': 'bho_nepal', 'name': 'Nepal Bhojpuri'}],
    hasPlayablePack: false,
  ),
  _LangMeta(
    languageId: 'awadhi',
    folder: 'awadhi',
    name: 'Awadhi',
    nativeName: 'अवधी',
    iso: 'awa',
    dialects: [{'dialect_id': 'awa_nepal', 'name': 'Nepal Awadhi'}],
    hasPlayablePack: false,
  ),
  _LangMeta(
    languageId: 'tharu',
    folder: 'tharu',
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
    hasPlayablePack: true,
    existingPackDir: 'tharu',
  ),
  _LangMeta(
    languageId: 'limbu',
    folder: 'limbu',
    name: 'Limbu (Yakthung)',
    nativeName: 'लिम्बु / ᤕᤠᤰᤌᤢᤱ',
    iso: 'lif',
    dialects: [
      {'dialect_id': 'limbu_panthare', 'name': 'Panthare Limbu'},
      {'dialect_id': 'limbu_phedappe', 'name': 'Phedappe Limbu'},
    ],
    hasPlayablePack: false,
  ),
  _LangMeta(
    languageId: 'gurung',
    folder: 'gurung',
    name: 'Gurung (Tamu)',
    nativeName: 'गुरुङ / तमु क्यी',
    iso: 'gvr',
    dialects: [
      {'dialect_id': 'gurung_western', 'name': 'Western Gurung (Kaski/Syangja)'},
      {'dialect_id': 'gurung_eastern', 'name': 'Eastern Gurung (Lamjung/Gorkha)'},
    ],
    hasPlayablePack: false,
  ),
  _LangMeta(
    languageId: 'magar',
    folder: 'magar',
    name: 'Magar',
    nativeName: 'मगर',
    iso: 'mgp/mrd/kjl',
    dialects: [
      {'dialect_id': 'magar_eastern_dhut', 'name': 'Eastern Magar (Dhut, mgp)'},
      {'dialect_id': 'magar_western_dhut', 'name': 'Western Magar (Dhut, mrd)'},
      {'dialect_id': 'magar_kham', 'name': 'Kham Magar (kjl)'},
    ],
    hasPlayablePack: false,
  ),
  _LangMeta(
    languageId: 'sherpa',
    folder: 'sherpa',
    name: 'Sherpa',
    nativeName: 'शेर्पा',
    iso: 'xsr',
    dialects: [{'dialect_id': 'sherpa_solukhumbu', 'name': 'Solukhumbu Sherpa'}],
    hasPlayablePack: false,
  ),
  _LangMeta(
    languageId: 'doteli',
    folder: 'doteli',
    name: 'Doteli',
    nativeName: 'डोटेली',
    iso: 'dty',
    dialects: [{'dialect_id': 'doteli_standard', 'name': 'Standard Doteli'}],
    hasPlayablePack: false,
  ),
  _LangMeta(
    languageId: 'santali',
    folder: 'santali',
    name: 'Santali',
    nativeName: 'सन्ताली / ᱥᱟᱱᱛᱟᱲᱤ',
    iso: 'sat',
    dialects: [{'dialect_id': 'santali_nepal', 'name': 'Nepal Santali'}],
    hasPlayablePack: false,
  ),
  _LangMeta(
    languageId: 'rajbanshi',
    folder: 'rajbanshi',
    name: 'Rajbanshi',
    nativeName: 'राजवंशी',
    iso: 'rjs',
    dialects: [{'dialect_id': 'rajbanshi_nepal', 'name': 'Nepal Rajbanshi'}],
    hasPlayablePack: false,
  ),
  _LangMeta(
    languageId: 'bantawa',
    folder: 'bantawa',
    name: 'Bantawa (Rai)',
    nativeName: 'बान्तवा राई',
    iso: 'bap',
    dialects: [{'dialect_id': 'bantawa_bhojpur', 'name': 'Bhojpur Bantawa'}],
    hasPlayablePack: false,
  ),
  _LangMeta(
    languageId: 'sunuwar',
    folder: 'sunuwar',
    name: 'Sunuwar (Koints)',
    nativeName: 'सुनुवार / कोइँच',
    iso: 'suz',
    dialects: [{'dialect_id': 'sunuwar_koints', 'name': 'Koints Sunuwar'}],
    hasPlayablePack: false,
  ),
  _LangMeta(
    languageId: 'chepang',
    folder: 'chepang',
    name: 'Chepang',
    nativeName: 'चेपाङ',
    iso: 'cdm',
    dialects: [{'dialect_id': 'chepang_central', 'name': 'Central Chepang'}],
    hasPlayablePack: false,
  ),
  _LangMeta(
    languageId: 'dhimal',
    folder: 'dhimal',
    name: 'Dhimal',
    nativeName: 'धिमाल',
    iso: 'dhi',
    dialects: [
      {'dialect_id': 'dhimal_eastern', 'name': 'Eastern Dhimal'},
      {'dialect_id': 'dhimal_western', 'name': 'Western Dhimal'},
    ],
    hasPlayablePack: false,
  ),
  _LangMeta(
    languageId: 'thakali',
    folder: 'thakali',
    name: 'Thakali',
    nativeName: 'थकाली',
    iso: 'ths',
    dialects: [{'dialect_id': 'thakali_thak_khola', 'name': 'Thak Khola Thakali'}],
    hasPlayablePack: false,
  ),
  _LangMeta(
    languageId: 'sanskrit',
    folder: 'sanskrit',
    name: 'Sanskrit',
    nativeName: 'संस्कृतम्',
    iso: 'sa',
    dialects: [{'dialect_id': 'sanskrit_classical', 'name': 'Classical Sanskrit'}],
    hasPlayablePack: false,
  ),
];

String _pretty(Object obj) => '${const JsonEncoder.withIndent('  ').convert(obj)}\n';

void main(List<String> args) {
  final root = Directory.current.path;
  final now = DateTime.now().toUtc().toIso8601String();
  final catalogEntries = <Map<String, dynamic>>[];

  for (final lang in _all20Nepal) {
    final dir = Directory(p.join(root, 'language_packs', lang.folder));
    dir.createSync(recursive: true);

    int vocabCount = 0;
    int lessonCount = 0;

    if (lang.nepaliAsset != null) {
      // Preserve Nepali Foundations data inside language_packs/nepali/ with exact LILON v2 schema & IDs
      final assetFile = File(p.join(root, lang.nepaliAsset!));
      final assetBytes = assetFile.readAsBytesSync();
      final assetSha = sha256.convert(assetBytes).toString();
      final pack = jsonDecode(utf8.decode(assetBytes)) as Map<String, dynamic>;
      final vocab = <Map<String, dynamic>>[];
      final lessons = <Map<String, dynamic>>[];
      final grammar = <dynamic>[];
      final exercises = <dynamic>[];
      for (final sec in (pack['sections'] as List? ?? const [])) {
        for (final unit in ((sec as Map)['units'] as List? ?? const [])) {
          final u = unit as Map<String, dynamic>;
          final unitVocabIds = <String>[];
          for (final v in (u['vocabulary'] as List? ?? const [])) {
            final vm = v as Map<String, dynamic>;
            final wid = vm['id'] as String;
            unitVocabIds.add(wid);
            vocab.add({
              'word_id': wid,
              'language': 'ne',
              'dialect': 'ne-NP',
              'original_word': (vm['es'] ?? vm['spanish'] ?? '').toString(),
              'transliteration': (vm['phonetic'] ?? vm['pronunciation'] ?? '').toString(),
              'english_meaning': (vm['en'] ?? vm['english'] ?? '').toString(),
              'example_sentence': (vm['example_es'] ?? '').toString(),
              'example_translation': (vm['example_en'] ?? '').toString(),
              'source': 'lilon_ne_beginner',
              'license': 'CC-BY-4.0',
            });
          }
          for (final l in (u['lessons'] as List? ?? const [])) {
            final lm = l as Map<String, dynamic>;
            final exList = (lm['exercises'] as List? ?? const []);
            final lessonVids = exList
                .map((e) => (e as Map)['vocab_id'] as String? ?? '')
                .where((id) => id.isNotEmpty)
                .toSet()
                .toList();
            lessons.add({
              'unit_id': u['id'],
              'lesson_id': lm['id'],
              'title': lm['title'],
              'vocabulary_ids': lessonVids.isNotEmpty ? lessonVids : unitVocabIds,
              'exercise_count': exList.length,
            });
            exercises.addAll(exList);
          }
          grammar.addAll((u['guidebook']?['grammar_rules'] as List?) ?? const []);
        }
      }
      vocabCount = vocab.length;
      lessonCount = lessons.length;

      File(p.join(dir.path, 'manifest.json')).writeAsStringSync(_pretty({
        'schema_version': 2,
        'language_id': 'ne',
        'language_name': 'Nepali',
        'native_name': 'नेपाली',
        'iso_code': 'ne',
        'dialect_id': 'ne-NP',
        'dialect_name': 'Standard Nepali (Kathmandu)',
        'playable_lessons': true,
        'verification_status': 'VERIFIED',
        'bundled_pack_asset': lang.nepaliAsset,
        'pack_size_bytes': assetBytes.length,
        'pack_sha256': assetSha,
        'counts': {'vocabulary': vocabCount, 'lessons': lessonCount, 'exercises': exercises.length},
        'capabilities': {
          'language_id': 'ne',
          'dialect': 'ne-NP',
          'text_lessons': true,
          'native_audio_available': false,
          'tts_supported': true,
          'asr_supported': true,
          'pronunciation_scoring': false,
        },
        'updated_at_utc': now,
      }));
      File(p.join(dir.path, 'vocabulary.json')).writeAsStringSync(_pretty({
        'language_id': 'ne',
        'dialect_id': 'ne-NP',
        'entries': vocab,
      }));
      File(p.join(dir.path, 'lessons.json')).writeAsStringSync(_pretty({
        'language_id': 'ne',
        'dialect_id': 'ne-NP',
        'lessons': lessons,
      }));
      File(p.join(dir.path, 'grammar.json')).writeAsStringSync(_pretty({
        'language_id': 'ne',
        'dialect_id': 'ne-NP',
        'topics': grammar,
      }));
      File(p.join(dir.path, 'exercises.json')).writeAsStringSync(_pretty({
        'language_id': 'ne',
        'dialect_id': 'ne-NP',
        'exercises': exercises,
      }));
      File(p.join(dir.path, 'sources.json')).writeAsStringSync(_pretty({
        'language_id': 'ne',
        'dialect_id': 'ne-NP',
        'sources': [
          {
            'source_id': 'lilon_ne_beginner',
            'name': 'LILON Nepali Beginner Foundations',
            'license': 'CC-BY-4.0',
          },
        ],
      }));
      File(p.join(dir.path, 'licenses.json')).writeAsStringSync(_pretty({
        'language_id': 'ne',
        'dialect_id': 'ne-NP',
        'licenses': [
          {'license_id': 'CC-BY-4.0', 'name': 'Creative Commons Attribution 4.0'},
        ],
      }));
    } else if (lang.existingPackDir != null) {
      // Preserve existing verified pack files untouched! Only read counts.
      final rawV = jsonDecode(File(p.join(dir.path, 'vocabulary.json')).readAsStringSync());
      final vList = rawV is Map ? (rawV['vocabulary'] as List? ?? const []) : (rawV as List);
      final rawL = jsonDecode(File(p.join(dir.path, 'lessons.json')).readAsStringSync());
      final lList = rawL is Map ? (rawL['lessons'] as List? ?? const []) : (rawL as List);
      vocabCount = vList.length;
      lessonCount = lList.length;
    } else {
      // Clean placeholder metadata ONLY — zero invented lessons or vocabulary!
      File(p.join(dir.path, 'manifest.json')).writeAsStringSync(_pretty({
        'schema_version': 2,
        'language_id': lang.languageId,
        'language_name': lang.name,
        'native_name': lang.nativeName,
        'iso_code': lang.iso,
        'dialects': lang.dialects,
        'playable_lessons': false,
        'availability': 'coming_soon',
        'counts': {'vocabulary': 0, 'lessons': 0, 'exercises': 0},
        'note': 'Placeholder only — no verified lessons published yet.',
        'updated_at_utc': now,
      }));
      File(p.join(dir.path, 'sources.json')).writeAsStringSync(_pretty({'sources': [], 'note': 'Community linguistic documentation needed.'}));
      File(p.join(dir.path, 'licenses.json')).writeAsStringSync(_pretty({'policy': 'Noncommercial open educational use; no AI voice training.'}));
    }

    // Ensure pronunciations.json exists in every language folder (preserving any existing entries!)
    final pronFile = File(p.join(dir.path, 'pronunciations.json'));
    if (!pronFile.existsSync()) {
      pronFile.writeAsStringSync(_pretty({
        'schema_version': 1,
        'language_id': lang.languageId,
        'audio_pack_version': '1.0.0',
        'recordings': <dynamic>[],
        'withdrawn_recording_ids': <dynamic>[],
        'updated_at_utc': now,
      }));
    }
    final pronSha = sha256.convert(pronFile.readAsBytesSync()).toString();

    catalogEntries.add({
      'language_id': lang.languageId,
      'language_name': lang.name,
      'native_name': lang.nativeName,
      'iso_code': lang.iso,
      'folder': lang.folder,
      'repository': _mainRepo,
      'playable_lessons': lang.hasPlayablePack,
      'availability': lang.hasPlayablePack ? 'available_to_learn' : 'coming_soon',
      'available_dialects': lang.dialects
          .map(
            (d) => {
              'dialect_id': d['dialect_id'],
              'name': d['name'],
              'verified_vocabulary_count':
                  (lang.hasPlayablePack && d == lang.dialects.first) ? vocabCount : 0,
              'covered_unique_words': 0,
              'published_recording_count': 0,
              'pronunciation_coverage_percent': 0.0,
            },
          )
          .toList(),
      'latest_content_version': '1.0.0',
      'latest_audio_version': '1.0.0',
      'vocabulary_count': vocabCount,
      'lesson_count': lessonCount,
      'published_recording_count': 0,
      'covered_unique_word_count': 0,
      'pronunciation_coverage_percent': 0.0,
      'download': {
        'pronunciations_manifest_url':
            'https://raw.githubusercontent.com/$_mainRepo/main/language_packs/${lang.folder}/pronunciations.json',
        'latest_release_api_url':
            'https://api.github.com/repos/$_mainRepo/releases/latest',
      },
      'checksums': {
        'pronunciations_json_sha256': pronSha,
      },
      'updated_at_utc': now,
    });
  }

  final catalog = {
    'schema_version': 2,
    'catalog_version': 2,
    'architecture': 'single_repository',
    'project': 'LILON — Learn Indigenous Languages of Nepal',
    'repository': _mainRepo,
    'updated_at_utc': now,
    'policy': {
      'coverage_metric': 'unique_vocabulary_ids_per_language_and_dialect',
      'no_ai_voice_training': true,
      'publication_status_default': 'COMMUNITY_CONTRIBUTED',
      'contributor_emails_private': true,
    },
    'languages': catalogEntries,
  };

  final catalogJson = _pretty(catalog);
  File(p.join(root, 'language_packs', 'catalog.json')).writeAsStringSync(catalogJson);
  File(p.join(root, 'assets', 'community_catalog_snapshot.json')).writeAsStringSync(catalogJson);

  stdout.writeln('Consolidated all 20 Nepal languages into single repo $_mainRepo/language_packs/ (5 playable Nepal courses + 15 placeholders; plus Spanish A1-C1 prebundled).');

  if (args.contains('--archive-obsolete-repos')) {
    const obsoleteRepos = [
      'lilon-languages',
      'lilon-lang-nepali',
      'lilon-lang-tamang',
      'lilon-lang-nepal-bhasa',
      'lilon-lang-maithili',
      'lilon-lang-bhojpuri',
      'lilon-lang-awadhi',
      'lilon-lang-tharu',
      'lilon-lang-limbu',
      'lilon-lang-gurung',
      'lilon-lang-magar',
      'lilon-lang-sherpa',
      'lilon-lang-doteli',
      'lilon-lang-santali',
      'lilon-lang-rajbanshi',
      'lilon-lang-bantawa',
      'lilon-lang-sunuwar',
      'lilon-lang-chepang',
      'lilon-lang-dhimal',
      'lilon-lang-thakali',
      'lilon-lang-sanskrit',
    ];
    for (final repo in obsoleteRepos) {
      final res = Process.runSync('gh', ['repo', 'archive', '$_owner/$repo', '--yes']);
      if (res.exitCode == 0) {
        stdout.writeln('ARCHIVED:$_owner/$repo');
      } else {
        stderr.writeln('ARCHIVE_NOTICE:$_owner/$repo -> ${res.stderr}');
      }
    }
  }
}
