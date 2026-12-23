class AnswerCheckResult {
  final bool isCorrect;
  final bool accentWarning;
  final String? matchedTarget;

  const AnswerCheckResult({
    required this.isCorrect,
    this.accentWarning = false,
    this.matchedTarget,
  });
}

class AnswerChecker {
  static const Map<String, String> _accentMap = {
    'á': 'a',
    'é': 'e',
    'í': 'i',
    'ó': 'o',
    'ú': 'u',
    'ü': 'u',
    'ñ': 'n',
  };

  static String normalize(String input, {bool stripAccents = false}) {
    var s = input.toLowerCase().trim();
    // Remove Spanish/English punctuation that doesn't change meaning
    s = s.replaceAll(RegExp(r'[¿?¡!.,;:"""()\[\]]'), '');
    s = s.replaceAll("'", '');
    s = s.replaceAll('’', '');
    s = s.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (stripAccents) {
      final buffer = StringBuffer();
      for (final rune in s.runes) {
        final ch = String.fromCharCode(rune);
        buffer.write(_accentMap[ch] ?? ch);
      }
      s = buffer.toString();
    }
    return s;
  }

  static AnswerCheckResult check({
    required String userAnswer,
    required String correctAnswer,
    List<String> acceptedAnswers = const [],
  }) {
    final targets = <String>[correctAnswer, ...acceptedAnswers];
    final normUserExact = normalize(userAnswer, stripAccents: false);
    if (normUserExact.isEmpty) {
      return const AnswerCheckResult(isCorrect: false);
    }

    for (final target in targets) {
      if (normUserExact == normalize(target, stripAccents: false)) {
        return AnswerCheckResult(
          isCorrect: true,
          accentWarning: false,
          matchedTarget: target,
        );
      }
    }

    // Check accent-forgiving match so beginners aren't harshly failed for a missing tilde
    final normUserNoAccent = normalize(userAnswer, stripAccents: true);
    for (final target in targets) {
      if (normUserNoAccent == normalize(target, stripAccents: true)) {
        return AnswerCheckResult(
          isCorrect: true,
          accentWarning: true,
          matchedTarget: target,
        );
      }
    }

    return const AnswerCheckResult(isCorrect: false);
  }

  /// Fuzzy similarity score (0.0 .. 1.0) for speech recognition drills
  static double speechSimilarity(String spoken, String target) {
    final a = normalize(spoken, stripAccents: true);
    final b = normalize(target, stripAccents: true);
    if (a.isEmpty || b.isEmpty) return 0.0;
    if (a == b) return 1.0;

    final aWords = a.split(' ').toSet();
    final bWords = b.split(' ').toSet();
    final overlap = aWords.intersection(bWords).length;
    final union = aWords.union(bWords).length;
    return union == 0 ? 0.0 : overlap / union;
  }
}
