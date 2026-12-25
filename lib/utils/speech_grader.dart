import 'dart:math' as math;

enum WordMatchStatus {
  /// Not matched yet while user is still speaking.
  pending,

  /// Matched in real time (or final decode) — highlighted emerald green.
  matched,

  /// Missed after utterance finished — highlighted soft amber.
  missed,
}

class SpeechWordMatch {
  final int index;
  final String displayWord;
  final String normalizedWord;
  final WordMatchStatus status;

  const SpeechWordMatch({
    required this.index,
    required this.displayWord,
    required this.normalizedWord,
    required this.status,
  });
}

class SpeechGradeResult {
  final List<SpeechWordMatch> words;
  final int matchedCount;
  final int totalWords;
  final double matchRatio;
  final bool passed;
  final double passThreshold;
  final String normalizedTranscript;

  const SpeechGradeResult({
    required this.words,
    required this.matchedCount,
    required this.totalWords,
    required this.matchRatio,
    required this.passed,
    required this.passThreshold,
    required this.normalizedTranscript,
  });

  int get percentScore => (matchRatio * 100).round();
}

/// Multilingual Unicode-aware speech transcript matcher for LILON.
///
/// Supports Latin scripts (Spanish, English), Devanagari (Nepali, Hindi,
/// Tamang, Nepal Bhasa, Maithili, etc.), and CJK (Mandarin Chinese),
/// stripping language-specific punctuation while preserving Unicode scripts
/// and applying learner-friendly fuzzy word-level matching (~80% threshold).
///
/// IMPORTANT: This performs ASR word-level transcript matching, NOT phoneme
/// pronunciation scoring.
class SpeechGrader {
  static const double defaultPassThreshold = 0.80;

  static const Map<String, String> _latinAccentMap = {
    'á': 'a',
    'é': 'e',
    'í': 'i',
    'ó': 'o',
    'ú': 'u',
    'ü': 'u',
    'ñ': 'n',
    'à': 'a',
    'è': 'e',
    'ì': 'i',
    'ò': 'o',
    'ù': 'u',
  };

