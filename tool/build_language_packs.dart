import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

/// Reproducible LILON Language Pack Builder
///
/// Builds source-traceable, dialect-pure, license-compliant offline language
/// packs for:
///   1. Tamang (Western Tamang, Sahu variety — ISO: tdg)
///   2. Maithili (Standard Nepal/Mithila Maithili — ISO: mai)
///   3. Tharu (Kathoriya Tharu, Kailali — ISO: tkt)
///   4. Nepal Bhasa / Newari (Kathmandu–Patan Newar — ISO: new)
///
/// Zero fabricated translations, zero synthetic LLM data, zero test-split leakage.
/// Every entry carries its source ID, license, dialect ID, and honest
/// verification status (`SOURCE_CHECKED` / `LINGUIST_REVIEW_REQUIRED`).

class RawVocabEntry {
  final String target; // Script or documented form
  final String transliteration; // Readable romanization / IPA
  final String english;
  final String nepali;
  final String pos;
  final String theme;
  final String exampleTarget;
  final String exampleEn;
  final String sourceId;
  final String sourceRef;
  final String license;
  final String verificationStatus; // SOURCE_CHECKED | LINGUIST_REVIEW_REQUIRED
  final String difficulty; // beginner | elementary

  RawVocabEntry({
    required this.target,
    required this.transliteration,
    required this.english,
    this.nepali = '',
    this.pos = 'noun',
    required this.theme,
    this.exampleTarget = '',
    this.exampleEn = '',
    required this.sourceId,
    required this.sourceRef,
    required this.license,
    this.verificationStatus = 'LINGUIST_REVIEW_REQUIRED',
    this.difficulty = 'beginner',
  });
}

class ThemeSpec {
  final String id;
  final String title;
  final String description;
  final String icon;
  final String color;
  final String overview;
  final List<Map<String, String>> grammarRules;
  final List<String> tips;

  const ThemeSpec({
    required this.id,
    required this.title,
    required this.description,
    required this.icon,
    required this.color,
    required this.overview,
    this.grammarRules = const [],
    this.tips = const [],
  });
}

/// Proper RFC-4180 CSV parser supporting quoted fields and escaped double quotes.
List<List<String>> parseCsv(String content) {
  final rows = <List<String>>[];
  final row = <String>[];
  final field = StringBuffer();
  bool inQuotes = false;

  for (int i = 0; i < content.length; i++) {
    final ch = content[i];
    if (inQuotes) {
      if (ch == '"') {
        if (i + 1 < content.length && content[i + 1] == '"') {
          field.write('"');
          i++;
        } else {
          inQuotes = false;
        }
      } else {
        field.write(ch);
      }
    } else {
      if (ch == '"') {
        inQuotes = true;
      } else if (ch == ',') {
        row.add(field.toString());
        field.clear();
      } else if (ch == '\r') {
        // ignore CR
      } else if (ch == '\n') {
        row.add(field.toString());
        field.clear();
        if (row.any((c) => c.isNotEmpty)) {
          rows.add(List<String>.from(row));
        }
        row.clear();
      } else {
        field.write(ch);
      }
    }
  }
  if (field.isNotEmpty || row.isNotEmpty) {
    row.add(field.toString());
    if (row.any((c) => c.isNotEmpty)) {
      rows.add(row);
    }
  }
  return rows;
}

String cleanEnglishGloss(String raw) {
  var s = raw.trim();
  // Remove leading * from ASJP
  if (s.startsWith('*')) s = s.substring(1).trim();
  // Strip trailing punctuation/period
  s = s.replaceAll(RegExp(r'^\s*[,;:\-]+|\s*[,;:\-]+$'), '').trim();
  // Normalize whitespace
  s = s.replaceAll(RegExp(r'\s+'), ' ');
  if (s.isEmpty) return '';
  return s[0].toUpperCase() + s.substring(1);
}

