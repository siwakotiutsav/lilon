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

/// Normalizes Spanish utterances (accents, punctuation, case), highlights
/// matched target words in real time, and grades with learner-friendly fuzzy
/// word-level matching (default 80% pass threshold).
class SpeechGrader {
  static const double defaultPassThreshold = 0.80;

  static const Map<String, String> _accentMap = {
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

  /// Normalizes accents, punctuation, and casing:
  /// e.g. "¿Cómo estás?" -> "como estas"
  static String normalize(String input) {
    final lower = input.toLowerCase().trim();
    if (lower.isEmpty) return '';

    final stripped = StringBuffer();
    for (final rune in lower.runes) {
      final ch = String.fromCharCode(rune);
      stripped.write(_accentMap[ch] ?? ch);
    }

    return stripped
        .toString()
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  /// Splits normalized text into individual word tokens.
  static List<String> tokenizeNormalized(String input) {
    final norm = normalize(input);
    if (norm.isEmpty) return const [];
    return norm.split(' ').where((t) => t.isNotEmpty).toList();
  }

  /// Produces a Spanish-aware phonetic skeleton so minor learner pronunciation
  /// or Whisper homophone variations (e.g. silent h, b/v, s/z/ce/ci, ll/y)
  /// are recognized fairly without passing completely different words.
  static String spanishPhoneticSkeleton(String normalizedWord) {
    var w = normalize(normalizedWord);
    if (w.isEmpty) return '';

    // Silent 'h' unless preceded by 'c' ('ch')
    w = w.replaceAll('ch', 'X');
    w = w.replaceAll('h', '');
    w = w.replaceAll('X', 'ch');

    // Spanish b/v merger, ll/y yeismo, seseo (z/ce/ci -> s), qu -> k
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

  /// Computes Levenshtein edit distance between two short strings.
  static int editDistance(String a, String b) {
    if (a == b) return 0;
    if (a.isEmpty) return b.length;
    if (b.isEmpty) return a.length;

    final prev = List<int>.generate(b.length + 1, (j) => j);
    final curr = List<int>.filled(b.length + 1, 0);

    for (int i = 1; i <= a.length; i++) {
      curr[0] = i;
      final ca = a.codeUnitAt(i - 1);
      for (int j = 1; j <= b.length; j++) {
        final cost = ca == b.codeUnitAt(j - 1) ? 0 : 1;
        curr[j] = math.min(
          math.min(curr[j - 1] + 1, prev[j] + 1),
          prev[j - 1] + cost,
        );
      }
      for (int j = 0; j <= b.length; j++) {
        prev[j] = curr[j];
      }
    }
    return prev[b.length];
  }

  /// Returns true when [spokenWord] is an acceptable match for [targetWord].
  static bool wordsMatch(String spokenWord, String targetWord) {
    final s = normalize(spokenWord);
    final t = normalize(targetWord);
    if (s.isEmpty || t.isEmpty) return false;
    if (s == t) return true;

    // Phonetic equivalence (e.g. "ola" == "hola", "baca" == "vaca", "yama" == "llama")
    final ps = spanishPhoneticSkeleton(s);
    final pt = spanishPhoneticSkeleton(t);
    if (ps.isNotEmpty && ps == pt) return true;

    // Allow minor inflection / phonetic slips for longer words
    final maxLen = math.max(s.length, t.length);
    if (maxLen >= 4) {
      final dist = editDistance(ps, pt);
      if (maxLen >= 9 && dist <= 2) return true;
      if (maxLen >= 4 && dist <= 1) return true;
    }

    return false;
  }

  /// Grades [transcript] against [targetSentence], returning per-word statuses
  /// for real-time green highlighting and a fuzzy word-level pass decision.
  ///
  /// When [isFinal] is false (live partial decode), unmatched words remain
  /// [WordMatchStatus.pending]. When [isFinal] is true, unmatched words become
  /// [WordMatchStatus.missed].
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

    // Track last matched spoken position to gently prefer in-order matches
    // while still tolerating minor pauses/repeats.
    int searchCursor = 0;

    for (int i = 0; i < displayTokens.length; i++) {
      final raw = displayTokens[i];
      final norm = normalize(raw);

      if (norm.isEmpty) {
        // Pure punctuation token (e.g. standalone "¿")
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

      // 1. Prefer matching at or after searchCursor (preserves word order)
      for (int j = searchCursor; j < spokenTokens.length; j++) {
        if (!usedSpokenIndices.contains(j) &&
            wordsMatch(spokenTokens[j], norm)) {
          foundIdx = j;
          break;
        }
      }

      // 2. Fallback: look earlier in the transcript if Whisper re-ordered a word
      if (foundIdx == null) {
        for (int j = 0; j < searchCursor && j < spokenTokens.length; j++) {
          if (!usedSpokenIndices.contains(j) &&
              wordsMatch(spokenTokens[j], norm)) {
            foundIdx = j;
            break;
          }
        }
      }

      // 3. Compound/split tolerance: check if two adjacent spoken tokens merge
      // into the target word (e.g., "por que" -> "porque", "a dios" -> "adios")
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
    // Allow tiny floating-point epsilon so 4/5 = 0.80 always satisfies >= 0.80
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
