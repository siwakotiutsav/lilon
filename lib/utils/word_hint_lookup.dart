import '../models/curriculum_models.dart';

class WordHintInfo {
  final String spanish;
  final String english;
  final String phonetic;
  final String? vocabId;
  final bool isCurriculumVocab;

  const WordHintInfo({
    required this.spanish,
    required this.english,
    required this.phonetic,
    this.vocabId,
    this.isCurriculumVocab = false,
  });
}

/// Offline Spanish word-lookup engine powering Duolingo-style "NEW WORD"
/// highlights and tap-to-reveal inline tooltips across prompts & Word Bank tiles.
class WordHintLookup {
  final Map<String, VocabItem> _exactVocab = {};
  final Map<String, VocabItem> _tokenVocab = {};

  static final RegExp _stripPunct = RegExp(r'[¿?¡!.,;:"""()\[\]]');

  static const Set<String> _articlesAndStopWords = {
    'el',
    'la',
    'los',
    'las',
    'un',
    'una',
    'unos',
    'unas',
    'y',
    'o',
    'a',
    'de',
    'en',
    'es',
    'al',
    'del',
    'se',
    'me',
    'te',
    'lo',
    'le',
    'no',
    'sí',
    'si',
    'mi',
    'tu',
    'su',
    'que',
    'qué',
  };