String normalizeKey(String s) => s
    .toLowerCase()
    .replaceAll(RegExp(r'[^\p{L}\p{N}\s]', unicode: true), '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

bool isSafeDisplayText(String s) {
  if (s.trim().isEmpty) return false;
  if (s.contains('\uFFFD')) return false;
  // Filter out raw control chars
  if (RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]').hasMatch(s)) return false;
  return true;
}

/// Converts CLDF IPA segments (e.g., "m ə c h ə r i" or "bʰ ɐ r i") into
/// clean, learner-friendly romanization while preserving original IPA separately.
String ipaSegmentsToRoman(String segments) {
  if (segments.trim().isEmpty) return '';
  final joined = segments.trim().split(RegExp(r'\s+')).join('');
  return joined
      .replaceAll('tʃʰ', 'chh')
      .replaceAll('tʃ', 'ch')
      .replaceAll('dʒʰ', 'jh')
      .replaceAll('dʒ', 'j')
      .replaceAll('cʰ', 'chh')
      .replaceAll('c', 'ch')
      .replaceAll('ʃ', 'sh')
      .replaceAll('ʂ', 'sh')
      .replaceAll('ŋʰ', 'ngh')
      .replaceAll('ŋ', 'ng')
      .replaceAll('ɲ', 'ny')
      .replaceAll('ɳ', 'n')
      .replaceAll('ʈʰ', 'th')
      .replaceAll('ʈ', 't')
      .replaceAll('ɖʰ', 'dh')
      .replaceAll('ɖ', 'd')
      .replaceAll('ɽʰ', 'rh')
      .replaceAll('ɽ', 'r')
      .replaceAll('ɾ', 'r')
      .replaceAll('ʰ', 'h')
      .replaceAll('ɐ̃', 'ã')
      .replaceAll('ɐ', 'a')
      .replaceAll('ə̃', 'ã')
      .replaceAll('ə', 'a')
      .replaceAll('ɔ', 'o')
      .replaceAll('ɛ', 'e')
      .replaceAll('ɪ', 'i')
      .replaceAll('ʊ', 'u')
      .replaceAll('ː', '')
      .replaceAll('j', 'y')
      .replaceAll('w', 'w')
      .replaceAll('ʔ', "'");
}

/// Clean Wikitext gloss line into plain learner-friendly English.
String cleanWikitextGloss(String raw) {
  var s = raw.trim();
  // Skip template-only redirects / form-of entries
  if (RegExp(
    r'\{\{(inflection of|alternative form of|alternative spelling of|misspelling of|obsolete form of|dated form of|plural of|past of|participle of|ellipsis of|eye dialect|nuqtaless)',
    caseSensitive: false,
  ).hasMatch(s)) {
    return '';
  }
  // Convert {{l|en|word}} or {{m|en|word}} or {{gloss|...}}
  s = s.replaceAllMapped(
    RegExp(r'\{\{(?:l|m|link|mention)\|[^|}]+\|([^|}]+)(?:\|[^}]*)?\}\}'),
    (m) => m.group(1) ?? '',
  );
  s = s.replaceAllMapped(
    RegExp(r'\{\{(?:gloss|q|qualifier|lb|label|tlb)\|([^}]+)\}\}'),
    (m) {
      final inner = m.group(1) ?? '';
      // Remove language code prefix for lb/label
      final parts = inner.split('|').where((p) => !p.contains('=')).toList();
      if (parts.length > 1 && (parts.first.length <= 3)) {
        return '(${parts.skip(1).join(', ')})';
      }
      return '(${parts.join(', ')})';
    },
  );
  // Strip remaining {{...}} templates
  s = s.replaceAll(RegExp(r'\{\{[^}]*\}\}'), '');
  // Convert [[target|display]] -> display, [[word]] -> word
  s = s.replaceAllMapped(
    RegExp(r'\[\[(?:[^|\]]+\|)?([^\]]+)\]\]'),
    (m) => m.group(1) ?? '',
  );
  // Remove bold/italic wikitext quotes and HTML tags/refs
  s = s.replaceAll(RegExp(r'<ref[^>]*>.*?</ref>', dotAll: true), '');
  s = s.replaceAll(RegExp(r'<[^>]+>'), '');
  s = s.replaceAll("'''", '').replaceAll("''", '');
  s = s.replaceAll(RegExp(r'\s+'), ' ').trim();
  // Remove empty parentheses left behind & noisy grammar-only prefixes
  s = s.replaceAll(RegExp(r'\(\s*\)'), '').trim();
  s = s.replaceAll(
    RegExp(r'^\((?:transitive|intransitive|ambitransitive|countable|uncountable)\)\s*',
        caseSensitive: false),
    '',
  );
  // Trim overly long encyclopedic definitions at semicolon if > 65 chars
  if (s.length > 65 && s.contains(';')) {
    s = s.split(';').first.trim();
  }
  if (s.length > 68 && s.contains('. ')) {
    s = s.split('. ').first.trim();
  }
  s = s.replaceAll(RegExp(r'^\s*[,;:\-]+|\s*[,;:\-\.]+$'), '').trim();
  if (s.length < 2 || s.length > 72) return '';
  // Reject meta-entries (letters, unicode names, surnames)
  final lower = s.toLowerCase();
  if (lower.contains('letter of the') ||
      lower.contains('vowel of the') ||
      lower.contains('consonant of the') ||
      lower.contains('character of the') ||
      lower.contains('unicode') ||
      lower.contains('surname') ||
      lower.startsWith('a male given name') ||
      lower.startsWith('a female given name')) {
    return '';
  }
  return cleanEnglishGloss(s);
}

/// Parses English Wiktionary JSON pages for a specific language section
/// (e.g. '==Maithili==' or '==Newar==').
List<RawVocabEntry> parseWiktionaryDump({
  required String jsonPath,
  required String langHeading,
  required String sourceId,
  required String license,
}) {
  final file = File(jsonPath);
  if (!file.existsSync()) return [];
  final pages = jsonDecode(file.readAsStringSync()) as List<dynamic>;
  final entries = <RawVocabEntry>[];

  final validPos = {
    'Noun': 'noun',
    'Verb': 'verb',
    'Adjective': 'adjective',
    'Pronoun': 'pronoun',
    'Numeral': 'number',
    'Number': 'number',
    'Adverb': 'adverb',
    'Interjection': 'expression',
    'Phrase': 'phrase',
    'Postposition': 'postposition',
    'Conjunction': 'conjunction',
    'Determiner': 'determiner',
  };

  for (final raw in pages) {
    final page = raw as Map<String, dynamic>;
    final title = (page['title'] as String? ?? '').trim();
    final wt = page['wikitext'] as String? ?? '';
    if (title.isEmpty || !isSafeDisplayText(title)) continue;
    // Skip single Devanagari vowel/consonant characters unless it's a real word
    if (title.runes.length == 1 &&
        RegExp(r'[\u0900-\u097F]').hasMatch(title) &&
        !wt.contains('===Noun===') &&
        !wt.contains('===Verb===') &&
        !wt.contains('===Pronoun===')) {
      continue;
    }

    final startIdx = wt.indexOf(langHeading);
    if (startIdx < 0) continue;
    final afterHeading = wt.substring(startIdx + langHeading.length);
    // Stop at next top-level ==Language== heading (not ===Subheading===)
    final nextLangMatch = RegExp(r'\n==(?!=)').firstMatch(afterHeading);
    final section = nextLangMatch != null
        ? afterHeading.substring(0, nextLangMatch.start)
        : afterHeading;

    // Extract transliteration tr=... if present
    String translit = '';
    final trMatch = RegExp(r'\btr=([^|}\n]+)').firstMatch(section);
    if (trMatch != null) {
      translit = trMatch.group(1)!.trim();
    } else {
      final ipaMatch = RegExp(r'\{\{IPA\|[^|}]+\|([^|}]+)').firstMatch(section);
      if (ipaMatch != null) {
        translit = ipaMatch.group(1)!.replaceAll('/', '').trim();
      }
    }

    // Parse POS subheadings and first clean # gloss
    final lines = const LineSplitter().convert(section);
    String? currentPos;
    String? bestGloss;
    String? bestPos;

    for (final line in lines) {
      final headingMatch = RegExp(r'^={3,4}\s*([^=]+?)\s*={3,4}$').firstMatch(line);
      if (headingMatch != null) {
        final h = headingMatch.group(1)!.trim();
        currentPos = validPos[h];
        continue;
      }
      if (currentPos != null &&
          line.startsWith('# ') &&
          !line.startsWith('#:') &&
          !line.startsWith('#*') &&
          !line.startsWith('##')) {
        final gloss = cleanWikitextGloss(line.substring(2));
        if (gloss.isNotEmpty) {
          bestGloss = gloss;
          bestPos = currentPos;
          break;
        }
      }
    }

    if (bestGloss == null || bestPos == null) continue;
    // Skip Latin-only titles if Devanagari is expected unless it's clearly a real entry
    final theme = classifyConceptTheme(bestGloss, bestPos);
    entries.add(
      RawVocabEntry(
        target: title,
        transliteration: translit,
        english: bestGloss,
        pos: bestPos,
        theme: theme,
        sourceId: sourceId,
        sourceRef: 'https://en.wiktionary.org/wiki/${Uri.encodeComponent(title)}',
        license: license,
        verificationStatus: 'LINGUIST_REVIEW_REQUIRED',
      ),
    );
  }
  return entries;
}

/// Maps Hale (1973) numeric section prefixes or English concept keywords into
/// clean pedagogical themes matching LILON's learning progression.
String classifyHaleTheme(String haleNumber, String englishGloss) {
  final pref = haleNumber.split('.').first.trim();
  final lower = englishGloss.toLowerCase();

  // Check explicit greetings / numbers / colors / family / food first
  if (RegExp(r'\b(one|two|three|four|five|six|seven|eight|nine|ten|twenty|hundred|thousand|zero|first|second|half|count|many|few|all)\b')
      .hasMatch(lower)) {
    return 'numbers';
  }
  if (RegExp(r'\b(red|blue|green|yellow|white|black|brown|grey|gray|color|colour|bright|dark)\b')
      .hasMatch(lower)) {
    return 'colors_descriptions';
  }
  if (RegExp(r'\b(mother|father|brother|sister|son|daughter|husband|wife|child|baby|grandfather|grandmother|uncle|aunt|friend|family|relative|guest|neighbor|parent|bride|groom)\b')
      .hasMatch(lower)) {
    return 'family';
  }
  if (RegExp(r'\b(water|food|rice|milk|meat|salt|bread|tea|eat|drink|cook|boil|fruit|vegetable|flour|oil|sugar|honey|hungry|thirsty|sweet|sour|bitter|spicy|egg|corn|wheat|barley|potato|garlic|onion|ginger)\b')
      .hasMatch(lower)) {
    return 'food_drink';
  }
  if (RegExp(r'\b(day|night|morning|evening|today|tomorrow|yesterday|year|month|week|time|now|then|soon|late|early|always|never|sun|moon|star|hour)\b')
      .hasMatch(lower)) {
    return 'time_nature';
  }

  switch (pref) {
    case '1':
      if (RegExp(r'\b(i|thou|you|he|she|we|they|this|that|who|what|where|when|how|why|not|yes|no|name|person|man|woman)\b')
          .hasMatch(lower)) {
        return 'basics_pronouns';
      }
      return 'nature_world';
    case '02a':
      return 'body_health';
    case '02b1':
      return 'movement_travel';
    case '02b2':
      return 'daily_actions';
    case '03a':
    case '03b':
      return 'animals_nature';
    case '06a':
      return 'places_home';
    case '9':
      return 'numbers';
    case '10a':
      return 'emotions_social';
    case '10b1':
      return 'communication';
    case '10b2':
      return 'learning_thinking';
    case '11b1':
      return 'culture_arts';
    case '11b2':
      return 'shopping_markets';
    case '11b3':
      return 'daily_actions';
    case '12a':
      return 'people_qualities';
    case '12b':
      return 'colors_descriptions';
    case '12c':
      return 'places_directions';
    default:
      return classifyConceptTheme(englishGloss, 'noun');
  }
}

String classifyConceptTheme(String englishGloss, String pos) {
  final lower = englishGloss.toLowerCase();
  if (RegExp(r'\b(hello|namaste|namaskar|pranam|thank|sorry|welcome|goodbye|congratulation|please|fine|well|greeting|yes|no)\b')
      .hasMatch(lower)) {
    return 'greetings_basics';
  }
  if (RegExp(r'\b(i|me|my|you|your|he|she|it|we|our|they|their|this|that|who|what|where|when|why|how|which|name)\b')
      .hasMatch(lower)) {
    return 'basics_pronouns';
  }
  if (RegExp(r'\b(mother|father|mom|dad|brother|sister|son|daughter|wife|husband|child|boy|girl|man|woman|person|friend|king|queen|teacher|student|grandfather|grandmother|uncle|aunt|family)\b')
      .hasMatch(lower)) {
    return 'family';
  }
  if (RegExp(r'\b(one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|twenty|thirty|fifty|hundred|thousand|zero|number|first|second|all|many|some|few)\b')
      .hasMatch(lower)) {
    return 'numbers';
  }
  if (RegExp(r'\b(red|blue|green|yellow|white|black|brown|orange|pink|purple|big|small|large|little|long|short|tall|wide|narrow|good|bad|new|old|hot|cold|warm|cool|heavy|light|hard|soft|clean|dirty|fast|slow|beautiful|sweet)\b')
      .hasMatch(lower)) {
    return 'colors_descriptions';
  }
  if (RegExp(r'\b(water|food|rice|bread|milk|tea|meat|fish|fruit|salt|sugar|butter|oil|egg|potato|onion|garlic|mango|banana|apple|eat|drink|cook|meal|hungry|thirsty)\b')
      .hasMatch(lower)) {
    return 'food_drink';
  }
  if (RegExp(r'\b(head|hair|eye|ear|nose|mouth|tooth|teeth|tongue|lip|neck|hand|arm|finger|foot|leg|knee|heart|blood|bone|skin|belly|stomach|back|body|face|sick|pain|medicine|health)\b')
      .hasMatch(lower)) {
    return 'body_health';
  }
  if (RegExp(r'\b(dog|cat|cow|goat|sheep|bird|chicken|rooster|hen|duck|snake|tiger|elephant|horse|monkey|mouse|rat|ant|bee|fly|louse|horn|tail|feather|wing|claw|animal)\b')
      .hasMatch(lower)) {
    return 'animals_nature';
  }
  if (RegExp(r'\b(sun|moon|star|sky|cloud|rain|wind|snow|ice|fire|smoke|ash|water|river|lake|sea|mountain|hill|forest|tree|leaf|root|flower|grass|seed|earth|soil|sand|stone|rock|gold|silver|iron)\b')
      .hasMatch(lower)) {
    return 'nature_world';
  }
  if (RegExp(r'\b(house|home|room|door|window|wall|roof|floor|bed|table|chair|pot|plate|knife|cloth|clothes|shirt|shoe|book|paper|pen|money|market|shop|village|city|town|road|path|bridge|temple|school|far|near|here|there|north|south|east|west|up|down|inside|outside)\b')
      .hasMatch(lower)) {
    return 'places_home';
  }
  if (RegExp(r'\b(day|night|morning|evening|afternoon|today|tomorrow|yesterday|week|month|year|time|now|then|sun|season|winter|summer)\b')
      .hasMatch(lower)) {
    return 'time_nature';
  }
  if (pos == 'verb') {
    if (RegExp(r'\b(go|come|walk|run|fly|swim|enter|leave|arrive|return|fall|jump|climb|follow|carry|bring)\b')
        .hasMatch(lower)) {
      return 'movement_travel';
    }
    if (RegExp(r'\b(say|speak|talk|tell|ask|answer|call|sing|read|write|know|think|learn|understand|hear|listen|see|look)\b')
        .hasMatch(lower)) {
      return 'communication';
    }
    return 'daily_actions';
  }
  return 'everyday_objects';
}

/// Loads CLDF `parameters.csv` and `forms.csv`, returning entries for a single
/// strictly-identified `Language_ID` plus optional Nepali glosses from a
/// reference Nepali `Language_ID` in the same CLDF dataset.
List<RawVocabEntry> loadCldfLanguage({
  required String parametersCsvPath,
  required String formsCsvPath,
  required String targetLangId,
  String? nepaliRefLangId,
  required String sourceId,
  required String sourceUrl,
  required String license,
  bool isHale = false,
  bool isAsjp = false,
  Map<String, String>? externalNepaliByConcepticon,
}) {
  final paramRows = parseCsv(File(parametersCsvPath).readAsStringSync());
  if (paramRows.isEmpty) return [];
  final pHdr = paramRows.first;
  final pIdIdx = pHdr.indexOf('ID');
  final pNameIdx = pHdr.indexOf('Name');
  final pNumIdx = pHdr.indexOf('Number');

  final paramName = <String, String>{};
  final paramNumber = <String, String>{};
  final paramConcepticon = <String, String>{};
  final pConceptIdx = pHdr.indexOf('Concepticon_ID');
  for (final r in paramRows.skip(1)) {
    if (r.length <= pNameIdx) continue;
    final id = r[pIdIdx].trim();
    paramName[id] = cleanEnglishGloss(r[pNameIdx]);
    if (pNumIdx >= 0 && pNumIdx < r.length) {
      paramNumber[id] = r[pNumIdx].trim();
    }
    if (pConceptIdx >= 0 && pConceptIdx < r.length) {
      paramConcepticon[id] = r[pConceptIdx].trim();
    }
  }

  final formRows = parseCsv(File(formsCsvPath).readAsStringSync());
  if (formRows.isEmpty) return [];
  final fHdr = formRows.first;
  final fLangIdx = fHdr.indexOf('Language_ID');
  final fParamIdx = fHdr.indexOf('Parameter_ID');
  final fValIdx = fHdr.indexOf('Value');
  final fFormIdx = fHdr.indexOf('Form');
  final fSegIdx = fHdr.indexOf('Segments');
  final fCommentIdx = fHdr.indexOf('Comment');

  // Optional Nepali reference glosses by Parameter_ID
  final nepaliByParam = <String, String>{};
  if (nepaliRefLangId != null) {
    for (final r in formRows.skip(1)) {
      if (r.length <= fFormIdx) continue;
      if (r[fLangIdx].trim() != nepaliRefLangId) continue;
      final pid = r[fParamIdx].trim();
      final val = r[fFormIdx].trim().isNotEmpty ? r[fFormIdx].trim() : r[fValIdx].trim();
      if (val.isNotEmpty && !nepaliByParam.containsKey(pid)) {
        nepaliByParam[pid] = val
            .replaceAll('_', ' ')
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();
      }
    }
  }

  final entries = <RawVocabEntry>[];
  final seenParams = <String>{};

  for (final r in formRows.skip(1)) {
    if (r.length <= fFormIdx) continue;
    if (r[fLangIdx].trim() != targetLangId) continue;

    final pid = r[fParamIdx].trim();
    // Keep primary form per concept to avoid ambiguous duplicate meanings in quizzes
    if (!seenParams.add(pid)) continue;

    final eng = paramName[pid] ?? '';
    if (eng.isEmpty || !isSafeDisplayText(eng)) continue;
    // Skip grammatical metalabels or taboo/unsuitable learner entries
    final engLow = eng.toLowerCase();
    if (engLow.contains('defecate') ||
        engLow.contains('urinate') ||
        engLow.contains('spit') ||
        engLow.contains('benefactive') ||
        engLow.contains('causative') ||
        engLow.contains('louse') ||
        engLow.contains('snot') ||
        engLow.contains('vomit') ||
        engLow.contains('mucus') ||
        engLow.contains('breasts') ||
        engLow.contains('genital')) {
      continue;
    }

    final rawForm = r[fFormIdx].trim().isNotEmpty ? r[fFormIdx].trim() : r[fValIdx].trim();
    final segs = (fSegIdx >= 0 && fSegIdx < r.length) ? r[fSegIdx].trim() : '';
    final comment = (fCommentIdx >= 0 && fCommentIdx < r.length) ? r[fCommentIdx].trim() : '';

    String displayTarget;
    String phonetic;
    if (isAsjp) {
      displayTarget = ipaSegmentsToRoman(segs)
          .replaceAll('+', ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      phonetic = segs.replaceAll(' + ', ' ').replaceAll(' ', '');
    } else {
      displayTarget = rawForm
          .replaceAll('_', ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      phonetic = segs.isNotEmpty
          ? segs.replaceAll(' + ', ' ').replaceAll(' ', '')
          : displayTarget;
    }

    if (displayTarget.isEmpty ||
        displayTarget == '?' ||
        displayTarget == '-' ||
        !isSafeDisplayText(displayTarget)) {
      continue;
    }
    // Clean stray hyphen affixes only if entire word is clean
    if (displayTarget.startsWith('-') && displayTarget.length <= 2) continue;

    // Infer POS cleanly
    String pos = 'noun';
    if (engLow.startsWith('to ') ||
        RegExp(r'^(eat|drink|go|come|walk|run|see|hear|know|sleep|sit|stand|give|say|speak|talk|tell|read|write|learn|buy|sell|pay|sing|dance|play|bring|pull|enter|bite|fly|swim|die|kill|lie)$')
            .hasMatch(engLow)) {
      pos = 'verb';
    } else if (RegExp(r'^(one|two|three|four|five|six|seven|eight|nine|ten|twenty|hundred|thousand)$')
        .hasMatch(engLow)) {
      pos = 'number';
    } else if (RegExp(r'^(i|thou|you|we|he|she|they|this|that|who|what)$')
        .hasMatch(engLow)) {
      pos = 'pronoun';
    } else if (RegExp(r'^(big|small|long|short|red|green|yellow|white|black|warm|cold|new|good|young|aged|strong|weak|heavy|light|hard|soft|far|near|broad|narrow|high)$')
        .hasMatch(engLow)) {
      pos = 'adjective';
    }

    final theme = isHale
        ? classifyHaleTheme(paramNumber[pid] ?? '', eng)
        : classifyConceptTheme(eng, pos);

    entries.add(
      RawVocabEntry(
        target: displayTarget,
        transliteration: phonetic,
        english: eng,
        nepali: nepaliByParam[pid] ??
            (externalNepaliByConcepticon?[paramConcepticon[pid] ?? ''] ?? ''),
        pos: pos,
        theme: theme,
        exampleTarget: '',
        exampleEn: comment.isNotEmpty && comment.length <= 60 ? comment : '',
        sourceId: sourceId,
        sourceRef: '$sourceUrl ($targetLangId / $pid)',
        license: license,
        verificationStatus: 'LINGUIST_REVIEW_REQUIRED',
      ),
    );
  }
  return entries;
}

/// Deterministic seeded PRNG for reproducible distractor selection and shuffling.
class SeededRng {
  int _state;
  SeededRng(int seed) : _state = seed & 0x7fffffff;

  int nextInt(int max) {
    if (max <= 1) return 0;
    _state = (_state * 1103515245 + 12345) & 0x7fffffff;
    return _state % max;
  }

  void shuffle<T>(List<T> list) {
    for (int i = list.length - 1; i > 0; i--) {
      final j = nextInt(i + 1);
      final tmp = list[i];
      list[i] = list[j];
      list[j] = tmp;
    }
  }
}

/// Builds a complete LILON language pack AND the GitHub source-controlled
/// database files (`manifest.json`, `vocabulary.json`, `grammar.json`,
/// `lessons.json`, `exercises.json`, `sources.json`, `licenses.json`).
Map<String, dynamic> buildCoursePackage({
  required String repoRoot,
  required String folderName,
  required String assetFileName,
  required String languageId,
  required String languageName,
  required String nativeName,
  required String isoCode,
  required String dialectId,
  required String dialectName,
  required String dialectRegion,
  required String writingSystem,
  required String transliterationRules,
  required String packVersion,
  required String courseLevelLabel,
  required String verificationStatus,
  required String attributionSummary,
  required List<Map<String, dynamic>> sourcesMeta,
  required List<Map<String, dynamic>> licensesMeta,
  required List<RawVocabEntry> rawEntries,
  required Map<String, ThemeSpec> themeCatalog,
  required List<String> themeOrder,
  required List<Map<String, String>> languageGrammarNotes,
  int maxLessonsPerUnit = 5,
  int wordsPerLesson = 5,
}) {
  // 1. Strict deduplication by normalized target AND normalized English gloss
  //    so no two vocabulary items in the same course collide as ambiguous answers!
  final deduped = <RawVocabEntry>[];
  final seenTargetKeys = <String>{};
  final seenEngKeys = <String>{};

  for (final e in rawEntries) {
    final tk = normalizeKey(e.target);
    final ek = normalizeKey(e.english);
    if (tk.isEmpty || ek.isEmpty) continue;
    if (!seenTargetKeys.add(tk)) continue;
    if (!seenEngKeys.add(ek)) continue;
    deduped.add(e);
  }

  // Group into themes
  final byTheme = <String, List<RawVocabEntry>>{};
  for (final e in deduped) {
    final t = themeCatalog.containsKey(e.theme) ? e.theme : themeOrder.last;
    byTheme.putIfAbsent(t, () => []).add(e);
  }

  // Merge tiny themes (< 4 entries) into a general vocabulary theme so every
  // unit has at least 4 distinct words (required for 4-pair matching & 4-option MCQ!)
  final fallbackTheme = themeOrder.contains('everyday_objects')
      ? 'everyday_objects'
      : themeOrder.first;
  for (final t in List<String>.from(byTheme.keys)) {
    if (t != fallbackTheme && (byTheme[t]?.length ?? 0) < 4) {
      byTheme.putIfAbsent(fallbackTheme, () => []).addAll(byTheme.remove(t)!);
    }
  }

  final rng = SeededRng(languageId.codeUnits.fold(42, (a, b) => a * 31 + b));
  final allVocabRecords = <Map<String, dynamic>>[];
  final allLessonRecords = <Map<String, dynamic>>[];
  final allExerciseRecords = <Map<String, dynamic>>[];
  final allGrammarRecords = <Map<String, dynamic>>[];
  final packUnits = <Map<String, dynamic>>[];

  int vocabCounter = 0;
  int unitOrder = 0;

  // Build lookup pool for safe distractors (strictly distinct target & English!)
  final globalPool = deduped;

  List<RawVocabEntry> pickDistractors(
    RawVocabEntry correct,
    List<RawVocabEntry> localPool,
    int count,
  ) {
    final cTarget = normalizeKey(correct.target);
    final cEng = normalizeKey(correct.english);
    final chosen = <RawVocabEntry>[];
    final usedTargets = {cTarget};
    final usedEngs = {cEng};

    void tryAddFrom(List<RawVocabEntry> pool) {
      final copy = List<RawVocabEntry>.from(pool);
      rng.shuffle(copy);
      for (final cand in copy) {
        if (chosen.length >= count) break;
        final tk = normalizeKey(cand.target);
        final ek = normalizeKey(cand.english);
        if (tk.isEmpty || ek.isEmpty) continue;
        if (usedTargets.contains(tk) || usedEngs.contains(ek)) continue;
        usedTargets.add(tk);
        usedEngs.add(ek);
        chosen.add(cand);
      }
    }

    // Prefer same-POS / same-unit distractors first for better pedagogy
    tryAddFrom(localPool.where((e) => e.pos == correct.pos).toList());
    if (chosen.length < count) tryAddFrom(localPool);
    if (chosen.length < count) {
      tryAddFrom(globalPool.where((e) => e.pos == correct.pos).toList());
    }
    if (chosen.length < count) tryAddFrom(globalPool);
    return chosen;
  }

  for (final themeId in themeOrder) {
    final items = byTheme[themeId];
    if (items == null || items.length < 4) continue;

    // Cap per unit to maxLessonsPerUnit * wordsPerLesson so units stay balanced
    final maxForUnit = maxLessonsPerUnit * wordsPerLesson;
    final unitItems =
        items.length > maxForUnit ? items.sublist(0, maxForUnit) : items;

    unitOrder++;
    final unitId = '${languageId}_u$unitOrder';
    final spec = themeCatalog[themeId]!;

    // Assign stable IDs to each vocab item in this unit
    final unitVocabJson = <Map<String, dynamic>>[];
    final entryIds = <RawVocabEntry, String>{};

    for (final e in unitItems) {
      vocabCounter++;
      final vid = '${languageId}_v$vocabCounter';
      entryIds[e] = vid;

      final englishDisplay = e.nepali.isNotEmpty
          ? '${e.english} (नेपाली: ${e.nepali})'
          : e.english;

      // App-compatible curriculum VocabItem JSON
      unitVocabJson.add({
        'id': vid,
        'es': e.target,
        'en': e.english,
        'ne': e.nepali,
        'phonetic': e.transliteration,
        'pos': e.pos,
        'example_es': e.exampleTarget,
        'example_en': e.exampleEn,
        'source': e.sourceId,
        'verification_status': e.verificationStatus,
      });

      // Full structured database vocabulary record
      allVocabRecords.add({
        'word_id': vid,
        'unit_id': unitId,
        'language_id': languageId,
        'dialect_id': dialectId,
        'original_word': e.target,
        'transliteration': e.transliteration,
        'english_meaning': e.english,
        'nepali_meaning': e.nepali,
        'english_display': englishDisplay,
        'part_of_speech': e.pos,
        'example_sentence': e.exampleTarget,
        'example_translation': e.exampleEn,
        'difficulty': e.difficulty,
        'source': e.sourceId,
        'source_reference': e.sourceRef,
        'license': e.license,
        'verification_status': e.verificationStatus,
      });
    }

    // Build Guidebook grammar rules for this unit
    final unitGrammarRules = <Map<String, dynamic>>[
      ...spec.grammarRules.map((g) => {
            'title': g['title']!,
            'explanation': g['explanation']!,
            'example_es': g['example_es'] ?? unitItems.first.target,
            'example_en': g['example_en'] ?? unitItems.first.english,
          }),
      if (spec.grammarRules.isEmpty)
        {
          'title': '${spec.title} in $dialectName',
          'explanation': spec.overview,
          'example_es': unitItems.first.target,
          'example_en': unitItems.first.english,
        },
    ];

    for (final gr in unitGrammarRules) {
      allGrammarRecords.add({
        'grammar_id': '${unitId}_g${allGrammarRecords.length + 1}',
        'unit_id': unitId,
        'language_id': languageId,
        'dialect_id': dialectId,
        'topic': gr['title'],
        'explanation': gr['explanation'],
        'examples': [
          {'target': gr['example_es'], 'english': gr['example_en']},
        ],
        'exceptions': 'Dialectal and orthographic variations may occur across communities.',
        'source': sourcesMeta.first['source_id'],
        'verification_status': verificationStatus,
      });
    }

    // Chunk unit vocabulary into lessons of 4–5 distinct words each
    final unitLessonsJson = <Map<String, dynamic>>[];
    int lessonOrder = 0;
    int offset = 0;

    while (offset < unitItems.length && lessonOrder < maxLessonsPerUnit) {
      int end = (offset + wordsPerLesson).clamp(0, unitItems.length);
      // Avoid leaving a trailing 1–3 word remainder: fold it into current lesson if <= 6, or pad from unit start
      if (unitItems.length - end > 0 && unitItems.length - end < 4) {
        if (unitItems.length - offset <= 6) {
          end = unitItems.length;
        }
      }
      var chunk = unitItems.sublist(offset, end);
      offset = end;

      // Ensure at least 4 distinct items for match_pairs
      if (chunk.length < 4) {
        final padded = List<RawVocabEntry>.from(chunk);
        for (final extra in unitItems) {
          if (padded.length >= 4) break;
          if (!padded.contains(extra)) padded.add(extra);
        }
        chunk = padded;
      }

      lessonOrder++;
      final lessonId = '${unitId}_l$lessonOrder';
      final exercises = <Map<String, dynamic>>[];
      int exCounter = 0;

      // Exercise 1 & 2: Multiple Choice (Target -> English) for first 2 words
      for (int i = 0; i < 2 && i < chunk.length; i++) {
        final item = chunk[i];
        final dists = pickDistractors(item, unitItems, 3);
        if (dists.length < 3) continue;
        final options = [
          item.english,
          ...dists.map((d) => d.english),
        ];
        rng.shuffle(options);
        final correctIdx = options.indexOf(item.english);
        exCounter++;
        final promptStr = item.transliteration.isNotEmpty &&
                item.transliteration != item.target
            ? '${item.target} (${item.transliteration})'
            : item.target;
        final nepNote = item.nepali.isNotEmpty ? ' • Nepali: ${item.nepali}' : '';
        exercises.add({
          'id': '${lessonId}_e$exCounter',
          'type': 'multiple_choice',
          'vocab_id': entryIds[item]!,
          'prompt': promptStr,
          'prompt_lang': 'es',
          'options': options,
          'correct_index': correctIdx,
          'explanation':
              '${item.target} means "${item.english}" in $dialectName$nepNote. (Source: ${item.sourceId})',
        });
      }

      // Exercise 3: Match Pairs (4 distinct real pairs from this lesson)
      final pairItems = chunk.take(4).toList();
      if (pairItems.length == 4) {
        exCounter++;
        exercises.add({
          'id': '${lessonId}_e$exCounter',
          'type': 'match_pairs',
          'vocab_id': entryIds[pairItems.first]!,
          'prompt': 'Match the $dialectName words with their meanings',
          'pairs': pairItems
              .map((p) => {
                    'es': p.target,
                    'en': p.english,
                  })
              .toList(),
          'explanation':
              'Matched 4 attested $dialectName words from ${spec.title}.',
        });
      }

      // Exercise 4: Reverse Multiple Choice (English -> Target) for word 3
      if (chunk.length >= 3) {
        final item = chunk[2];
        final dists = pickDistractors(item, unitItems, 3);
        if (dists.length == 3) {
          final options = [
            item.target,
            ...dists.map((d) => d.target),
          ];
          rng.shuffle(options);
          final correctIdx = options.indexOf(item.target);
          exCounter++;
          final nepNote =
              item.nepali.isNotEmpty ? ' (Nepali: ${item.nepali})' : '';
          exercises.add({
            'id': '${lessonId}_e$exCounter',
            'type': 'multiple_choice',
            'vocab_id': entryIds[item]!,
            'prompt': 'Choose the $dialectName word for "${item.english}"$nepNote',
            'prompt_lang': 'en',
            'options': options,
            'correct_index': correctIdx,
            'explanation':
                '"${item.english}" is "${item.target}"${item.transliteration.isNotEmpty && item.transliteration != item.target ? ' (${item.transliteration})' : ''} in $dialectName.',
          });
        }
      }

      // Exercise 5: Word Bank (if a multi-word attested phrase exists in chunk)
      // OR Fill-in-the-blank / Meaning check for word 4
      final multiWordItem = chunk.where((e) {
        final tokens = e.target
            .replaceAll(RegExp(r'[।?!.,;:]'), '')
            .trim()
            .split(RegExp(r'\s+'))
            .where((t) => t.isNotEmpty)
            .toList();
        return tokens.length >= 2 && tokens.length <= 7;
      }).toList();

      if (multiWordItem.isNotEmpty) {
        final mw = multiWordItem.first;
        final targetTokens = mw.target
            .replaceAll(RegExp(r'[।?!.,;:]'), '')
            .trim()
            .split(RegExp(r'\s+'))
            .where((t) => t.isNotEmpty)
            .toList();
        final distEntries = pickDistractors(mw, unitItems, 3);
        final distractorTokens = <String>[];
        final lowerUsed = targetTokens.map((t) => t.toLowerCase()).toSet();
        for (final d in distEntries) {
          final firstTok = d.target
              .replaceAll(RegExp(r'[।?!.,;:]'), '')
              .trim()
              .split(RegExp(r'\s+'))
              .first;
          if (firstTok.isNotEmpty && lowerUsed.add(firstTok.toLowerCase())) {
            distractorTokens.add(firstTok);
          }
        }
        final bank = [...targetTokens, ...distractorTokens];
        rng.shuffle(bank);
        exCounter++;
        exercises.add({
          'id': '${lessonId}_e$exCounter',
          'type': 'word_bank',
          'vocab_id': entryIds[mw]!,
          'prompt': mw.english,
          'prompt_lang': 'en',
          'answer': targetTokens.join(' '),
          'word_bank': bank,
          'explanation':
              '${mw.target} = "${mw.english}" (Source: ${mw.sourceId}).',
        });
      } else if (chunk.length >= 4) {
        final item = chunk[3];
        final dists = pickDistractors(item, unitItems, 3);
        if (dists.length == 3) {
          final options = [
            item.target,
            ...dists.map((d) => d.target),
          ];
          rng.shuffle(options);
          exCounter++;
          exercises.add({
            'id': '${lessonId}_e$exCounter',
            'type': 'fill_blank',
            'vocab_id': entryIds[item]!,
            'before': '$dialectName: ',
            'after': '',
            'translation':
                '${item.english}${item.nepali.isNotEmpty ? ' • नेपाली: ${item.nepali}' : ''}',
            'answer': item.target,
            'options': options,
            'explanation':
                '${item.target} means "${item.english}" in $dialectName.',
          });
        }
      }

      // Exercise 6: Review Multiple Choice for word 5 (if present) or word 4 (Target -> En)
      final reviewItem = chunk.length >= 5 ? chunk[4] : chunk.last;
      final revDists = pickDistractors(reviewItem, unitItems, 3);
      if (revDists.length == 3) {
        final options = [
          reviewItem.english,
          ...revDists.map((d) => d.english),
        ];
        rng.shuffle(options);
        final correctIdx = options.indexOf(reviewItem.english);
        exCounter++;
        exercises.add({
          'id': '${lessonId}_e$exCounter',
          'type': 'multiple_choice',
          'vocab_id': entryIds[reviewItem]!,
          'prompt': reviewItem.transliteration.isNotEmpty &&
                  reviewItem.transliteration != reviewItem.target
              ? '${reviewItem.target} (${reviewItem.transliteration})'
              : reviewItem.target,
          'prompt_lang': 'es',
          'options': options,
          'correct_index': correctIdx,
          'explanation':
              '${reviewItem.target} means "${reviewItem.english}" (Source: ${reviewItem.sourceId}).',
        });
      }

      final lessonTitle = '${spec.title} $lessonOrder';
      final previewWords = chunk.take(3).map((e) => e.english).join(', ');
      final lessonObj = {
        'id': lessonId,
        'order': lessonOrder,
        'title': lessonTitle,
        'subtitle': previewWords,
        'xp': 20,
        'exercises': exercises,
      };
      unitLessonsJson.add(lessonObj);

      allLessonRecords.add({
        'unit_id': unitId,
        'lesson_id': lessonId,
        'order': lessonOrder,
        'lesson_title': lessonTitle,
        'learning_objectives': [
          'Recognize and match ${chunk.length} attested $dialectName words ($previewWords)',
        ],
        'vocabulary_ids': chunk.map((c) => entryIds[c]!).toList(),
        'grammar_concepts': unitGrammarRules.map((g) => g['title']).toList(),
        'exercise_ids': exercises.map((ex) => ex['id']).toList(),
        'source_ids': chunk.map((c) => c.sourceId).toSet().toList(),
        'verification_status': verificationStatus,
      });

      for (final ex in exercises) {
        allExerciseRecords.add({
          ...ex,
          'unit_id': unitId,
          'lesson_id': lessonId,
        });
      }
    }

    packUnits.add({
      'id': unitId,
      'order': unitOrder,
      'title': spec.title,
      'description': spec.description,
      'color': spec.color,
      'icon': spec.icon,
      'guidebook': {
        'overview': spec.overview,
        'grammar_rules': unitGrammarRules,
        'conjugation_tables': const [],
        'key_phrases': unitItems
            .take(4)
            .map((e) => {
                  'es': e.target,
                  'en': e.english,
                  'note': e.nepali.isNotEmpty
                      ? 'Nepali: ${e.nepali} • Source: ${e.sourceId}'
                      : 'Source: ${e.sourceId}',
                })
            .toList(),
        'tips': [
          ...spec.tips,
          'All entries in this unit are documented specifically for $dialectName ($isoCode) and await native-speaker community review.',
        ],
      },
      'vocabulary': unitVocabJson,
      'lessons': unitLessonsJson,
    });
  }

  // Add top-level language grammar notes to grammar.json
  for (final g in languageGrammarNotes) {
    allGrammarRecords.insert(0, {
      'grammar_id': '${languageId}_core_g${allGrammarRecords.length + 1}',
      'unit_id': packUnits.isNotEmpty ? packUnits.first['id'] : '${languageId}_u1',
      'language_id': languageId,
      'dialect_id': dialectId,
      'topic': g['title'],
      'explanation': g['explanation'],
      'examples': [
        if ((g['example_es'] ?? '').isNotEmpty)
          {'target': g['example_es'], 'english': g['example_en'] ?? ''},
      ],
      'exceptions': g['exceptions'] ?? '',
      'source': g['source'] ?? sourcesMeta.first['source_id'],
      'verification_status': verificationStatus,
    });
  }

  // Split units into clean sections (up to 6 units per section for smooth UX)
  final sections = <Map<String, dynamic>>[];
  const sectionColors = ['#10B981', '#0EA5E9', '#8B5CF6', '#F59E0B'];
  for (int i = 0; i < packUnits.length; i += 6) {
    final secNum = (i ~/ 6) + 1;
    final subUnits = packUnits.sublist(i, (i + 6).clamp(0, packUnits.length));
    sections.add({
      'id': '${languageId}_sec_$secNum',
      'code': 'S$secNum',
      'title': secNum == 1
          ? 'Section 1: $dialectName Foundations'
          : 'Section $secNum: Expanding $dialectName',
      'subtitle':
          'Units ${subUnits.first['order']}–${subUnits.last['order']} • Source-checked $dialectName vocabulary',
      'color': sectionColors[(secNum - 1) % sectionColors.length],
      'units': subUnits,
    });
  }

  final capabilities = {
    'language_id': languageId,
    'dialect': dialectId,
    'text_lessons': true,
    'native_audio_available': false,
    'tts_supported': false,
    'asr_supported': false,
    'pronunciation_scoring': false,
    'model_download_required': false,
    'verification_status': 'unsupported',
    'notes':
        'Text, vocabulary, flashcard, and exercise lessons are offline-ready. Verified native audio, offline TTS, and ASR models are not yet available for $dialectName and are disabled gracefully.',
  };

  final packPayload = {
    'schema_version': 2,
    'language_info': {
      'language_id': languageId,
      'name': languageName,
      'native_name': nativeName,
      'iso_code': isoCode,
      'dialect_id': dialectId,
      'dialect_name': dialectName,
      'region': dialectRegion,
      'writing_system': writingSystem,
      'transliteration_rules': transliterationRules,
      'version': packVersion,
      'course_level': courseLevelLabel,
    },
    'verification': {
      'status': verificationStatus,
      'reviewer': null,
      'native_speaker_verified': false,
      'license': licensesMeta.map((l) => l['spdx']).toSet().join(' + '),
      'sources': sourcesMeta.map((s) => s['source_id']).toList(),
      'attribution': attributionSummary,
    },
    'capabilities': capabilities,
    'sections': sections,
  };

  // Write bundled downloadable pack in assets/language_packs/
  final encoder = const JsonEncoder.withIndent('  ');
  final packJsonString = encoder.convert(packPayload);
  final assetPath = '$repoRoot\\assets\\language_packs\\$assetFileName';
  File(assetPath)
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(packJsonString);
  final packBytes = utf8.encode(packJsonString);
  final packSha256 = sha256.convert(packBytes).toString();

  // Write GitHub structured database directory: language_packs/<folderName>/
  final lpDir = Directory('$repoRoot\\language_packs\\$folderName');
  lpDir.createSync(recursive: true);

  final manifest = {
    'schema_version': 2,
    'language_id': languageId,
    'language_name': languageName,
    'native_name': nativeName,
    'iso_code': isoCode,
    'dialect_id': dialectId,
    'dialect_name': dialectName,
    'region': dialectRegion,
    'writing_system': writingSystem,
    'transliteration_rules': transliterationRules,
    'version': packVersion,
    'course_level': courseLevelLabel,
    'verification_status': verificationStatus,
    'native_speaker_verified': false,
    'reviewer': null,
    'bundled_pack_asset': 'assets/language_packs/$assetFileName',
    'pack_size_bytes': packBytes.length,
    'pack_sha256': packSha256,
    'counts': {
      'sections': sections.length,
      'units': packUnits.length,
      'lessons': allLessonRecords.length,
      'vocabulary': allVocabRecords.length,
      'exercises': allExerciseRecords.length,
      'grammar_topics': allGrammarRecords.length,
      'native_audio_recordings': 0,
    },
    'capabilities': capabilities,
    'ai_metadata': {
      'supported_explanation_languages': ['en', 'ne'],
      'retrieval_grounded_only': true,
      'speech_recognition': false,
      'tts': false,
      'pronunciation_assessment': false,
    },
  };

  File('${lpDir.path}\\manifest.json').writeAsStringSync(encoder.convert(manifest));
  File('${lpDir.path}\\vocabulary.json').writeAsStringSync(
    encoder.convert({
      'language_id': languageId,
      'dialect_id': dialectId,
      'verification_status': verificationStatus,
      'count': allVocabRecords.length,
      'entries': allVocabRecords,
    }),
  );
  File('${lpDir.path}\\grammar.json').writeAsStringSync(
    encoder.convert({
      'language_id': languageId,
      'dialect_id': dialectId,
      'verification_status': verificationStatus,
      'count': allGrammarRecords.length,
      'topics': allGrammarRecords,
    }),
  );
  File('${lpDir.path}\\lessons.json').writeAsStringSync(
    encoder.convert({
      'language_id': languageId,
      'dialect_id': dialectId,
      'verification_status': verificationStatus,
      'unit_count': packUnits.length,
      'lesson_count': allLessonRecords.length,
      'lessons': allLessonRecords,
    }),
  );
  File('${lpDir.path}\\exercises.json').writeAsStringSync(
    encoder.convert({
      'language_id': languageId,
      'dialect_id': dialectId,
      'verification_status': verificationStatus,
      'count': allExerciseRecords.length,
      'exercises': allExerciseRecords,
    }),
  );
  File('${lpDir.path}\\sources.json').writeAsStringSync(
    encoder.convert({
      'language_id': languageId,
      'dialect_id': dialectId,
      'sources': sourcesMeta,
    }),
  );
  File('${lpDir.path}\\licenses.json').writeAsStringSync(
    encoder.convert({
      'language_id': languageId,
      'dialect_id': dialectId,
      'noncommercial_project': true,
      'licenses': licensesMeta,
    }),
  );

  return manifest;
}

Map<String, ThemeSpec> buildThemeCatalog(String dialectName) => {
      'greetings_basics': ThemeSpec(
        id: 'greetings_basics',
        title: 'Greetings & Introductions',
        description: 'Everyday polite greetings, yes/no, and introductions',
        icon: 'waving_hand',
        color: '#10B981',
        overview:
            'Start with attested greetings, polite expressions, and everyday responses in $dialectName.',
        tips: const [
          'Practice each word card first before starting the matching and multiple-choice quiz.',
        ],
      ),
      'basics_pronouns': ThemeSpec(
        id: 'basics_pronouns',
        title: 'Pronouns & Core Basics',
        description: 'Personal pronouns, demonstratives, and question words',
        icon: 'badge',
        color: '#0EA5E9',
        overview:
            'Core pronouns (I, you, we, this, that) and essential question words documented in $dialectName.',
      ),
      'family': ThemeSpec(
        id: 'family',
        title: 'Family & Relationships',
        description: 'Kinship terms, people, and community relationships',
        icon: 'family_restroom',
        color: '#EC4899',
        overview:
            'Kinship vocabulary is central to respectful address across Nepal\'s language communities.',
      ),
      'numbers': ThemeSpec(
        id: 'numbers',
        title: 'Numbers & Counting',
        description: 'Cardinal numbers and everyday quantities',
        icon: 'schedule',
        color: '#F59E0B',
        overview:
            'Learn documented numbers and quantity terms in $dialectName.',
      ),
      'colors_descriptions': ThemeSpec(
        id: 'colors_descriptions',
        title: 'Colors & Descriptions',
        description: 'Colors, sizes, textures, and everyday adjectives',
        icon: 'wb_sunny',
        color: '#8B5CF6',
        overview:
            'Describe people, places, colors, and physical properties with attested $dialectName adjectives.',
      ),
      'food_drink': ThemeSpec(
        id: 'food_drink',
        title: 'Food & Drinks',
        description: 'Water, staple foods, ingredients, and cooking words',
        icon: 'restaurant',
        color: '#EF4444',
        overview:
            'Essential hospitality, meal, grain, and drink vocabulary in $dialectName.',
      ),
      'body_health': ThemeSpec(
        id: 'body_health',
        title: 'Body & Health',
        description: 'Parts of the body and physical wellbeing',
        icon: 'medical_services',
        color: '#14B8A6',
        overview:
            'Attested body-part and health vocabulary for $dialectName.',
      ),
      'places_home': ThemeSpec(
        id: 'places_home',
        title: 'Home, Village & Places',
        description: 'House, village, roads, and everyday surroundings',
        icon: 'home',
        color: '#6366F1',
        overview:
            'Vocabulary for homes, villages, roads, and everyday spaces in $dialectName.',
      ),
      'nature_world': ThemeSpec(
        id: 'nature_world',
        title: 'Nature & Environment',
        description: 'Sun, moon, water, trees, hills, and weather',
        icon: 'cloud',
        color: '#0284C7',
        overview:
            'Natural landscape, sky, flora, and earth vocabulary attested in $dialectName.',
      ),
      'animals_nature': ThemeSpec(
        id: 'animals_nature',
        title: 'Animals & Birds',
        description: 'Domestic animals, wildlife, and birds',
        icon: 'explore',
        color: '#16A34A',
        overview:
            'Names of domestic and wild animals documented in $dialectName.',
      ),
      'time_nature': ThemeSpec(
        id: 'time_nature',
        title: 'Time, Days & Seasons',
        description: 'Time expressions, days, and natural cycles',
        icon: 'schedule',
        color: '#D97706',
        overview:
            'Core time expressions and temporal reference words in $dialectName.',
      ),
      'movement_travel': ThemeSpec(
        id: 'movement_travel',
        title: 'Movement & Travel Verbs',
        description: 'Coming, going, walking, carrying, and travel actions',
        icon: 'luggage',
        color: '#0891B2',
        overview:
            'Action verbs describing movement, arrival, departure, and travel in $dialectName.',
      ),
      'communication': ThemeSpec(
        id: 'communication',
        title: 'Speaking & Communication',
        description: 'Talking, asking, listening, and sharing information',
        icon: 'forum',
        color: '#7C3AED',
        overview:
            'Verbs and words for conversation, storytelling, and everyday interaction.',
      ),
      'daily_actions': ThemeSpec(
        id: 'daily_actions',
        title: 'Common Everyday Verbs',
        description: 'Core daily actions and practical verbs',
        icon: 'sports_soccer',
        color: '#2563EB',
        overview:
            'Frequently used verbs for daily routines and actions in $dialectName.',
      ),
      'people_qualities': ThemeSpec(
        id: 'people_qualities',
        title: 'People & Personal Qualities',
        description: 'Age, strength, character, and personal states',
        icon: 'psychology',
        color: '#DB2777',
        overview:
            'Words describing people\'s age, character, and physical states.',
      ),
      'places_directions': ThemeSpec(
        id: 'places_directions',
        title: 'Space, Size & Directions',
        description: 'Near, far, high, wide, and spatial relations',
        icon: 'alt_route',
        color: '#059669',
        overview:
            'Spatial measurements and directional words documented in $dialectName.',
      ),
      'shopping_markets': ThemeSpec(
        id: 'shopping_markets',
        title: 'Shopping & Exchange',
        description: 'Buying, selling, paying, lending, and markets',
        icon: 'shopping_bag',
        color: '#EA580C',
        overview:
            'Practical trade, market, and exchange verbs in $dialectName.',
      ),
      'emotions_social': ThemeSpec(
        id: 'emotions_social',
        title: 'Emotions & Social Values',
        description: 'Feelings, kindness, respect, and social life',
        icon: 'celebration',
        color: '#E11D48',
        overview:
            'Vocabulary for emotions, character traits, and community values.',
      ),
      'learning_thinking': ThemeSpec(
        id: 'learning_thinking',
        title: 'Learning & Knowledge',
        description: 'Reading, writing, studying, and understanding',
        icon: 'menu_book',
        color: '#4F46E5',
        overview:
            'Vocabulary for study, reading, writing, and intellectual activity.',
      ),
      'culture_arts': ThemeSpec(
        id: 'culture_arts',
        title: 'Music, Dance & Culture',
        description: 'Singing, dancing, drums, and festive traditions',
        icon: 'auto_stories',
        color: '#C026D3',
        overview:
            'Traditional music, singing, dancing, and performance vocabulary.',
      ),
      'everyday_objects': ThemeSpec(
        id: 'everyday_objects',
        title: 'Everyday Objects & Essentials',
        description: 'Common nouns, tools, and daily essentials',
        icon: 'star',
        color: '#0D9488',
        overview:
            'Attested everyday nouns and core terms in $dialectName.',
      ),
    };

void main(List<String> args) {
  final repoRoot = Directory.current.path;
  final rawDir = args.isNotEmpty
      ? args.first
      : r'C:\Users\utsav\.gemini\antigravity\brain\1457c81b-ca0c-4398-bdb7-871bfb5e04e6\scratch\raw_datasets';

  const standardThemeOrder = [
    'greetings_basics',
    'basics_pronouns',
    'family',
    'numbers',
    'colors_descriptions',
    'food_drink',
    'everyday_objects',
    'body_health',
    'places_home',
    'nature_world',
    'animals_nature',
    'time_nature',
    'movement_travel',
    'communication',
    'daily_actions',
    'people_qualities',
    'places_directions',
    'shopping_markets',
    'emotions_social',
    'learning_thinking',
    'culture_arts',
  ];

  // =========================================================================
  // 1. TAMANG — Western Tamang (Sahu variety, ISO: tdg, Glottocode: west2415)
  //    Source: lexibank/halenepal (CC-BY-4.0, Hale 1973) — 100% dialect-pure!
  //    Note: NepTam (CC-BY-NC-4.0) is documented in sources.json as audited
  //    but NOT silently mixed because NepTam uses untagged Tamang ('tam').
  // =========================================================================
  final tamangEntries = loadCldfLanguage(
    parametersCsvPath: '$rawDir\\halenepal_parameters.csv',
    formsCsvPath: '$rawDir\\halenepal_forms.csv',
    targetLangId: 'SahuTamang',
    nepaliRefLangId: 'Nepali',
    sourceId: 'lexibank_halenepal',
    sourceUrl: 'https://github.com/lexibank/halenepal',
    license: 'CC-BY-4.0',
    isHale: true,
  );

  final tamangManifest = buildCoursePackage(
    repoRoot: repoRoot,
    folderName: 'tamang',
    assetFileName: 'tamang_tdg_beginner_v1.json',
    languageId: 'tamang',
    languageName: 'Tamang',
    nativeName: 'तामाङ',
    isoCode: 'tdg',
    dialectId: 'tamang_western',
    dialectName: 'Western Tamang (Sahu)',
    dialectRegion: 'Rasuwa, Nuwakot, Dhading, Makwanpur (Sahu wordlist)',
    writingSystem: 'Linguistic Romanization (Hale 1973 CLDF) / Devanagari & Tamyig',
    transliterationRules:
        'Phonemic romanization with tone/aspiration markers from Austin Hale (1973) retrostandardized CLDF (lexibank/halenepal).',
    packVersion: '1.0.0',
    courseLevelLabel: 'Beginner–Elementary Vocabulary (Western Tamang, tdg)',
    verificationStatus: 'LINGUIST_REVIEW_REQUIRED',
    attributionSummary:
        'Austin Hale (1973), Wordlists in Selected Languages of Nepal via lexibank/halenepal (CC-BY-4.0). Dialect: Western Tamang (Sahu, ISO: tdg). Nepali glosses aligned via Hale (1973) Nepali wordlist.',
    sourcesMeta: [
      {
        'source_id': 'lexibank_halenepal',
        'name': 'Hale (1973) Wordlists in Selected Languages of Nepal (CLDF: lexibank/halenepal)',
        'url': 'https://github.com/lexibank/halenepal',
        'dialect_coverage': 'Western Tamang (Sahu variety, ISO: tdg, Glottocode: west2415)',
        'license': 'CC-BY-4.0',
        'human_authored': true,
        'redistribution_permitted': true,
        'used_in_pack': true,
      },
      {
        'source_id': 'ku_neptam',
        'name': 'Kathmandu University ILPRL NepTam Parallel Corpus (NepTam20k-standard-train)',
        'url': 'https://huggingface.co/datasets/ilprl-docse/NepTam-A-Nepali-Tamang-Parallel-Corpus',
        'dialect_coverage': 'Unspecified Tamang macro-variety (ISO: tam, Devanagari)',
        'license': 'CC-BY-NC-4.0',
        'human_authored': true,
        'redistribution_permitted': true,
        'used_in_pack': false,
        'exclusion_reason':
            'Audited and kept separate to avoid silently mixing Eastern vs. Western Tamang varieties; NepTam80k synthetic & NepTam20k test splits excluded.',
      },
    ],
    licensesMeta: [
      {
        'spdx': 'CC-BY-4.0',
        'name': 'Creative Commons Attribution 4.0 International',
        'url': 'https://creativecommons.org/licenses/by/4.0/',
        'applies_to': 'All Western Tamang (Sahu) vocabulary & aligned Nepali glosses from lexibank/halenepal',
        'attribution_required': true,
      },
    ],
    rawEntries: tamangEntries,
    themeCatalog: buildThemeCatalog('Western Tamang (Sahu)'),
    themeOrder: standardThemeOrder,
    languageGrammarNotes: const [
      {
        'title': 'Tamang Varieties Are Distinct (tdg vs taj)',
        'explanation':
            'This pack documents Western Tamang (Sahu variety, ISO: tdg) from Austin Hale (1973). Eastern Tamang (taj) differs in vocabulary and tone and is tracked separately in LILON.',
        'source': 'lexibank_halenepal',
      },
      {
        'title': 'SOV Sentence Structure & Tone',
        'explanation':
            'Tamang is a Sino-Tibetan (Tamangic) language with Subject–Object–Verb (SOV) word order and lexical tone distinctions.',
        'source': 'lexibank_halenepal',
      },
    ],
  );

  // =========================================================================
  // 2. NEPAL BHASA (NEWARI) — Kathmandu–Patan Newar (ISO: new, newa1246)
  //    Sources:
  //      - English Wiktionary Category:Newar_lemmas (CC-BY-SA-4.0, Devanagari!)
  //      - lexibank/halenepal Newar (CC-BY-4.0, Hale 1973, + Nepali glosses!)
  //      - lexibank/liunewari KathmanduNewari (CC-BY-4.0, Liu et al. 2023)
  //    Strictly excludes DolakhaNewari so varieties NEVER mix!
  // =========================================================================
  final newarWikt = parseWiktionaryDump(
    jsonPath: '$rawDir\\wiktionary_newar.json',
    langHeading: '==Newar==',
    sourceId: 'en_wiktionary_new',
    license: 'CC-BY-SA-4.0',
  );
  final newarHale = loadCldfLanguage(
    parametersCsvPath: '$rawDir\\halenepal_parameters.csv',
    formsCsvPath: '$rawDir\\halenepal_forms.csv',
    targetLangId: 'Newar',
    nepaliRefLangId: 'Nepali',
    sourceId: 'lexibank_halenepal',
    sourceUrl: 'https://github.com/lexibank/halenepal',
    license: 'CC-BY-4.0',
    isHale: true,
  );
  final newarLiu = loadCldfLanguage(
    parametersCsvPath: '$rawDir\\liunewari_parameters.csv',
    formsCsvPath: '$rawDir\\liunewari_forms.csv',
    targetLangId: 'KathmanduNewari',
    sourceId: 'lexibank_liunewari',
    sourceUrl: 'https://github.com/lexibank/liunewari',
    license: 'CC-BY-4.0',
  );

  // Prioritize Wiktionary Devanagari lemmas first, then Hale (with Nepali glosses), then Liu KathmanduNewari
  final newarEntries = <RawVocabEntry>[
    ...newarWikt,
    ...newarHale,
    ...newarLiu,
  ];

  final newarManifest = buildCoursePackage(
    repoRoot: repoRoot,
    folderName: 'nepal_bhasa',
    assetFileName: 'nepal_bhasa_new_beginner_v1.json',
    languageId: 'nepal_bhasa',
    languageName: 'Nepal Bhasa (Newari)',
    nativeName: 'नेपाल भाषा',
    isoCode: 'new',
    dialectId: 'new_kathmandu_patan',
    dialectName: 'Kathmandu–Patan (Yen–Yala)',
    dialectRegion: 'Kathmandu & Lalitpur (Kathmandu Valley)',
    writingSystem: 'Devanagari (Wiktionary) & Phonetic CLDF (Hale 1973 / Liu 2023)',
    transliterationRules:
        'Devanagari lemmas with Wiktionary transliteration where attested; phonemic romanization for Hale (1973) and Liu et al. (2023) entries.',
    packVersion: '1.0.0',
    courseLevelLabel: 'Beginner–Elementary Vocabulary (Kathmandu–Patan Newar)',
    verificationStatus: 'LINGUIST_REVIEW_REQUIRED',
    attributionSummary:
        'English Wiktionary Newar contributors (CC-BY-SA-4.0), Austin Hale (1973) via lexibank/halenepal (CC-BY-4.0), and Liu et al. (2023) KathmanduNewari via lexibank/liunewari (CC-BY-4.0). Dolakha Newar excluded to preserve dialect purity.',
    sourcesMeta: [
      {
        'source_id': 'en_wiktionary_new',
        'name': 'English Wiktionary — Category:Newar lemmas',
        'url': 'https://en.wiktionary.org/wiki/Category:Newar_lemmas',
        'dialect_coverage': 'Standard Kathmandu Valley Nepal Bhasa (Devanagari)',
        'license': 'CC-BY-SA-4.0',
        'human_authored': true,
        'redistribution_permitted': true,
        'used_in_pack': true,
      },
      {
        'source_id': 'lexibank_halenepal',
        'name': 'Hale (1973) Wordlists in Selected Languages of Nepal (CLDF: lexibank/halenepal)',
        'url': 'https://github.com/lexibank/halenepal',
        'dialect_coverage': 'Kathmandu Valley Newar (ISO: new, Glottocode: newa1246)',
        'license': 'CC-BY-4.0',
        'human_authored': true,
        'redistribution_permitted': true,
        'used_in_pack': true,
      },
      {
        'source_id': 'lexibank_liunewari',
        'name': 'Liu et al. (2023) Comparative Wordlist of Newari Varieties (CLDF: lexibank/liunewari)',
        'url': 'https://github.com/lexibank/liunewari',
        'dialect_coverage': 'KathmanduNewari only (DolakhaNewari strictly excluded)',
        'license': 'CC-BY-4.0',
        'human_authored': true,
        'redistribution_permitted': true,
        'used_in_pack': true,
      },
      {
        'source_id': 'ku_nwacha_muna',
        'name': 'ILPRL Nwāchā Munā Nepal Bhasa Speech Corpus',
        'url': 'https://github.com/ilprl/nwacha-muna',
        'dialect_coverage': 'Kathmandu Valley & Kavrepalanchok (Devanagari speech)',
        'license': 'Unspecified (no SPDX license file in repo or HF card)',
        'human_authored': true,
        'redistribution_permitted': false,
        'used_in_pack': false,
        'exclusion_reason':
            'Audio not bundled because neither GitHub nor Hugging Face specifies a redistribution license.',
      },
    ],
    licensesMeta: [
      {
        'spdx': 'CC-BY-SA-4.0',
        'name': 'Creative Commons Attribution-ShareAlike 4.0 International',
        'url': 'https://creativecommons.org/licenses/by-sa/4.0/',
        'applies_to': 'Devanagari Newar lemmas extracted from English Wiktionary',
        'attribution_required': true,
      },
      {
        'spdx': 'CC-BY-4.0',
        'name': 'Creative Commons Attribution 4.0 International',
        'url': 'https://creativecommons.org/licenses/by/4.0/',
        'applies_to': 'Kathmandu Newar forms & Nepali glosses from lexibank/halenepal and lexibank/liunewari',
        'attribution_required': true,
      },
    ],
    rawEntries: newarEntries,
    themeCatalog: buildThemeCatalog('Kathmandu–Patan Nepal Bhasa'),
    themeOrder: standardThemeOrder,
    languageGrammarNotes: const [
      {
        'title': 'Kathmandu–Patan (Yen–Yala) Variety',
        'explanation':
            'Nepal Bhasa has distinct regional varieties (Kathmandu–Patan, Bhaktapur/Khwopa, and Dolakha). This course strictly uses Kathmandu Valley Newar sources and excludes Dolakha Newar so varieties are never mixed.',
        'source': 'lexibank_liunewari',
      },
      {
        'title': 'Scripts & Word Order',
        'explanation':
            'Nepal Bhasa is a Sino-Tibetan language with Subject–Object–Verb (SOV) word order, traditionally written in Prachalit/Ranjana scripts and widely written today in Devanagari.',
        'source': 'en_wiktionary_new',
      },
    ],
  );

  // =========================================================================
  // 3. MAITHILI — Standard Nepal/Mithila Maithili (ISO: mai, mait1250)
  //    Sources:
  //      - Tatoeba verified mai->eng sentences (CC-BY-2.0 FR, with author credit)
  //      - English Wiktionary Category:Maithili_lemmas (CC-BY-SA-4.0, Devanagari!)
  //      - lexibank/lsi BIHARIMAITHILI (CC-BY-4.0, Grierson 1928, + Nepali glosses!)
  // =========================================================================
  final maithiliEntries = <RawVocabEntry>[];

  // 3a. Tatoeba verified Maithili greeting & introduction sentences (CC-BY-2.0 FR)
  final tatFile = File('$rawDir\\tatoeba_maithili.json');
  if (tatFile.existsSync()) {
    final tatJson = jsonDecode(tatFile.readAsStringSync()) as Map<String, dynamic>;
    final results = tatJson['results'] as List<dynamic>? ?? [];
    for (final r in results) {
      if ((r['lang'] as String?) != 'mai') continue;
      final text = (r['text'] as String? ?? '').trim();
      final user = (r['user']?['username'] as String?) ?? 'Tatoeba contributor';
      final id = r['id'];
      final trans = r['translations'] as List<dynamic>? ?? [];
      String eng = '';
      for (final grp in trans) {
        if (grp is List && grp.isNotEmpty) {
          final first = grp.first as Map<String, dynamic>;
          if (first['lang'] == 'eng') {
            eng = (first['text'] as String? ?? '').trim();
            break;
          }
        }
      }
      if (text.isEmpty || eng.isEmpty) continue;
      maithiliEntries.add(
        RawVocabEntry(
          target: text.replaceAll(RegExp(r'[।!?.]+$'), '').trim(),
          transliteration: '',
          english: cleanEnglishGloss(eng.replaceAll(RegExp(r'[!?.]+$'), '')),
          pos: 'phrase',
          theme: 'greetings_basics',
          exampleTarget: text,
          exampleEn: eng,
          sourceId: 'tatoeba_mai',
          sourceRef: 'https://tatoeba.org/en/sentences/show/$id (contributor: $user)',
          license: 'CC-BY-2.0 FR',
          verificationStatus: 'SOURCE_CHECKED',
        ),
      );
    }
  }

  // 3b. Wiktionary Maithili Devanagari lemmas (CC-BY-SA-4.0)
  maithiliEntries.addAll(
    parseWiktionaryDump(
      jsonPath: '$rawDir\\wiktionary_maithili.json',
      langHeading: '==Maithili==',
      sourceId: 'en_wiktionary_mai',
      license: 'CC-BY-SA-4.0',
    ),
  );

  // 3c. lexibank/lsi BIHARIMAITHILI (CC-BY-4.0, + Nepali reference glosses!)
  maithiliEntries.addAll(
    loadCldfLanguage(
      parametersCsvPath: '$rawDir\\lsi_parameters.csv',
      formsCsvPath: '$rawDir\\lsi_forms.csv',
      targetLangId: 'BIHARIMAITHILI',
      nepaliRefLangId: 'EASTERNPAHARIORKHASKURA',
      sourceId: 'lexibank_lsi',
      sourceUrl: 'https://github.com/lexibank/lsi',
      license: 'CC-BY-4.0',
    ),
  );

  final maithiliManifest = buildCoursePackage(
    repoRoot: repoRoot,
    folderName: 'maithili',
    assetFileName: 'maithili_mai_beginner_v1.json',
    languageId: 'maithili',
    languageName: 'Maithili',
    nativeName: 'मैथिली',
    isoCode: 'mai',
    dialectId: 'mai_nepal_standard',
    dialectName: 'Standard Maithili (Mithila / Janakpur)',
    dialectRegion: 'Madhesh Province (Dhanusha, Mahottari, Siraha, Saptari) & Mithila',
    writingSystem: 'Devanagari (Wiktionary & Tatoeba) / Historical Mithilakshar (Tirhuta)',
    transliterationRules:
        'Standard Devanagari script for Tatoeba & Wiktionary lemmas; Grierson LSI CLDF romanization for historical survey entries.',
    packVersion: '1.0.0',
    courseLevelLabel: 'Beginner Course (Maithili, mai)',
    verificationStatus: 'LINGUIST_REVIEW_REQUIRED',
    attributionSummary:
        'Tatoeba Maithili contributors incl. cueyayotl (CC-BY-2.0 FR), English Wiktionary Maithili contributors (CC-BY-SA-4.0), and Grierson (1928) Linguistic Survey of India via lexibank/lsi (CC-BY-4.0).',
    sourcesMeta: [
      {
        'source_id': 'tatoeba_mai',
        'name': 'Tatoeba Maithili–English Sentence Corpus',
        'url': 'https://tatoeba.org/en/sentences/search?from=mai&to=eng',
        'dialect_coverage': 'Standard Devanagari Maithili (ISO: mai)',
        'license': 'CC-BY-2.0 FR',
        'human_authored': true,
        'redistribution_permitted': true,
        'used_in_pack': true,
      },
      {
        'source_id': 'en_wiktionary_mai',
        'name': 'English Wiktionary — Category:Maithili lemmas',
        'url': 'https://en.wiktionary.org/wiki/Category:Maithili_lemmas',
        'dialect_coverage': 'Standard Devanagari Maithili (ISO: mai)',
        'license': 'CC-BY-SA-4.0',
        'human_authored': true,
        'redistribution_permitted': true,
        'used_in_pack': true,
      },
      {
        'source_id': 'lexibank_lsi',
        'name': 'Linguistic Survey of India Retrostandardized CLDF (lexibank/lsi — BIHARIMAITHILI)',
        'url': 'https://github.com/lexibank/lsi',
        'dialect_coverage': 'Maithili (ISO: mai, Glottocode: mait1250)',
        'license': 'CC-BY-4.0',
        'human_authored': true,
        'redistribution_permitted': true,
        'used_in_pack': true,
      },
      {
        'source_id': 'facebook_flores',
        'name': 'Meta FLORES-200 Evaluation Benchmark',
        'url': 'https://huggingface.co/datasets/facebook/flores',
        'dialect_coverage': 'Maithili (mai_Deva)',
        'license': 'CC-BY-SA-4.0',
        'human_authored': true,
        'redistribution_permitted': true,
        'used_in_pack': false,
        'exclusion_reason':
            'Evaluation-only benchmark; intentionally excluded from training/teaching packs to avoid benchmark contamination.',
      },
    ],
    licensesMeta: [
      {
        'spdx': 'CC-BY-2.0 FR',
        'name': 'Creative Commons Attribution 2.0 France (Tatoeba)',
        'url': 'https://creativecommons.org/licenses/by/2.0/fr/',
        'applies_to': 'Tatoeba Maithili greeting & introduction sentences',
        'attribution_required': true,
      },
      {
        'spdx': 'CC-BY-SA-4.0',
        'name': 'Creative Commons Attribution-ShareAlike 4.0 International',
        'url': 'https://creativecommons.org/licenses/by-sa/4.0/',
        'applies_to': 'Devanagari Maithili lemmas extracted from English Wiktionary',
        'attribution_required': true,
      },
      {
        'spdx': 'CC-BY-4.0',
        'name': 'Creative Commons Attribution 4.0 International',
        'url': 'https://creativecommons.org/licenses/by/4.0/',
        'applies_to': 'Maithili & aligned Nepali entries from lexibank/lsi',
        'attribution_required': true,
      },
    ],
    rawEntries: maithiliEntries,
    themeCatalog: buildThemeCatalog('Maithili'),
    themeOrder: standardThemeOrder,
    languageGrammarNotes: const [
      {
        'title': 'Polite Greetings & Honorifics (अहाँ)',
        'explanation':
            'Maithili features a rich honorific system. In everyday respectful speech, अहाँ (ahā̃, polite "you") is paired with honorific verb forms such as छी (chī): "केना छी अहाँ?" (How are you?).',
        'example_es': 'केना छी अहाँ। — हम ठीक छी, धन्यवाद।',
        'example_en': 'How are you? — I am fine, thank you.',
        'source': 'tatoeba_mai',
      },
      {
        'title': 'Writing Systems & SOV Order',
        'explanation':
            'Maithili is an Indo-Aryan language with Subject–Object–Verb (SOV) word order. Today it is primarily written in Devanagari, while Mithilakshar (Tirhuta) is its historic traditional script.',
        'source': 'en_wiktionary_mai',
      },
    ],
  );

  // =========================================================================
  // 4. THARU — Kathoriya Tharu (ISO: tkt, Glottocode: kath1250, Kailali)
  //    Source: lexibank/asjp (CC-BY-4.0, THARU_KATHARIYA — 97 Swadesh rows!)
  //    Strictly dialect-pure (NEVER mixed with Dangaura/Rana/Chitwan/Kochila).
  //    Explicitly excludes synthetic LLM datasets (prajwal-panth/tharu-chat).
  // =========================================================================
  // Build Concepticon_ID -> Nepali reference map from Hale (1973) Nepali (CC-BY-4.0)
  // so Kathoriya Tharu (ASJP) also receives attested Nepali glosses via Concepticon!
  final haleNepaliByConcepticon = <String, String>{};
  {
    final hpRows = parseCsv(File('$rawDir\\halenepal_parameters.csv').readAsStringSync());
    final hpHdr = hpRows.first;
    final hpId = hpHdr.indexOf('ID');
    final hpCid = hpHdr.indexOf('Concepticon_ID');
    final pidToCid = <String, String>{};
    for (final r in hpRows.skip(1)) {
      if (r.length > hpCid && r[hpCid].trim().isNotEmpty) {
        pidToCid[r[hpId].trim()] = r[hpCid].trim();
      }
    }
    final hfRows = parseCsv(File('$rawDir\\halenepal_forms.csv').readAsStringSync());
    final hfHdr = hfRows.first;
    final hfLang = hfHdr.indexOf('Language_ID');
    final hfParam = hfHdr.indexOf('Parameter_ID');
    final hfForm = hfHdr.indexOf('Form');
    for (final r in hfRows.skip(1)) {
      if (r.length > hfForm && r[hfLang].trim() == 'Nepali') {
        final cid = pidToCid[r[hfParam].trim()];
        final val = r[hfForm].trim().replaceAll('_', ' ').trim();
        if (cid != null && val.isNotEmpty && !haleNepaliByConcepticon.containsKey(cid)) {
          haleNepaliByConcepticon[cid] = val;
        }
      }
    }
  }

  final tharuEntries = loadCldfLanguage(
    parametersCsvPath: '$rawDir\\asjp_parameters.csv',
    formsCsvPath: '$rawDir\\asjp_filtered_forms.csv',
    targetLangId: 'THARU_KATHARIYA',
    sourceId: 'lexibank_asjp',
    sourceUrl: 'https://github.com/lexibank/asjp',
    license: 'CC-BY-4.0',
    isAsjp: true,
    externalNepaliByConcepticon: haleNepaliByConcepticon,
  );

  final tharuManifest = buildCoursePackage(
    repoRoot: repoRoot,
    folderName: 'tharu',
    assetFileName: 'tharu_tkt_beginner_v1.json',
    languageId: 'tharu',
    languageName: 'Tharu',
    nativeName: 'थारू',
    isoCode: 'tkt',
    dialectId: 'tharu_kathoriya',
    dialectName: 'Kathoriya Tharu (Kailali)',
    dialectRegion: 'Kailali District, Sudurpashchim Province, Nepal',
    writingSystem: 'Phonetic Romanization (IPA-derived from ASJP CLDF); Devanagari pending community review',
    transliterationRules:
        'Learner-friendly romanization derived directly from CLDF IPA segments (exact IPA preserved in pronunciation field).',
    packVersion: '1.0.0',
    courseLevelLabel: 'Beginner Core Vocabulary (Kathoriya Tharu, tkt)',
    verificationStatus: 'LINGUIST_REVIEW_REQUIRED',
    attributionSummary:
        'ASJP Database v20 (Wichmann et al., CLDF lexibank/asjp, CC-BY-4.0), THARU_KATHARIYA (ISO: tkt, Glottocode: kath1250, source 10436). Strictly Kathoriya Tharu — not mixed with Dangaura, Rana, Chitwania, or Kochila varieties.',
    sourcesMeta: [
      {
        'source_id': 'lexibank_asjp',
        'name': 'ASJP Database v20 Retrostandardized CLDF (lexibank/asjp — THARU_KATHARIYA)',
        'url': 'https://github.com/lexibank/asjp',
        'dialect_coverage': 'Kathoriya Tharu only (ISO: tkt, Glottocode: kath1250, Kailali)',
        'license': 'CC-BY-4.0',
        'human_authored': true,
        'redistribution_permitted': true,
        'used_in_pack': true,
      },
      {
        'source_id': 'hf_tharu_chat_excluded',
        'name': 'prajwal-panth/tharu-chat (Hugging Face)',
        'url': 'https://huggingface.co/datasets/prajwal-panth/tharu-chat',
        'dialect_coverage': 'Mixed Terai Tharu varieties',
        'license': 'MIT',
        'human_authored': false,
        'redistribution_permitted': true,
        'used_in_pack': false,
        'exclusion_reason':
            'Explicitly tagged synthetic-data and mixes multiple Tharu varieties; excluded under LILON non-fabrication and dialect-separation rules.',
      },
    ],
    licensesMeta: [
      {
        'spdx': 'CC-BY-4.0',
        'name': 'Creative Commons Attribution 4.0 International',
        'url': 'https://creativecommons.org/licenses/by/4.0/',
        'applies_to': 'All Kathoriya Tharu Swadesh core vocabulary from lexibank/asjp',
        'attribution_required': true,
      },
    ],
    rawEntries: tharuEntries,
    themeCatalog: buildThemeCatalog('Kathoriya Tharu'),
    themeOrder: standardThemeOrder,
    languageGrammarNotes: const [
      {
        'title': 'Distinct Tharu Varieties (Kathoriya tkt)',
        'explanation':
            'Tharu comprises several distinct varieties across Nepal\'s Terai (Dangaura, Rana, Chitwania, Kochila, and Kathoriya). This beginner vocabulary pack strictly documents Kathoriya Tharu (ISO: tkt, Kailali) without mixing words from other varieties.',
        'source': 'lexibank_asjp',
      },
      {
        'title': 'Pronunciation & Script Status',
        'explanation':
            'Entries are sourced from the CLDF ASJP phonetic wordlist (CC-BY-4.0) with IPA shown alongside readable romanization. Standard Devanagari orthography and conversational lessons await Kathoriya Tharu native-speaker review.',
        'source': 'lexibank_asjp',
      },
    ],
  );

  for (final m in [tamangManifest, maithiliManifest, tharuManifest, newarManifest]) {
    final c = m['counts'] as Map<String, dynamic>;
    stdout.writeln(
      'BUILT ${m['language_name']} (${m['dialect_name']}, ${m['iso_code']}): '
      '${c['units']} units, ${c['lessons']} lessons, ${c['vocabulary']} vocab, '
      '${c['exercises']} exercises, ${(m['pack_size_bytes'] / 1024).toStringAsFixed(1)} KB, '
      'sha256=${(m['pack_sha256'] as String).substring(0, 12)}...',
    );
  }
}
