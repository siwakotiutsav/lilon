/// Devanagari -> Piper IPA phoneme mapper tailored directly to the official
/// `k2-fsa/sherpa-onnx` Nepali Piper VITS voice (`vits-piper-ne_NP-chitwan-medium`
/// and `vits-piper-ne_NP-google-medium` `tokens.txt`).
///
/// Why this exists:
/// `sherpa_onnx` v2.0+ removed GPL `espeak-ng-data` (`dataDir` is ignored).
/// Instead, `OfflineTtsGenerationConfig(phonemeCodepoints: [...])` accepts
/// pre-phonemized IPA Unicode codepoints directly, enabling 100% offline,
/// zero-GPL neural Nepali speech synthesis on Android CPU.
class NepaliDevanagariPhonemizer {
  static const Map<String, String> _independentVowels = {
    'अ': 'ʌ',
    'आ': 'a',
    'इ': 'i',
    'ई': 'iː',
    'उ': 'u',
    'ऊ': 'uː',
    'ऋ': 'ri',
    'ए': 'e',
    'ऐ': 'ʌi',
    'ओ': 'o',
    'औ': 'ʌu',
  };

  static const Map<String, String> _matras = {
    'ा': 'a',
    'ि': 'i',
    'ी': 'iː',
    'ु': 'u',
    'ू': 'uː',
    'ृ': 'ri',
    'े': 'e',
    'ै': 'ʌi',
    'ो': 'o',
    'ौ': 'ʌu',
  };

  static const Map<String, String> _consonants = {
    'क': 'k',
    'ख': 'kʰ',
    'ग': 'ɡ',
    'घ': 'ɡɦ',
    'ङ': 'ŋ',
    'च': 'tʃ',
    'छ': 'tʃʰ',
    'ज': 'dʒ',
    'झ': 'dʒɦ',
    'ञ': 'ɲ',
    'ट': 'ʈ',
    'ठ': 'ʈʰ',
    'ड': 'ɖ',
    'ढ': 'ɖɦ',
    'ण': 'ɳ',
    'त': 't̪',
    'थ': 't̪ʰ',
    'द': 'd̪',
    'ध': 'd̪ɦ',
    'न': 'n',
    'प': 'p',
    'फ': 'pʰ',
    'ब': 'b',
    'भ': 'bɦ',
    'म': 'm',
    'य': 'j',
    'र': 'ɾ',
    'ल': 'l',
    'व': 'w',
    'श': 's',
    'ष': 's',
    'स': 's',
    'ह': 'ɦ',
  };

  static const Map<String, String> _digits = {
    '०': 'सुन्य',
    '१': 'एक',
    '२': 'दुई',
    '३': 'तीन',
    '४': 'चार',
    '५': 'पाँच',
    '६': 'छ',
    '७': 'सात',
    '८': 'आठ',
    '९': 'नौ',
  };

  static const String _virama = '्';
  static const String _chandrabindu = 'ँ';
  static const String _anusvara = 'ं';
  static const String _visarga = 'ः';

  /// Converts a Nepali Devanagari string into IPA compatible with
  /// `vits-piper-ne_NP-chitwan-medium/tokens.txt`.
  static String toIpa(String input) {
    final normalized = _expandDigits(input.trim());
    if (normalized.isEmpty) return '';

    final words = normalized.split(RegExp(r'\s+'));
    final ipaWords = <String>[];
    for (final rawWord in words) {
      final w = _phonemizeWord(rawWord);
      if (w.isNotEmpty) ipaWords.add(w);
    }
    return ipaWords.join(' ').trim();
  }