  /// Built-in offline glossary of ~140 high-frequency Spanish words, pronouns,
  /// connectors, and conjugated verbs with English gloss + English-speaker phonetics.
  static const Map<String, (String en, String phonetic)> _coreLexicon = {
    'hola': ('hello', 'OH-lah'),
    'adiós': ('goodbye', 'ah-DYOHS'),
    'buenos': ('good (masc. pl.)', 'BWEH-nohs'),
    'buenas': ('good (fem. pl.)', 'BWEH-nahs'),
    'días': ('days / morning', 'DEE-ahs'),
    'tardes': ('afternoons', 'TAHR-dehs'),
    'noches': ('nights / evenings', 'NOH-chehs'),
    'gracias': ('thank you', 'GRAH-syahs'),
    'muchas': ('many / much (fem.)', 'MOO-chahs'),
    'mucho': ('much / a lot', 'MOO-choh'),
    'muy': ('very', 'mwee'),
    'bien': ('well / good', 'byehn'),
    'mal': ('badly / unwell', 'mahl'),
    'por': ('for / by / through', 'pohr'),
    'para': ('for / in order to', 'PAH-rah'),
    'favor': ('favor (por favor = please)', 'fah-BOHR'),
    'nada': ('nothing (de nada = welcome)', 'NAH-dah'),
    'lo': ('it / him (direct obj.)', 'loh'),
    'siento': ('I feel / I am sorry', 'SYEHN-toh'),
    'entiendo': ('I understand', 'ehn-TYEHN-doh'),
    'habla': ('speaks / speak!', 'AH-blah'),
    'hablé': ('I spoke', 'ah-BLEH'),
    'hablábamos': ('we used to speak', 'ah-BLAH-bah-mohs'),
    'más': ('more', 'mahs'),
    'despacio': ('slowly', 'dehs-PAH-syoh'),
    'hasta': ('until (see you...)', 'AHS-tah'),
    'mañana': ('tomorrow / morning', 'mah-NYAH-nah'),
    'hoy': ('today', 'oy'),
    'ayer': ('yesterday', 'ah-YEHR'),
    'anoche': ('last night', 'ah-NOH-cheh'),
    'siempre': ('always', 'SYEHM-preh'),
    'nunca': ('never', 'NOON-kah'),
    'ahora': ('now', 'ah-OH-rah'),
    'aquí': ('here', 'ah-KEE'),
    'allí': ('there', 'ah-YEE'),
    'yo': ('I', 'yoh'),
    'tú': ('you (informal)', 'too'),
    'él': ('he', 'ehl'),
    'ella': ('she', 'EH-yah'),
    'usted': ('you (formal)', 'oos-TEHD'),
    'nosotros': ('we', 'noh-SOH-trohs'),
    'ellos': ('they', 'EH-yohs'),
    'ellas': ('they (fem.)', 'EH-yahs'),
    'mi': ('my', 'mee'),
    'mis': ('my (plural)', 'mees'),
    'tu': ('your', 'too'),
    'tus': ('your (plural)', 'toos'),
    'su': ('his / her / your (formal)', 'soo'),
    'nuestro': ('our (masc.)', 'NWEHS-troh'),
    'nuestra': ('our (fem.)', 'NWEHS-trah'),
    'nuestros': ('our (masc. pl.)', 'NWEHS-trohs'),
    'el': ('the (masc. sg.)', 'ehl'),
    'la': ('the (fem. sg.)', 'lah'),
    'los': ('the (masc. pl.)', 'lohs'),
    'las': ('the (fem. pl.)', 'lahs'),
    'un': ('a / an (masc.)', 'oon'),
    'una': ('a / an (fem.)', 'OO-nah'),
    'unos': ('some (masc.)', 'OO-nohs'),
    'unas': ('some (fem.)', 'OO-nahs'),
    'de': ('of / from', 'deh'),
    'del': ('of the / from the (de + el)', 'dehl'),
    'a': ('to / at', 'ah'),
    'al': ('to the (a + el)', 'ahl'),
    'en': ('in / on / at', 'ehn'),
    'con': ('with', 'kohn'),
    'sin': ('without', 'seen'),
    'sobre': ('on / about', 'SOH-breh'),
    'desde': ('since / from', 'DEHS-deh'),
    'durante': ('during', 'doo-RAHN-teh'),
    'entre': ('between / among', 'EHN-treh'),
    'y': ('and', 'ee'),
    'o': ('or', 'oh'),
    'pero': ('but', 'PEH-roh'),
    'porque': ('because', 'POHR-keh'),
    'cuando': ('when', 'KWAHN-doh'),
    'mientras': ('while', 'MYEHN-trahs'),
    'aunque': ('although / even if', 'AHWN-keh'),
    'si': ('if', 'see'),
    'sí': ('yes', 'see'),
    'no': ('no / not', 'noh'),
    'que': ('that / which', 'keh'),
    'qué': ('what?', 'keh'),
    'cómo': ('how?', 'KOH-moh'),
    'dónde': ('where?', 'DOHN-deh'),
    'cuándo': ('when?', 'KWAHN-doh'),
    'cuánto': ('how much?', 'KWAHN-toh'),
    'cuántos': ('how many?', 'KWAHN-tohs'),
    'quién': ('who?', 'kyehn'),
    'soy': ('I am (identity/origin)', 'soy'),
    'eres': ('you are (identity/origin)', 'EH-rehs'),
    'es': ('is (identity/time)', 'ehs'),
    'somos': ('we are (identity)', 'SOH-mohs'),
    'son': ('are (identity/time)', 'sohn'),
    'era': ('was / used to be', 'EH-rah'),
    'fue': ('was / went (past)', 'fweh'),
    'fuimos': ('we went / were (past)', 'FWEE-mohs'),
    'sea': ('is / be (subjunctive)', 'SEH-ah'),
    'seas': ('you be (subjunctive)', 'SEH-ahs'),
    'fuera': ('were (hypothetical)', 'FWEH-rah'),
    'estoy': ('I am (state/location)', 'ehs-TOY'),
    'estás': ('you are (state/location)', 'ehs-TAHS'),
    'está': ('is (state/location)', 'ehs-TAH'),
    'estamos': ('we are (state/location)', 'ehs-TAH-mohs'),
    'están': ('they are (state/location)', 'ehs-TAHN'),
    'tengo': ('I have', 'TEHN-goh'),
    'tienes': ('you have', 'TYEH-nehs'),
    'tiene': ('has', 'TYEH-neh'),
    'tenemos': ('we have', 'teh-NEH-mohs'),
    'tienen': ('they have', 'TYEH-nehn'),
    'tengas': ('you have (subjunctive)', 'TEHN-gahs'),
    'tuviéramos': ('we had (hypothetical)', 'too-BYEH-rah-mohs'),
    'voy': ('I go / am going', 'boy'),
    'vas': ('you go / are going', 'bahs'),
    'va': ('goes', 'bah'),
    'vamos': ('we go / let\'s go', 'BAH-mohs'),
    'iba': ('used to go / was going', 'EE-bah'),
    'hay': ('there is / there are', 'eye'),
    'hace': ('makes / does / it is (weather)', 'AH-seh'),
    'hago': ('I do / make', 'AH-goh'),
    'hacemos': ('we do / make', 'ah-SEH-mohs'),
    'hacía': ('was (weather/doing)', 'ah-SEE-ah'),
    'haz': ('do! / make! (tú command)', 'ahs'),
    'he': ('I have (auxiliary)', 'eh'),
    'has': ('you have (auxiliary)', 'ahs'),
    'ha': ('has (auxiliary)', 'ah'),
    'hemos': ('we have (auxiliary)', 'EH-mohs'),
    'había': ('had (pluperfect)', 'ah-BEE-ah'),
    'habíamos': ('we had (pluperfect)', 'ah-BEE-ah-mohs'),
    'hubiera': ('had (hypothetical)', 'oo-BYEH-rah'),
    'quisiera': ('I would like (polite)', 'kee-SYEH-rah'),
    'gusta': ('pleases / like (sg.)', 'GOOS-tah'),
    'gustan': ('please / like (pl.)', 'GOOS-tahn'),
    'me': ('me / to me / myself', 'meh'),
    'te': ('you / to you / yourself', 'teh'),
    'se': ('himself / herself / passive', 'seh'),
    'nos': ('us / to us / ourselves', 'nohs'),
    'le': ('to him / to her / to you', 'leh'),
    'les': ('to them / to you all', 'lehs'),
    'llamo': ('I call (me llamo = my name is)', 'YAH-moh'),
    'llama': ('calls (se llama = name is)', 'YAH-mah'),
    'viven': ('they live', 'BEE-behn'),
    'vives': ('you live', 'BEE-behs'),
    'trabajamos': ('we work', 'trah-bah-HAH-mohs'),
    'estudia': ('studies', 'ehs-TOO-dyah'),
    'comemos': ('we eat', 'koh-MEH-mohs'),
    'bebes': ('you drink', 'BEH-behs'),
    'cuesta': ('costs', 'KWEHS-tah'),
    'prefiero': ('I prefer', 'preh-FYEH-roh'),
    'necesito': ('I need', 'neh-seh-SEE-toh'),
    'puedo': ('I can', 'PWEH-doh'),
    'puedes': ('you can', 'PWEH-dehs'),
    'podrías': ('could you (polite)', 'poh-DREE-ahs'),
    'podamos': ('we can (subjunctive)', 'poh-DAH-mohs'),
    'duele': ('hurts (singular)', 'DWEH-leh'),
    'duelen': ('hurt (plural)', 'DWEH-lehn'),
    'creo': ('I think / believe', 'KREH-oh'),
    'pienso': ('I think', 'PYEHN-soh'),
    'espero': ('I hope / wait', 'ehs-PEH-roh'),
    'este': ('this (masc.)', 'EHS-teh'),
    'esta': ('this (fem.)', 'EHS-tah'),
    'ese': ('that (masc.)', 'EH-seh'),
    'esa': ('that (fem.)', 'EH-sah'),
    'todo': ('everything / all', 'TOH-doh'),
    'todos': ('all / every', 'TOH-dohs'),
    'señor': ('sir / Mr.', 'seh-NYOHR'),
    'señora': ('ma\'am / Mrs.', 'seh-NYOH-rah'),
    'amigo': ('friend', 'ah-MEE-goh'),
    'amigos': ('friends', 'ah-MEE-gohs'),
    'español': ('Spanish', 'ehs-pah-NYOHL'),
    'contigo': ('with you', 'kohn-TEE-goh'),
    'conmigo': ('with me', 'kohn-MEE-goh'),
    'demasiado': ('too / excessively', 'deh-mah-SYAH-doh'),
    'nuevo': ('new (masc.)', 'NWEH-boh'),
    'nuevos': ('new (masc. pl.)', 'NWEH-bohs'),
    'grande': ('big / large', 'GRAHN-deh'),
    'pequeño': ('small', 'peh-KEH-nyoh'),
    'mejor': ('better / best', 'meh-HOHR'),
    'cuatro': ('four', 'KWAH-troh'),
    'veinte': ('twenty', 'BAYN-teh'),
    'nueve': ('nine', 'NWEH-beh'),
    'diez': ('ten', 'dyehs'),
    'dos': ('two', 'dohs'),
  };

