import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/curriculum_models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/answer_checker.dart';
import '../utils/responsive_layout.dart';
import '../widgets/community_attribution_bar.dart';
import '../widgets/community_voice_banner.dart';
import '../widgets/mascot_avatar.dart';
import '../widgets/pulsing_audio_button.dart';
import '../widgets/spanish_accent_bar.dart';
import '../widgets/speaking_exercise_panel.dart';
import '../widgets/tactile_button.dart';
import 'contributor_studio_screen.dart';
import 'pronunciation_screen.dart';
import 'tutor_screen.dart';

class PracticeScreen extends StatelessWidget {
  final AppState appState;

  const PracticeScreen({super.key, required this.appState});

  @override
  Widget build(BuildContext context) {
    final dueCount = appState.dueSrsCount;
    final totalTables = appState.curriculum.allConjugationTables.length;

    final cards = <Widget>[
      // 0. LILON Retrieval-Grounded AI Language Tutor
      _PracticeCard(
        title: appState.strings.t('ai_tutor_title'),
        subtitle: appState.strings.t('ai_tutor_sub'),
        badge: 'VERIFIED ONLY',
        color: AppColors.teal,
        icon: Icons.auto_awesome_rounded,
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => TutorScreen(appState: appState),
          ),
        ),
      ),

