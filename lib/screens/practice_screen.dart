import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models/curriculum_models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/answer_checker.dart';
import '../widgets/mascot_avatar.dart';
import '../widgets/spanish_accent_bar.dart';
import '../widgets/tactile_button.dart';

class PracticeScreen extends StatelessWidget {
  final AppState appState;

  const PracticeScreen({super.key, required this.appState});

  @override
  Widget build(BuildContext context) {
    final dueCount = appState.dueSrsCount;
    final totalTables = appState.curriculum.allConjugationTables.length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      children: [
        // Hero Banner
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [AppColors.sky, Color(0xFF0E88D3)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(22),
          ),
          child: Row(
            children: [
              MascotAvatar.fromId(
                avatarId: appState.profile.avatarId,
                mood: MascotMood.happy,
                size: 78,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Practice Hub',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 22,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '100% offline drills powered by SM-2 Spaced Repetition, Android TTS, and optional on-device speech.',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.92),
                        fontSize: 13,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),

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
        const SizedBox(height: 12),

        // 2. Listening & Speaking Drills
        _PracticeCard(
          title: 'Listening & Speaking Drills',
          subtitle:
              'Train your ear at 1.0x & 0.65x turtle speed, plus optional offline voice check.',
          badge: 'TTS + MIC',
          color: AppColors.sky,
          icon: Icons.hearing_rounded,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => _ListeningSpeakingScreen(appState: appState),
            ),
          ),
        ),
        const SizedBox(height: 12),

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
        const SizedBox(height: 12),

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
      ],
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
      widget.appState.audio.speak(item.spanish);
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
                          onPressed: () =>
                              widget.appState.audio.speak(item.spanish),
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
// 2. LISTENING & SPEAKING DRILLS SCREEN (TTS + OPTIONAL ON-DEVICE STT)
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
  bool _isListeningMic = false;
  String _recognizedText = '';
  String? _micFallbackNotice;
  bool _revealed = false;
  double? _speechScore;
  final TextEditingController _dictationController = TextEditingController();
  bool? _dictationResult;

  @override
  void initState() {
    super.initState();
    _items = widget.appState
        .getPracticeVocabPool(count: 15)
        .where((v) => v.exampleEs.isNotEmpty)
        .toList();
    if (_items.isNotEmpty) {
      Future.delayed(const Duration(milliseconds: 250), () {
        if (mounted) widget.appState.audio.speak(_currentPhrase);
      });
    }
  }

  @override
  void dispose() {
    widget.appState.audio.stopListening();
    widget.appState.audio.stopSpeaking();
    _dictationController.dispose();
    super.dispose();
  }

  VocabItem get _item => _items[_index];
  String get _currentPhrase =>
      _item.exampleEs.isNotEmpty ? _item.exampleEs : _item.spanish;

  Future<void> _toggleMic() async {
    if (_isListeningMic) {
      await widget.appState.audio.stopListening();
      setState(() => _isListeningMic = false);
      return;
    }

    setState(() {
      _micFallbackNotice = null;
      _recognizedText = '';
      _speechScore = null;
    });

    final started = await widget.appState.audio.startListening(
      onResult: (words, isFinal) {
        if (!mounted) return;
        final score = AnswerChecker.speechSimilarity(words, _currentPhrase);
        setState(() {
          _recognizedText = words;
          _speechScore = score;
          if (isFinal) _isListeningMic = false;
        });
        if (isFinal && score >= 0.65) {
          widget.appState.awardPracticeXp(5);
        }
      },
      onUnavailable: () {
        if (!mounted) return;
        setState(() {
          _isListeningMic = false;
          _micFallbackNotice =
              'Offline Spanish speech recognition is not installed or mic permission was declined. '
              'No problem — use the Dictation box or Shadow-Speak & Reveal below!';
        });
      },
    );

    if (mounted) {
      setState(() => _isListeningMic = started);
    }
  }

  void _checkDictation() {
    final res = AnswerChecker.check(
      userAnswer: _dictationController.text,
      correctAnswer: _currentPhrase,
    );
    if (res.isCorrect) {
      widget.appState.awardPracticeXp(5);
      widget.appState.hapticMedium();
    } else {
      widget.appState.hapticHeavy();
    }
    setState(() {
      _dictationResult = res.isCorrect;
      _revealed = true;
    });
  }

  void _nextPhrase() {
    widget.appState.audio.stopListening();
    setState(() {
      _index = (_index + 1) % _items.length;
      _isListeningMic = false;
      _recognizedText = '';
      _speechScore = null;
      _revealed = false;
      _dictationResult = null;
      _dictationController.clear();
    });
    widget.appState.audio.speak(_currentPhrase);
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
        title: Text('Listening & Speaking (${_index + 1}/${_items.length})'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(18),
        child: Column(
          children: [
            // Listen Controls
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  children: [
                    Text(
                      '1. Listen carefully (${widget.appState.profile.ttsLocale})',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        TactileButton(
                          expand: false,
                          color: AppColors.sky,
                          onPressed: () =>
                              widget.appState.audio.speak(_currentPhrase),
                          child: const Row(
                            children: [
                              Icon(Icons.volume_up_rounded,
                                  color: Colors.white),
                              SizedBox(width: 6),
                              Text('Normal 1.0x'),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        TactileButton(
                          expand: false,
                          color: AppColors.teal,
                          onPressed: () => widget.appState.audio
                              .speak(_currentPhrase, slow: true),
                          child: const Row(
                            children: [
                              Text('🐢', style: TextStyle(fontSize: 18)),
                              SizedBox(width: 6),
                              Text('Slow 0.65x'),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    TextButton.icon(
                      onPressed: () => setState(() => _revealed = !_revealed),
                      icon: Icon(
                        _revealed
                            ? Icons.visibility_off_rounded
                            : Icons.visibility_rounded,
                      ),
                      label: Text(
                        _revealed ? 'Hide Transcript' : 'Show Transcript',
                      ),
                    ),
                    if (_revealed) ...[
                      const Divider(),
                      Text(
                        _currentPhrase,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 19,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _item.exampleEn,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),

            // Speaking Drill (Optional on-device mic with graceful fallback)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  children: [
                    const Text(
                      '2. Repeat Aloud (Optional On-Device Mic)',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TactileButton(
                      color:
                          _isListeningMic ? AppColors.coral : AppColors.purple,
                      onPressed: _toggleMic,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            _isListeningMic
                                ? Icons.stop_rounded
                                : Icons.mic_rounded,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            _isListeningMic
                                ? 'LISTENING... TAP TO STOP'
                                : 'TAP TO SPEAK SPANISH',
                          ),
                        ],
                      ),
                    ),
                    if (_recognizedText.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text(
                        'Heard: "$_recognizedText"',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      if (_speechScore != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            _speechScore! >= 0.65
                                ? 'Great pronunciation! (${(_speechScore! * 100).round()}% match • +5 XP)'
                                : 'Keep practicing! (${(_speechScore! * 100).round()}% match)',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: _speechScore! >= 0.65
                                  ? AppColors.emerald
                                  : AppColors.streakOrange,
                            ),
                          ),
                        ),
                    ],
                    if (_micFallbackNotice != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.gold.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          _micFallbackNotice!,
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                    ],
                    const SizedBox(height: 6),
                    TextButton.icon(
                      onPressed: _nextPhrase,
                      icon: const Icon(Icons.mic_off_rounded, size: 18),
                      label: const Text("Can't speak now — skip phrase"),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),

            // Dictation Check
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '3. Or Type What You Heard',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _dictationController,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        hintText: 'Type the Spanish sentence...',
                      ),
                    ),
                    const SizedBox(height: 10),
                    SpanishAccentBar(
                      controller: _dictationController,
                      onChanged: () => setState(() {}),
                    ),
                    const SizedBox(height: 12),
                    if (_dictationResult != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Text(
                          _dictationResult!
                              ? '¡Perfecto! Exact listening match (+5 XP).'
                              : 'Compare with the transcript above and try the next one!',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: _dictationResult!
                                ? AppColors.emerald
                                : AppColors.coral,
                          ),
                        ),
                      ),
                    Row(
                      children: [
                        Expanded(
                          child: TactileButton(
                            color: AppColors.emerald,
                            onPressed: _dictationController.text.trim().isEmpty
                                ? null
                                : _checkDictation,
                            child: const Text('CHECK'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TactileButton(
                            color: AppColors.sky,
                            onPressed: _nextPhrase,
                            child: const Text('NEXT PHRASE'),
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
                              onPressed: () =>
                                  widget.appState.audio.speak(table.verb),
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

    return Scaffold(
      appBar: AppBar(
        title: Text('Flashcards • $_reviewed reviewed'),
      ),
      body: SafeArea(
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
                      widget.appState.audio.speak(card.spanish);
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
                  onPressed: () => widget.appState.audio.speak(card.spanish),
                  icon: const Icon(Icons.volume_up_rounded),
                ),
                const SizedBox(width: 10),
                IconButton.filledTonal(
                  onPressed: () =>
                      widget.appState.audio.speak(card.spanish, slow: true),
                  icon: const Text('🐢', style: TextStyle(fontSize: 18)),
                ),
              ],
            ),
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