  /// Produces `List<List<int>>` Unicode codepoints ready for
  /// `OfflineTtsGenerationConfig(phonemeCodepoints: ...)`.
  /// Splits on Devanagari danda `।`, `?`, `!`, `.` into clean sentences.
  static List<List<int>> toCodepointSentences(String input) {
    final segments = input
        .split(RegExp(r'[।?!.]+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    if (segments.isEmpty) return const [];

    final sentences = <List<int>>[];
    for (final seg in segments) {
      final ipa = toIpa(seg);
      if (ipa.isEmpty) continue;
      final cps = ipa.runes.toList(growable: false);
      if (cps.isNotEmpty) {
        sentences.add(cps);
      }
    }
    return sentences;
  }

  static String _expandDigits(String text) {
    final buf = StringBuffer();
    for (final rune in text.runes) {
      final ch = String.fromCharCode(rune);
      if (_digits.containsKey(ch)) {
        buf.write(' ${_digits[ch]} ');
      } else {
        buf.write(ch);
      }
    }
    return buf.toString();
  }

  static String _phonemizeWord(String word) {
    // Strip trailing/leading punctuation but keep internal commas
    final chars = word.runes.map((r) => String.fromCharCode(r)).toList();
    final out = StringBuffer();

    // Count Devanagari consonants to apply natural Nepali final-schwa deletion
    // on polysyllabic words (e.g. घर -> gɦʌɾ instead of gɦʌɾʌ, नमस्ते -> nʌmʌst̪e).
    int consonantCount = 0;
    for (final ch in chars) {
      if (_consonants.containsKey(ch)) consonantCount++;
    }

    int i = 0;
    while (i < chars.length) {
      final ch = chars[i];

      if (ch == '।' || ch == '.') {
        out.write('.');
        i++;
        continue;
      }
      if (ch == ',' || ch == '?' || ch == '!' || ch == '-' || ch == ';') {
        out.write(ch);
        i++;
        continue;
      }

      // Independent vowel
      if (_independentVowels.containsKey(ch)) {
        out.write(_independentVowels[ch]);
        i++;
        if (i < chars.length &&
            (chars[i] == _chandrabindu || chars[i] == _anusvara)) {
          out.write('\u0303'); // combining tilde nasalization (token 141)
          i++;
        }
        continue;
      }

      // Consonant
      if (_consonants.containsKey(ch)) {
        final ipaC = _consonants[ch]!;
        final next = (i + 1 < chars.length) ? chars[i + 1] : null;

        if (next == _virama) {
          // Explicit conjunct / halant -> suppress inherent schwa
          out.write(ipaC);
          i += 2;
          continue;
        }

        if (next != null && _matras.containsKey(next)) {
          out.write(ipaC);
          out.write(_matras[next]);
          i += 2;
          if (i < chars.length &&
              (chars[i] == _chandrabindu || chars[i] == _anusvara)) {
            out.write('\u0303');
            i++;
          }
          continue;
        }

        if (next == _chandrabindu || next == _anusvara) {
          out.write(ipaC);
          out.write('ʌ\u0303');
          i += 2;
          continue;
        }

        if (next == _visarga) {
          out.write(ipaC);
          out.write('ʌɦ');
          i += 2;
          continue;
        }

        // Bare consonant with inherent schwa 'ʌ' — apply Nepali word-final
        // schwa deletion if this is the final consonant of a 2+ consonant word
        // and not preceded by a halant cluster.
        final isLastLetter = _isWordFinalConsonant(chars, i);
        final prevWasVirama = i >= 1 && chars[i - 1] == _virama;
        out.write(ipaC);
        if (!isLastLetter || consonantCount <= 1 || prevWasVirama) {
          out.write('ʌ');
        }
        i++;
        continue;
      }

      // Standalone nasal/punctuation fallback (or Latin letters if present)
      if (ch == _chandrabindu || ch == _anusvara) {
        out.write('\u0303');
      } else if (RegExp(r'[a-zA-Z]').hasMatch(ch)) {
        out.write(ch.toLowerCase());
      }
      i++;
    }

    return out.toString();
  }

  static bool _isWordFinalConsonant(List<String> chars, int idx) {
    for (int j = idx + 1; j < chars.length; j++) {
      final c = chars[j];
      if (_consonants.containsKey(c) ||
          _independentVowels.containsKey(c) ||
          _matras.containsKey(c)) {
        return false;
      }
    }
    return true;
  }
}