      // 1. SRS Weak-Word Review
      _PracticeCard(
        title: 'SRS Weak-Word Review',
        subtitle: dueCount > 0
            ? '$dueCount words due for spaced-repetition review right now.'
            : 'Review vocabulary from A1–C1 to build your SRS memory queue.',
        badge: dueCount > 0 ? '$dueCount DUE' : 'SMART QUEUE',
        color: AppColors.emerald,
        icon: Icons.psychology_rounded,
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => SrsQuizScreen(appState: appState),
          ),
        ),
      ),

      // 2. Listening & Speaking Drills (Gopi-guided, respects verified speech capabilities!)
      _PracticeCard(
        title: 'Listening & Speaking Drills',
        subtitle: (appState.isActiveLanguageTtsSupported ||
                appState.isActiveLanguageAsrSupported)
            ? 'Gopi guides reference playback (0.75x–1.25x), record & replay comparison, and offline Whisper for ${appState.activeCourse.name}.'
            : 'Pronunciation audio is not available for ${appState.activeCourse.name} (${appState.activeDialect.name}) yet.',
        badge: appState.isActiveLanguageAsrSupported
            ? 'GOPI • WHISPER + AUDIO'
            : (appState.isActiveLanguageTtsSupported
                ? 'GOPI • LISTEN & COMPARE'
                : 'AUDIO UNAVAILABLE'),
        color: (appState.isActiveLanguageTtsSupported ||
                appState.isActiveLanguageAsrSupported)
            ? AppColors.sky
            : AppColors.lightSubtext,
        icon: Icons.hearing_rounded,
        onTap: () {
          if (!appState.isActiveLanguageAsrSupported &&
              !appState.isActiveLanguageTtsSupported) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Pronunciation audio is not available for ${appState.activeCourse.name} yet. Text lessons & flashcards remain available!',
                ),
              ),
            );
            return;
          }
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => _ListeningSpeakingScreen(appState: appState),
            ),
          );
        },
      ),

      // 3. Verb Conjugation Trainer
      _PracticeCard(
        title: 'Verb Conjugation Trainer',
        subtitle:
            'Drill $totalTables verb tables across Present, Preterite, Imperfect, Future, Conditional & Subjunctive.',
        badge: 'ALL TENSES',
        color: AppColors.purple,
        icon: Icons.table_chart_rounded,
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => _ConjugationTrainerScreen(appState: appState),
          ),
        ),
      ),

      // 4. Interactive Flashcard Mode
      _PracticeCard(
        title: 'Flashcard Mode (SM-2)',
        subtitle:
            'Flip cards, hear native pronunciation, and rate Again / Hard / Good / Easy.',
        badge: '${appState.curriculum.allVocab.length} CARDS',
        color: AppColors.streakOrange,
        icon: Icons.style_rounded,
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => _FlashcardScreen(appState: appState),
          ),
        ),
      ),

      // 4b. Alphabet & Sounds Pronunciation Guide
      _PracticeCard(
        title: 'Alphabet & Sounds Guide',
        subtitle:
            'Vowels, tricky consonants, accent marks, and tap-to-hear pronunciation reference.',
        badge: 'SOUNDS GUIDE',
        color: AppColors.teal,
        icon: Icons.abc_rounded,
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => Scaffold(
              appBar: AppBar(title: const Text('Alphabet & Sounds')),
              body: PronunciationScreen(appState: appState),
            ),
          ),
        ),
      ),

      // 5. Contribute Your Voice — Community Pronunciation Studio
      _PracticeCard(
        title: 'Contribute Your Voice',
        subtitle:
            'Record 20+ authentic human pronunciations for missing words across all 20 Nepal languages, track coverage, and manage community voices.',
        badge: 'COMMUNITY VOICE',
        color: AppColors.emeraldDark,
        icon: Icons.record_voice_over_rounded,
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => ContributorStudioScreen(appState: appState),
          ),
        ),
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = ResponsiveLayout.gridColumnsForWidth(
          constraints.maxWidth,
          maxColumns: 3,
        );
        final isDesktop = ResponsiveLayout.isDesktopWidth(constraints.maxWidth);

        return ListView(
          padding: EdgeInsets.fromLTRB(
            isDesktop ? 24 : 16,
            isDesktop ? 16 : 14,
            isDesktop ? 24 : 16,
            28,
          ),
          children: [
            CommunityVoiceBanner(appState: appState),
            // Hero Banner (compact & crisp on desktop)
            Container(
              padding: EdgeInsets.all(isDesktop ? 16 : 18),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [AppColors.sky, Color(0xFF0E88D3)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(isDesktop ? 16 : 22),
              ),
              child: Row(
                children: [
                  MascotAvatar.fromId(
                    avatarId: appState.profile.avatarId,
                    clothingPack: appState.activeClothingPack,
                    mood: MascotMood.happy,
                    size: isDesktop ? 62 : 78,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Practice Hub',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                            fontSize: isDesktop ? 19 : 22,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '100% offline drills powered by SM-2 Spaced Repetition, community human voices, device TTS, and optional on-device speech.',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.92),
                            fontSize: isDesktop ? 12.5 : 13,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (columns == 1)
              for (int i = 0; i < cards.length; i++) ...[
                cards[i],
                if (i < cards.length - 1) const SizedBox(height: 12),
              ]
            else
              for (int row = 0; row < (cards.length / columns).ceil(); row++) ...[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (int col = 0; col < columns; col++) ...[
                      if (col > 0) const SizedBox(width: 12),
                      Expanded(
                        child: (row * columns + col) < cards.length
                            ? cards[row * columns + col]
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 12),
              ],
          ],
        );
      },
    );
  }
}

class _PracticeCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final String badge;
  final Color color;
  final IconData icon;
  final VoidCallback onTap;

  const _PracticeCard({
    required this.title,
    required this.subtitle,
    required this.badge,
    required this.color,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return TactileTile(
      onTap: onTap,
      padding: const EdgeInsets.all(16),
      borderRadius: 20,
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(icon, color: Colors.white, size: 30),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    badge,
                    style: TextStyle(
                      color: color,
                      fontWeight: FontWeight.w900,
                      fontSize: 10,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 17,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: Theme.of(context)
                      .textTheme
                      .bodyMedium
                      ?.copyWith(fontSize: 13),
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, size: 28),
        ],
      ),
    );
  }
}

// ============================================================================
// 1. SRS WEAK-WORD QUIZ SCREEN
// ============================================================================
class SrsQuizScreen extends StatefulWidget {
  final AppState appState;

  const SrsQuizScreen({super.key, required this.appState});

