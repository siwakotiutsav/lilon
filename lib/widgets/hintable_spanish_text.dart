import 'package:material_ui/material_ui.dart';

import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/word_hint_lookup.dart';

/// Displays a Spanish prompt or sentence where every word is tappable to reveal
/// an inline Duolingo-style meaning + phonetic + audio popover (zero penalty).
/// Words not yet in SQLite `seen_words` are highlighted with a subtle dotted
/// underline, gold-purple tint, and a compact "NEW WORD" badge.
class HintableSpanishText extends StatefulWidget {
  final String text;
  final AppState appState;
  final Set<String>? lessonVocabKeys;
  final TextStyle? textStyle;
  final VoidCallback? onHintOpened;

  const HintableSpanishText({
    super.key,
    required this.text,
    required this.appState,
    this.lessonVocabKeys,
    this.textStyle,
    this.onHintOpened,
  });

  @override
  State<HintableSpanishText> createState() => _HintableSpanishTextState();
}

class _HintableSpanishTextState extends State<HintableSpanishText> {
  WordHintInfo? _activeHint;
  bool _activeIsNew = false;

  bool _isTokenNew(String token) {
    final lookup = widget.appState.wordHints;
    if (!lookup.isHighlightableVocabToken(
      token,
      lessonVocabKeys: widget.lessonVocabKeys,
    )) {
      return false;
    }
    return !widget.appState.isWordSeen(token);
  }

  void _onTapToken(String token, bool isNew) {
    widget.appState.hapticLight();
    final hint = widget.appState.wordHints.lookup(token);
    widget.appState.dismissHintNudge();
    widget.onHintOpened?.call();

    setState(() {
      if (_activeHint != null && _activeHint!.spanish == hint.spanish) {
        _activeHint = null;
      } else {
        _activeHint = hint;
        _activeIsNew = isNew;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = widget.text
        .trim()
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList();
    final hasNewWord = tokens.any(_isTokenNew);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseStyle = widget.textStyle ??
        const TextStyle(
          fontWeight: FontWeight.w800,
          fontSize: 20,
          height: 1.35,
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (hasNewWord)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    AppColors.purple.withValues(alpha: isDark ? 0.34 : 0.20),
                    AppColors.gold.withValues(alpha: isDark ? 0.32 : 0.24),
                  ],
                ),
                borderRadius: BorderRadius.circular(9),
                border: Border.all(
                  color: AppColors.purple.withValues(alpha: 0.55),
                ),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.auto_awesome_rounded,
                    size: 13,
                    color: AppColors.purpleDark,
                  ),
                  SizedBox(width: 4),
                  Text(
                    'NEW WORD',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.6,
                      color: AppColors.purpleDark,
                    ),
                  ),
                ],
              ),
            ),
          ),

        // Tappable Spanish words with dotted underline on new / hintable words
        Wrap(
          spacing: 6,
          runSpacing: 8,
          children: tokens.map((token) {
            final isNew = _isTokenNew(token);
            final isSelected = _activeHint != null &&
                WordHintLookup.normalizeKey(_activeHint!.spanish) ==
                    WordHintLookup.normalizeKey(token);

            final accentColor = isNew
                ? (isDark ? const Color(0xFFD8B4FE) : const Color(0xFF7C3AED))
                : Theme.of(context).colorScheme.onSurface;

            return GestureDetector(
              onTap: () => _onTapToken(token, isNew),
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: isNew ? 6 : 2,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: isSelected
                      ? AppColors.purple.withValues(alpha: isDark ? 0.32 : 0.18)
                      : (isNew
                          ? AppColors.gold.withValues(
                              alpha: isDark ? 0.18 : 0.20,
                            )
                          : Colors.transparent),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      token,
                      style: baseStyle.copyWith(color: accentColor),
                    ),
                    const SizedBox(height: 1),
                    CustomPaint(
                      size: Size((token.length * 8.0).clamp(18.0, 96.0), 2),
                      painter: _DottedLinePainter(
                        color: isNew
                            ? (isDark
                                ? const Color(0xFFFBBF24)
                                : const Color(0xFF8B5CF6))
                            : Theme.of(context)
                                .colorScheme
                                .outline
                                .withValues(alpha: 0.7),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        ),

        // One-time friendly nudge before first hint tap
        if (hasNewWord && !widget.appState.profile.hintNudgeDismissed)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              children: [
                const Icon(
                  Icons.touch_app_rounded,
                  size: 14,
                  color: AppColors.purpleDark,
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    'Tap any highlighted word for a hint',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: isDark
                          ? const Color(0xFFD8B4FE)
                          : AppColors.purpleDark,
                    ),
                  ),
                ),
              ],
            ),
          ),

        // Inline zero-penalty hint popover card
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          child: _activeHint == null
              ? const SizedBox.shrink()
              : Padding(
                  key: ValueKey('hint_${_activeHint!.spanish}'),
                  padding: const EdgeInsets.only(top: 10),
                  child: WordHintTooltipCard(
                    hint: _activeHint!,
                    isNewWord: _activeIsNew,
                    onSpeak: () => widget.appState.speakTargetText(
                      _activeHint!.spanish,
                      source: 'hint',
                    ),
                    onClose: () => setState(() => _activeHint = null),
                  ),
                ),
        ),
      ],
    );
  }
}

/// Clean inline/modal tooltip card displaying English meaning, phonetic guide,
/// and a tiny speaker button for instant offline TTS (zero penalty).
class WordHintTooltipCard extends StatelessWidget {
  final WordHintInfo hint;
  final bool isNewWord;
  final VoidCallback onSpeak;
  final VoidCallback? onClose;

  const WordHintTooltipCard({
    super.key,
    required this.hint,
    required this.isNewWord,
    required this.onSpeak,
    this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF23283D) : const Color(0xFFFAF5FF),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isNewWord
              ? AppColors.purple
              : AppColors.sky.withValues(alpha: 0.65),
          width: 1.8,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.06),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          IconButton.filledTonal(
            tooltip: 'Hear pronunciation',
            onPressed: onSpeak,
            icon: const Icon(
              Icons.volume_up_rounded,
              color: AppColors.sky,
              size: 20,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        hint.spanish,
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 15.5,
                        ),
                      ),
                    ),
                    if (isNewWord) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.gold.withValues(alpha: 0.28),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          'NEW',
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w900,
                            color: AppColors.goldDark,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  hint.english,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: isDark
                        ? const Color(0xFFE9D5FF)
                        : AppColors.purpleDark,
                  ),
                ),
                if (hint.phonetic.isNotEmpty)
                  Text(
                    'Say: /${hint.phonetic}/',
                    style: Theme.of(context)
                        .textTheme
                        .bodyMedium
                        ?.copyWith(fontSize: 12),
                  ),
              ],
            ),
          ),
          if (onClose != null)
            IconButton(
              icon: const Icon(Icons.close_rounded, size: 18),
              onPressed: onClose,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
            ),
        ],
      ),
    );
  }
}

class _DottedLinePainter extends CustomPainter {
  final Color color;

  const _DottedLinePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;
    double x = 1;
    while (x < size.width) {
      canvas.drawLine(Offset(x, 1), Offset(x + 2, 1), p);
      x += 5.5;
    }
  }

  @override
  bool shouldRepaint(covariant _DottedLinePainter oldDelegate) =>
      oldDelegate.color != color;
}