  /// Unicode-aware normalization preserving Devanagari, CJK, and Latin words
  /// while folding Latin diacritics and stripping punctuation:
  /// - "¿Cómo estás?" -> "como estas"
  /// - "नमस्ते, तपाईंलाई कस्तो छ?" -> "नमस्ते तपाईंलाई कस्तो छ"
  static String normalize(String input) {
    final lower = input.toLowerCase().trim();
    if (lower.isEmpty) return '';

    final stripped = StringBuffer();
    for (final rune in lower.runes) {
      final ch = String.fromCharCode(rune);
      stripped.write(_latinAccentMap[ch] ?? ch);
    }

    // Keep Unicode letters, combining marks (Devanagari matras/halant!),
    // digits, and whitespace; strip punctuation including danda (।/॥) & CJK marks.
    return stripped
        .toString()
        .replaceAll(
          RegExp(r'[^\p{L}\p{M}\p{N}\s]', unicode: true),
          ' ',
        )
        .replaceAll(RegExp(r'[।॥।]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static List<String> tokenizeNormalized(String input) {
    final norm = normalize(input);
    if (norm.isEmpty) return const [];
    return norm.split(' ').where((t) => t.isNotEmpty).toList();
  }

  /// Spanish/Latin phonetic skeleton for learner-friendly fuzzy matching.
  /// For non-Latin scripts (Devanagari / CJK), returns the normalized word intact.
  static String spanishPhoneticSkeleton(String normalizedWord) {
    var w = normalize(normalizedWord);
    if (w.isEmpty) return '';

    final isLatin = RegExp(r'^[a-z0-9]+$').hasMatch(w);
    if (!isLatin) return w;

    w = w.replaceAll('ch', 'X');
    w = w.replaceAll('h', '');
    w = w.replaceAll('X', 'ch');

    w = w.replaceAll('v', 'b');
    w = w.replaceAll('ll', 'y');
    w = w.replaceAll('qu', 'k');
    w = w.replaceAll('ce', 'se');
    w = w.replaceAll('ci', 'si');
    w = w.replaceAll('z', 's');
    w = w.replaceAll('ge', 'je');
    w = w.replaceAll('gi', 'ji');
    w = w.replaceAll('rr', 'r');
    return w;
  }

  /// Computes Levenshtein edit distance on Unicode codepoints.
  static int editDistance(String a, String b) {
    if (a == b) return 0;
    final ra = a.runes.toList();
    final rb = b.runes.toList();
    if (ra.isEmpty) return rb.length;
    if (rb.isEmpty) return ra.length;

    final prev = List<int>.generate(rb.length + 1, (j) => j);
    final curr = List<int>.filled(rb.length + 1, 0);

    for (int i = 1; i <= ra.length; i++) {
      curr[0] = i;
      final ca = ra[i - 1];
      for (int j = 1; j <= rb.length; j++) {
        final cost = ca == rb[j - 1] ? 0 : 1;
        curr[j] = math.min(
          math.min(curr[j - 1] + 1, prev[j] + 1),
          prev[j - 1] + cost,
        );
      }
      for (int j = 0; j <= rb.length; j++) {
        prev[j] = curr[j];
      }
    }
    return prev[rb.length];
  }

  static bool wordsMatch(String spokenWord, String targetWord) {
    final s = normalize(spokenWord);
    final t = normalize(targetWord);
    if (s.isEmpty || t.isEmpty) return false;
    if (s == t) return true;

    final ps = spanishPhoneticSkeleton(s);
    final pt = spanishPhoneticSkeleton(t);
    if (ps.isNotEmpty && ps == pt) return true;

    final maxLen = math.max(ps.runes.length, pt.runes.length);
    if (maxLen >= 4) {
      final dist = editDistance(ps, pt);
      if (maxLen >= 9 && dist <= 2) return true;
      if (maxLen >= 4 && dist <= 1) return true;
    }

    return false;
  }

  static SpeechGradeResult grade({
    required String transcript,
    required String targetSentence,
    bool isFinal = false,
    double passThreshold = defaultPassThreshold,
  }) {
    final displayTokens = targetSentence
        .trim()
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList();

    final spokenTokens = tokenizeNormalized(transcript);
    final usedSpokenIndices = <int>{};

    final matches = <SpeechWordMatch>[];
    int scoreableTotal = 0;
    int matchedCount = 0;
    int searchCursor = 0;

    for (int i = 0; i < displayTokens.length; i++) {
      final raw = displayTokens[i];
      final norm = normalize(raw);

      if (norm.isEmpty) {
        matches.add(
          SpeechWordMatch(
            index: i,
            displayWord: raw,
            normalizedWord: '',
            status: WordMatchStatus.pending,
          ),
        );
        continue;
      }

      scoreableTotal++;
      int? foundIdx;

      for (int j = searchCursor; j < spokenTokens.length; j++) {
        if (!usedSpokenIndices.contains(j) &&
            wordsMatch(spokenTokens[j], norm)) {
          foundIdx = j;
          break;
        }
      }

      if (foundIdx == null) {
        for (int j = 0; j < searchCursor && j < spokenTokens.length; j++) {
          if (!usedSpokenIndices.contains(j) &&
              wordsMatch(spokenTokens[j], norm)) {
            foundIdx = j;
            break;
          }
        }
      }

      if (foundIdx == null && spokenTokens.length >= 2) {
        for (int j = 0; j < spokenTokens.length - 1; j++) {
          if (usedSpokenIndices.contains(j) ||
              usedSpokenIndices.contains(j + 1)) {
            continue;
          }
          final merged = '${spokenTokens[j]}${spokenTokens[j + 1]}';
          if (wordsMatch(merged, norm)) {
            usedSpokenIndices.add(j);
            usedSpokenIndices.add(j + 1);
            foundIdx = j + 1;
            break;
          }
        }
      }

      if (foundIdx != null) {
        usedSpokenIndices.add(foundIdx);
        if (foundIdx >= searchCursor) {
          searchCursor = foundIdx + 1;
        }
        matchedCount++;
        matches.add(
          SpeechWordMatch(
            index: i,
            displayWord: raw,
            normalizedWord: norm,
            status: WordMatchStatus.matched,
          ),
        );
      } else {
        matches.add(
          SpeechWordMatch(
            index: i,
            displayWord: raw,
            normalizedWord: norm,
            status: isFinal ? WordMatchStatus.missed : WordMatchStatus.pending,
          ),
        );
      }
    }

    final ratio = scoreableTotal == 0 ? 0.0 : matchedCount / scoreableTotal;
    final passed = scoreableTotal > 0 && (ratio + 1e-9) >= passThreshold;

    return SpeechGradeResult(
      words: matches,
      matchedCount: matchedCount,
      totalWords: scoreableTotal,
      matchRatio: ratio,
      passed: passed,
      passThreshold: passThreshold,
      normalizedTranscript: spokenTokens.join(' '),
    );
  }
}