  @override
  State<SrsQuizScreen> createState() => _SrsQuizScreenState();
}

class _SrsQuizScreenState extends State<SrsQuizScreen> {
  late List<VocabItem> _items;
  int _index = 0;
  int _score = 0;
  bool _checked = false;
  bool _correct = false;
  bool _finished = false;
  final TextEditingController _controller = TextEditingController();

  @override
  void initState() {
    super.initState();
    _items = widget.appState.getPracticeVocabPool(count: 10);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _check() {
    final item = _items[_index];
    final res = AnswerChecker.check(
      userAnswer: _controller.text,
      correctAnswer: item.spanish,
    );
    if (res.isCorrect) {
      _score++;
      widget.appState.hapticMedium();
      widget.appState.speakTargetText(
        item.spanish,
        wordId: item.id,
        audioClip: item.audio,
        source: 'flashcard',
      );
    } else {
      widget.appState.hapticHeavy();
    }
    widget.appState.recordExerciseAnswer(
      isCorrect: res.isCorrect,
      vocabId: item.id,
      unitId: item.unitId,
    );
    setState(() {
      _checked = true;
      _correct = res.isCorrect;
    });
  }

  Future<void> _next() async {
    if (_index + 1 < _items.length) {
      setState(() {
        _index++;
        _checked = false;
        _correct = false;
        _controller.clear();
      });
    } else {
      await widget.appState.awardPracticeXp(15 + _score);
      if (mounted) setState(() => _finished = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_items.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('SRS Review')),
        body: const Center(child: Text('No vocabulary loaded yet.')),
      );
    }

    if (_finished) {
      return Scaffold(
        appBar: AppBar(title: const Text('SRS Review Complete')),
        body: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const MascotAvatar(mood: MascotMood.celebrating, size: 124),
              const SizedBox(height: 18),
              Text(
                '$_score / ${_items.length} Correct!',
                style: Theme.of(context)
                    .textTheme
                    .headlineMedium
                    ?.copyWith(color: AppColors.emerald),
              ),
              const SizedBox(height: 8),
              Text(
                'Earned +${15 + _score} XP • Spaced repetition intervals updated.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 28),
              TactileButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('BACK TO PRACTICE'),
              ),
            ],
          ),
        ),
      );
    }

    final item = _items[_index];
    return Scaffold(
      appBar: AppBar(
        title: Text('SRS Review (${_index + 1}/${_items.length})'),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LinearProgressIndicator(
                value: (_index + 1) / _items.length,
                minHeight: 10,
                borderRadius: BorderRadius.circular(10),
                valueColor: const AlwaysStoppedAnimation(AppColors.emerald),
              ),
              const SizedBox(height: 20),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${item.cefr} • ${item.partOfSpeech.toUpperCase()}',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: AppColors.sky,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        item.english,
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 24,
                        ),
                      ),
                      if (item.exampleEn.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          'Context: "${item.exampleEn}"',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _controller,
                enabled: !_checked,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  hintText: 'Type the Spanish word or phrase...',
                ),
              ),
              const SizedBox(height: 12),
              SpanishAccentBar(
                controller: _controller,
                onChanged: () => setState(() {}),
              ),
              const SizedBox(height: 16),
              if (_checked)
                Card(
                  color: _correct
                      ? AppColors.emerald.withValues(alpha: 0.14)
                      : AppColors.coral.withValues(alpha: 0.14),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        Icon(
                          _correct
                              ? Icons.check_circle_rounded
                              : Icons.info_rounded,
                          color: _correct ? AppColors.emerald : AppColors.coral,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.spanish,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 17,
                                ),
                              ),
                              if (item.exampleEs.isNotEmpty)
                                Text(item.exampleEs),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () => widget.appState.speakTargetText(
                            item.spanish,
                            wordId: item.id,
                            audioClip: item.audio,
                            source: 'flashcard',
                          ),
                          icon: const Icon(Icons.volume_up_rounded),
                        ),
                      ],
                    ),
                  ),
                ),
              const Spacer(),
              TactileButton(
                color: _checked
                    ? (_correct ? AppColors.emerald : AppColors.coral)
                    : AppColors.emerald,
                onPressed: _checked
                    ? _next
                    : (_controller.text.trim().isNotEmpty ? _check : null),
                child: Text(_checked ? 'NEXT WORD' : 'CHECK'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// 2. LISTENING & SPEAKING DRILLS SCREEN (OFFLINE WHISPER + AUTO-VAD + TTS)
// ============================================================================
class _ListeningSpeakingScreen extends StatefulWidget {
  final AppState appState;

  const _ListeningSpeakingScreen({required this.appState});

  @override
  State<_ListeningSpeakingScreen> createState() =>
      _ListeningSpeakingScreenState();
}

class _ListeningSpeakingScreenState extends State<_ListeningSpeakingScreen> {
  late List<VocabItem> _items;
  int _index = 0;
  bool _passedCurrent = false;
  int _lastScorePercent = 0;

  @override
  void initState() {
    super.initState();
    _items = widget.appState
        .getPracticeVocabPool(count: 15)
        .where((v) => v.exampleEs.isNotEmpty)
        .toList();
  }

  @override
  void dispose() {
    widget.appState.audio.stopSpeaking();
    super.dispose();
  }

  VocabItem get _item => _items[_index];
  String get _currentPhrase =>
      _item.exampleEs.isNotEmpty ? _item.exampleEs : _item.spanish;

  void _nextPhrase() {
    widget.appState.hapticLight();
    widget.appState.audio.stopSpeaking();
    setState(() {
      _index = (_index + 1) % _items.length;
      _passedCurrent = false;
      _lastScorePercent = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_items.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Listening & Speaking')),
        body: const Center(child: Text('No audio sentences available.')),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text('Speaking Practice (${_index + 1}/${_items.length})'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(18),
        child: Column(
          children: [
            GopiPronunciationCompareCard(
              appState: widget.appState,
              targetText: _currentPhrase,
              translation: _item.exampleEn,
            ),
            const SizedBox(height: 12),
            SpeakingExercisePanel(
              key: ValueKey('practice_speaking_$_index'),
              appState: widget.appState,
              targetSentence: _currentPhrase,
              translation: _item.exampleEn,
              locked: _passedCurrent,
              onPassed: (result, _) {
                if (_passedCurrent) return;
                widget.appState.awardPracticeXp(5);
                setState(() {
                  _passedCurrent = true;
                  _lastScorePercent = result.percentScore;
                });
              },
              onSelfCheckPassed: () {
                if (_passedCurrent) return;
                widget.appState.awardPracticeXp(5);
                setState(() {
                  _passedCurrent = true;
                  _lastScorePercent = 100;
                });
              },
              onSkip: _nextPhrase,
            ),
            if (_passedCurrent) ...[
              const SizedBox(height: 12),
              Card(
                color: AppColors.emerald.withValues(alpha: 0.14),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.check_circle_rounded,
                        color: AppColors.emerald,
                        size: 28,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '¡Excelente! $_lastScorePercent% matched • +5 XP earned!',
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            color: AppColors.emeraldDark,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TactileButton(
                color: AppColors.emerald,
                onPressed: _nextPhrase,
                child: const Text('NEXT PHRASE'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// 3. VERB CONJUGATION TRAINER SCREEN
// ============================================================================
class _ConjugationTrainerScreen extends StatefulWidget {
  final AppState appState;

  const _ConjugationTrainerScreen({required this.appState});

  @override
  State<_ConjugationTrainerScreen> createState() =>
      _ConjugationTrainerScreenState();
}

class _ConjugationTrainerScreenState extends State<_ConjugationTrainerScreen> {
  String _selectedTense = 'All';
  int _tableIndex = 0;
  final Map<int, TextEditingController> _controllers = {};
  bool _checked = false;
  int _correctRows = 0;

  List<String> get _tenses {
    final set = <String>{'All'};
    for (final t in widget.appState.curriculum.allConjugationTables) {
      set.add(t.tense);
    }
    return set.toList();
  }

  List<ConjugationTable> get _filteredTables {
    final all = widget.appState.curriculum.allConjugationTables;
    if (_selectedTense == 'All') return all;
    return all.where((t) => t.tense == _selectedTense).toList();
  }

  @override
  void initState() {
    super.initState();
    _initControllers();
  }

  void _initControllers() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    _controllers.clear();
    final tables = _filteredTables;
    if (tables.isEmpty) return;
    final table = tables[_tableIndex % tables.length];
    for (int i = 0; i < table.rows.length; i++) {
      _controllers[i] = TextEditingController();
    }
    _checked = false;
    _correctRows = 0;
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _checkTable(ConjugationTable table) {
    int right = 0;
    for (int i = 0; i < table.rows.length; i++) {
      final res = AnswerChecker.check(
        userAnswer: _controllers[i]?.text ?? '',
        correctAnswer: table.rows[i].form,
      );
      if (res.isCorrect) right++;
    }
    if (right >= 3) {
      widget.appState.awardPracticeXp(right * 2);
      widget.appState.hapticMedium();
    } else {
      widget.appState.hapticHeavy();
    }
    setState(() {
      _checked = true;
      _correctRows = right;
    });
  }

  @override
  Widget build(BuildContext context) {
    final tables = _filteredTables;
    final table =
        tables.isEmpty ? null : tables[_tableIndex % tables.length];

    return Scaffold(
      appBar: AppBar(title: const Text('Verb Conjugation Trainer')),
      body: Column(
        children: [
          // Tense filter chips
          SizedBox(
            height: 48,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: _tenses.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, idx) {
                final tense = _tenses[idx];
                final active = tense == _selectedTense;
                return ChoiceChip(
                  label: Text(tense),
                  selected: active,
                  onSelected: (_) {
                    setState(() {
                      _selectedTense = tense;
                      _tableIndex = 0;
                      _initControllers();
                    });
                  },
                );
              },
            ),
          ),
          if (table == null)
            const Expanded(child: Center(child: Text('No tables available.')))
          else
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Row(
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  table.verb,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 24,
                                    color: AppColors.purple,
                                  ),
                                ),
                                Text(
                                  '${table.meaning} • ${table.tense}',
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                              ],
                            ),
                            const Spacer(),
                            IconButton(
                              onPressed: () => widget.appState.speakTargetText(
                                table.verb,
                                source: 'practice',
                              ),
                              icon: const Icon(
                                Icons.volume_up_rounded,
                                color: AppColors.sky,
                                size: 28,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    ...List.generate(table.rows.length, (i) {
                      final row = table.rows[i];
                      final ctrl = _controllers[i]!;
                      final isRight = _checked &&
                          AnswerChecker.check(
                            userAnswer: ctrl.text,
                            correctAnswer: row.form,
                          ).isCorrect;

                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 105,
                              child: Text(
                                row.pronoun,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  TextField(
                                    controller: ctrl,
                                    enabled: !_checked,
                                    decoration: InputDecoration(
                                      hintText: 'Type form...',
                                      isDense: true,
                                      suffixIcon: _checked
                                          ? Icon(
                                              isRight
                                                  ? Icons.check_circle_rounded
                                                  : Icons.cancel_rounded,
                                              color: isRight
                                                  ? AppColors.emerald
                                                  : AppColors.coral,
                                            )
                                          : null,
                                    ),
                                  ),
                                  if (_checked && !isRight)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 3),
                                      child: GestureDetector(
                                        onTap: () => widget.appState.audio
                                            .speak(row.form),
                                        child: Text(
                                          'Answer: ${row.form}',
                                          style: const TextStyle(
                                            color: AppColors.emerald,
                                            fontWeight: FontWeight.w800,
                                            fontSize: 13,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                    const SizedBox(height: 8),
                    if (_checked)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(
                          'Score: $_correctRows / ${table.rows.length} correct (+${_correctRows >= 3 ? _correctRows * 2 : 0} XP)',
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 16,
                            color: AppColors.purple,
                          ),
                        ),
                      ),
                    Row(
                      children: [
                        Expanded(
                          child: TactileButton(
                            color: AppColors.purple,
                            onPressed: _checked
                                ? () {
                                    setState(() {
                                      _tableIndex =
                                          (_tableIndex + 1) % tables.length;
                                      _initControllers();
                                    });
                                  }
                                : () => _checkTable(table),
                            child: Text(_checked ? 'NEXT VERB' : 'CHECK TABLE'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ============================================================================
// 4. INTERACTIVE FLIP FLASHCARDS (SM-2 RATING)
// ============================================================================
class _FlashcardScreen extends StatefulWidget {
  final AppState appState;

  const _FlashcardScreen({required this.appState});

  @override
  State<_FlashcardScreen> createState() => _FlashcardScreenState();
}

class _FlashcardScreenState extends State<_FlashcardScreen> {
  late List<VocabItem> _cards;
  int _index = 0;
  bool _flipped = false;
  int _reviewed = 0;

  @override
  void initState() {
    super.initState();
    _cards = widget.appState.getPracticeVocabPool(count: 25);
  }

  Future<void> _rate(int quality) async {
    final card = _cards[_index];
    await widget.appState.recordSrsQuality(
      vocabId: card.id,
      unitId: card.unitId,
      quality: quality,
    );
    if (quality >= 3) {
      await widget.appState.awardPracticeXp(2);
    }
    widget.appState.hapticLight();
    setState(() {
      _reviewed++;
      _flipped = false;
      _index = (_index + 1) % _cards.length;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_cards.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Flashcards')),
        body: const Center(child: Text('No flashcards available.')),
      );
    }

    final card = _cards[_index];
    final mastery = widget.appState.masteryLevelFor(card.id);

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.space): () {
          widget.appState.speakTargetText(
            card.spanish,
            wordId: card.id,
            audioClip: card.audio,
          );
        },
        const SingleActivator(LogicalKeyboardKey.keyR): () {
          widget.appState.speakTargetText(
            card.spanish,
            wordId: card.id,
            audioClip: card.audio,
          );
        },
        const SingleActivator(LogicalKeyboardKey.enter): () {
          if (!_flipped) {
            setState(() => _flipped = true);
          } else {
            _rate(4);
          }
        },
        const SingleActivator(LogicalKeyboardKey.escape): () {
          Navigator.of(context).maybePop();
        },
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          appBar: AppBar(
            title: Text('Flashcards • $_reviewed reviewed'),
          ),
          body: SafeArea(
            child: ResponsiveCenterContainer(
              maxWidth: 640,
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
              Row(
                children: [
                  Chip(label: Text(card.cefr)),
                  const SizedBox(width: 8),
                  Chip(label: Text(card.partOfSpeech)),
                  const Spacer(),
                  Row(
                    children: List.generate(5, (i) {
                      return Icon(
                        Icons.star_rounded,
                        size: 18,
                        color: i < mastery
                            ? AppColors.gold
                            : Colors.grey.withValues(alpha: 0.3),
                      );
                    }),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Expanded(
                child: GestureDetector(
                  onTap: () {
                    widget.appState.hapticLight();
                    setState(() => _flipped = !_flipped);
                    if (!_flipped) {
                      widget.appState.speakTargetText(
                        card.spanish,
                        wordId: card.id,
                        audioClip: card.audio,
                      );
                    }
                  },
                  child: TweenAnimationBuilder<double>(
                    tween: Tween<double>(begin: 0, end: _flipped ? 1 : 0),
                    duration: const Duration(milliseconds: 350),
                    curve: Curves.easeInOutCubic,
                    builder: (context, value, _) {
                      final angle = value * math.pi;
                      final isBack = value > 0.5;
                      return Transform(
                        alignment: Alignment.center,
                        transform: Matrix4.identity()
                          ..setEntry(3, 2, 0.001)
                          ..rotateY(angle),
                        child: isBack
                            ? Transform(
                                alignment: Alignment.center,
                                transform: Matrix4.identity()..rotateY(math.pi),
                                child: _buildCardFace(
                                  context,
                                  isFront: false,
                                  card: card,
                                ),
                              )
                            : _buildCardFace(
                                context,
                                isFront: true,
                                card: card,
                              ),
                      );
                    },
                  ),
                ),
              ),
              const SizedBox(height: 20),
              if (!_flipped)
                TactileButton(
                  color: AppColors.sky,
                  onPressed: () => setState(() => _flipped = true),
                  child: const Text('TAP CARD TO FLIP'),
                )
              else
                Row(
                  children: [
                    Expanded(
                      child: TactileButton(
                        color: AppColors.coral,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        onPressed: () => _rate(1),
                        child: const Text('AGAIN', style: TextStyle(fontSize: 12)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TactileButton(
                        color: AppColors.streakOrange,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        onPressed: () => _rate(3),
                        child: const Text('HARD', style: TextStyle(fontSize: 12)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TactileButton(
                        color: AppColors.emerald,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        onPressed: () => _rate(4),
                        child: const Text('GOOD', style: TextStyle(fontSize: 12)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TactileButton(
                        color: AppColors.sky,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        onPressed: () => _rate(5),
                        child: const Text('EASY', style: TextStyle(fontSize: 12)),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
      ),
      ),
      ),
    );
  }

  Widget _buildCardFace(
    BuildContext context, {
    required bool isFront,
    required VocabItem card,
  }) {
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(26),
        side: BorderSide(
          color: isFront ? AppColors.sky : AppColors.emerald,
          width: 2.5,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              isFront ? 'SPANISH' : 'ENGLISH',
              style: TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 12,
                letterSpacing: 1.0,
                color: isFront ? AppColors.sky : AppColors.emerald,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              isFront ? card.spanish : card.english,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 30,
              ),
            ),
            if (isFront && card.pronunciation.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                '/${card.pronunciation}/',
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(fontSize: 16),
              ),
            ],
            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton.filledTonal(
                  onPressed: () async {
                    await widget.appState.speakTargetText(
                      card.spanish,
                      wordId: card.id,
                      audioClip: card.audio,
                    );
                    if (mounted) setState(() {});
                  },
                  icon: const Icon(Icons.volume_up_rounded),
                ),
                const SizedBox(width: 10),
                IconButton.filledTonal(
                  onPressed: () async {
                    await widget.appState.speakTargetText(
                      card.spanish,
                      slow: true,
                      wordId: card.id,
                      audioClip: card.audio,
                    );
                    if (mounted) setState(() {});
                  },
                  icon: const Text('🐢', style: TextStyle(fontSize: 18)),
                ),
              ],
            ),
            if (widget.appState.lastPlayedCommunityRecording != null &&
                widget.appState.lastPlayedCommunityRecording!.wordId ==
                    card.id) ...[
              const SizedBox(height: 10),
              CommunityVoiceAttributionChip(
                appState: widget.appState,
                recording: widget.appState.lastPlayedCommunityRecording!,
                vocabText: card.spanish,
                translationText: card.english,
                onSkipAndAdvance: () {
                  setState(() {
                    _flipped = false;
                    _index = (_index + 1) % _cards.length;
                  });
                },
              ),
            ] else ...[
              const SizedBox(height: 8),
              InlineVoiceRatingStrip(
                appState: widget.appState,
                vocabId: card.id,
                wordText: card.spanish,
                translationText: card.english,
              ),
            ],
            if (!isFront && card.exampleEs.isNotEmpty) ...[
              const SizedBox(height: 20),
              const Divider(),
              const SizedBox(height: 8),
              Text(
                card.exampleEs,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                card.exampleEn,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