  void indexVocabulary(List<VocabItem> allVocab) {
    _exactVocab.clear();
    _tokenVocab.clear();
    for (final v in allVocab) {
      final normFull = normalizeKey(v.spanish);
      if (normFull.isNotEmpty) {
        _exactVocab.putIfAbsent(normFull, () => v);
      }
      for (final token in extractWordKeys(v.spanish)) {
        if (!_articlesAndStopWords.contains(token) && token.length >= 3) {
          _tokenVocab.putIfAbsent(token, () => v);
        }
      }
    }
  }

  static String normalizeKey(String raw) {
    return raw
        .toLowerCase()
        .replaceAll(_stripPunct, '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static List<String> extractWordKeys(String spanishText) {
    final cleaned = normalizeKey(spanishText);
    if (cleaned.isEmpty) return const [];
    return cleaned
        .split(' ')
        .where((w) => w.isNotEmpty)
        .toList(growable: false);
  }

  /// Returns whether a Spanish token is a meaningful vocabulary word that can
  /// be marked as a "NEW WORD" if not yet in `seenWordKeys`.
  bool isHighlightableVocabToken(String token, {Set<String>? lessonVocabKeys}) {
    final key = normalizeKey(token);
    if (key.length < 3 || _articlesAndStopWords.contains(key)) return false;
    if (lessonVocabKeys != null && lessonVocabKeys.contains(key)) return true;
    return _exactVocab.containsKey(key) || _tokenVocab.containsKey(key);
  }

  /// Looks up a clean English meaning + simple phonetic hint for any tapped
  /// Spanish word or phrase. Never returns null for known Spanish tokens.
  WordHintInfo lookup(String rawSpanish) {
    final cleanDisplay = rawSpanish.replaceAll(_stripPunct, '').trim();
    final key = normalizeKey(rawSpanish);

    // 1. Exact curriculum vocabulary match
    final exact = _exactVocab[key];
    if (exact != null) {
      return WordHintInfo(
        spanish: exact.spanish,
        english: exact.english,
        phonetic: exact.pronunciation.isNotEmpty
            ? exact.pronunciation
            : simplePhonetic(exact.spanish),
        vocabId: exact.id,
        isCurriculumVocab: true,
      );
    }

    // 2. Built-in high-frequency Spanish lexicon
    final core = _coreLexicon[key];
    if (core != null) {
      return WordHintInfo(
        spanish: cleanDisplay.isEmpty ? rawSpanish : cleanDisplay,
        english: core.$1,
        phonetic: core.$2,
        isCurriculumVocab: _tokenVocab.containsKey(key),
      );
    }

    // 3. Token match inside a curriculum vocabulary phrase (e.g. "manzanas" -> "la manzana")
    final tokenMatch = _tokenVocab[key] ?? _stemMatch(key);
    if (tokenMatch != null) {
      return WordHintInfo(
        spanish: cleanDisplay.isEmpty ? rawSpanish : cleanDisplay,
        english: tokenMatch.english,
        phonetic: tokenMatch.pronunciation.isNotEmpty
            ? tokenMatch.pronunciation
            : simplePhonetic(cleanDisplay),
        vocabId: tokenMatch.id,
        isCurriculumVocab: true,
      );
    }

    // 4. Graceful phonetic fallback for proper nouns or inflected forms
    return WordHintInfo(
      spanish: cleanDisplay.isEmpty ? rawSpanish : cleanDisplay,
      english: 'Tap 🔊 to hear this Spanish word in context',
      phonetic: simplePhonetic(cleanDisplay.isEmpty ? rawSpanish : cleanDisplay),
    );
  }

  VocabItem? _stemMatch(String key) {
    if (key.length < 4) return null;
    // Strip plural -s / -es or feminine -a/-o swaps
    final candidates = <String>[
      if (key.endsWith('es')) key.substring(0, key.length - 2),
      if (key.endsWith('s')) key.substring(0, key.length - 1),
      if (key.endsWith('a')) '${key.substring(0, key.length - 1)}o',
      if (key.endsWith('as')) '${key.substring(0, key.length - 2)}o',
    ];
    for (final c in candidates) {
      if (_exactVocab.containsKey(c)) return _exactVocab[c];
      if (_tokenVocab.containsKey(c)) return _tokenVocab[c];
    }
    return null;
  }

  /// Generates a friendly English-speaker phonetic hint for any Spanish word.
  static String simplePhonetic(String spanish) {
    var s = spanish.toLowerCase().replaceAll(_stripPunct, '').trim();
    if (s.isEmpty) return '';
    s = s
        .replaceAll('ll', 'y')
        .replaceAll('ñ', 'ny')
        .replaceAll('qu', 'k')
        .replaceAll('j', 'h')
        .replaceAll('ge', 'heh')
        .replaceAll('gi', 'hee')
        .replaceAll('ce', 'seh')
        .replaceAll('ci', 'see')
        .replaceAll('z', 's')
        .replaceAll('ch', 'ch')
        .replaceAll(RegExp(r'(^|\s)h'), r'$1');
    return s;
  }
}
