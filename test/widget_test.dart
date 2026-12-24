import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:spanish_lingo_offline/models/curriculum_models.dart';
import 'package:spanish_lingo_offline/models/user_progress_models.dart';
import 'package:spanish_lingo_offline/screens/lesson_screen.dart';
import 'package:spanish_lingo_offline/screens/profile_screen.dart';
import 'package:spanish_lingo_offline/services/audio_service.dart';
import 'package:spanish_lingo_offline/services/curriculum_repository.dart';
import 'package:spanish_lingo_offline/services/database_service.dart';
import 'package:spanish_lingo_offline/services/speaking_session_controller.dart';
import 'package:spanish_lingo_offline/services/update_service.dart';
import 'package:spanish_lingo_offline/services/whisper_isolate_engine.dart';
import 'package:spanish_lingo_offline/services/whisper_model_manager.dart';
import 'package:spanish_lingo_offline/state/app_state.dart';
import 'package:spanish_lingo_offline/theme/app_theme.dart';
import 'package:spanish_lingo_offline/utils/answer_checker.dart';
import 'package:spanish_lingo_offline/utils/lesson_vocab_helper.dart';
import 'package:spanish_lingo_offline/utils/speech_grader.dart';
import 'package:spanish_lingo_offline/utils/vad_state_machine.dart';
import 'package:spanish_lingo_offline/widgets/hintable_spanish_text.dart';
import 'package:spanish_lingo_offline/widgets/mascot_avatar.dart';
import 'package:spanish_lingo_offline/widgets/spanish_accent_bar.dart';
import 'package:spanish_lingo_offline/widgets/speaking_exercise_panel.dart';
import 'package:spanish_lingo_offline/widgets/tactile_button.dart';

class _FakeWhisperModelManager extends WhisperModelManager {
  final bool installed;
  _FakeWhisperModelManager({this.installed = false});

  @override
  Future<bool> isModelInstalled() async => installed;

  @override
  Future<WhisperModelPaths?> getInstalledPaths() async {
    if (!installed) return null;
    return const WhisperModelPaths(
      encoderPath: '/fake/tiny-encoder.int8.onnx',
      decoderPath: '/fake/tiny-decoder.int8.onnx',
      tokensPath: '/fake/tiny-tokens.txt',
    );
  }
}

class _FakeWhisperTranscriber implements WhisperTranscriber {
  final List<String> responses;
  int _callCount = 0;
  bool _ready = false;

  _FakeWhisperTranscriber([this.responses = const []]);

  @override
  bool get isReady => _ready;

  @override
  Future<void> ensureInitialized(WhisperModelPaths paths) async {
    _ready = true;
  }

  @override
  Future<String> transcribe(Float32List samples, {int sampleRate = 16000}) async {
    if (responses.isEmpty) return '';
    final idx = _callCount < responses.length ? _callCount : responses.length - 1;
    _callCount++;
    return responses[idx];
  }

  @override
  Future<void> dispose() async {
    _ready = false;
  }
}

class _FakePcmAudioSource implements PcmAudioSource {
  final bool permissionGranted;
  final StreamController<Uint8List> controller =
      StreamController<Uint8List>.broadcast();
  bool stopped = false;

  _FakePcmAudioSource({this.permissionGranted = true});

  @override
  Future<bool> hasPermission() async => permissionGranted;

  @override
  Future<Stream<Uint8List>> startPcm16Stream({int sampleRate = 16000}) async {
    stopped = false;
    return controller.stream;
  }

  @override
  Future<void> stop() async {
    stopped = true;
  }

  @override
  Future<void> dispose() async {
    if (!controller.isClosed) {
      await controller.close();
    }
  }
}

Uint8List _makePcm16Chunk({required int durationMs, required double amplitude}) {
  final sampleCount = (16000 * durationMs) ~/ 1000;
  final bd = ByteData(sampleCount * 2);
  final val = (amplitude * 32767).round().clamp(-32768, 32767);
  for (int i = 0; i < sampleCount; i++) {
    // Alternating polarity square wave gives exact RMS == amplitude
    bd.setInt16(i * 2, i.isEven ? val : -val, Endian.little);
  }
  return bd.buffer.asUint8List();
}

class _RecordingAudioService extends AudioService {
  final List<String> spokenTexts = [];
  final List<bool> slowFlags = [];

  _RecordingAudioService({
    bool whisperInstalled = false,
    WhisperTranscriber? fakeTranscriber,
  }) : super(
          whisperModels: _FakeWhisperModelManager(installed: whisperInstalled),
          whisperEngine: fakeTranscriber ?? _FakeWhisperTranscriber(),
        ) {
    whisperInstalledNotifier.value = whisperInstalled;
  }

  @override
  Future<void> speak(String text, {bool slow = false}) async {
    spokenTexts.add(text);
    slowFlags.add(slow);
  }

  @override
  Future<void> stopSpeaking() async {}

  @override
  Future<void> playCorrectChime() async {}
}

class _InMemoryDatabaseService extends DatabaseService {
  UserProfile _profile = const UserProfile();
  ActiveLessonSession? _session;
  final Map<String, DailyActivity> _activities = {};
  final Map<String, LessonProgress> _lessons = {};
  final Map<String, SrsRecord> _srs = {};
  final Map<String, SeenWord> _seen = {};

  @override
  Future<UserProfile> loadProfile() async => _profile;

  @override
  Future<void> saveProfile(UserProfile profile) async => _profile = profile;

  @override
  Future<ActiveLessonSession?> loadActiveLessonSession() async => _session;

  @override
  Future<void> saveActiveLessonSession(ActiveLessonSession session) async =>
      _session = session;

  @override
  Future<void> clearActiveLessonSession() async => _session = null;

  @override
  Future<Map<String, SeenWord>> loadSeenWords() async => Map.of(_seen);

  @override
  Future<void> saveSeenWordsBatch(List<SeenWord> words) async {
    for (final w in words) {
      _seen.putIfAbsent(w.wordKey, () => w);
    }
  }

  @override
  Future<Map<String, DailyActivity>> loadDailyActivities() async =>
      Map.of(_activities);

  @override
  Future<void> saveDailyActivity(DailyActivity activity) async =>
      _activities[activity.date] = activity;

  @override
  Future<Map<String, LessonProgress>> loadLessonProgress() async =>
      Map.of(_lessons);

  @override
  Future<void> saveLessonProgress(LessonProgress progress) async =>
      _lessons[progress.lessonId] = progress;

  @override
  Future<Map<String, SrsRecord>> loadSrsRecords() async => Map.of(_srs);

  @override
  Future<void> saveSrsRecord(SrsRecord record) async =>
      _srs[record.vocabId] = record;

  @override
  Future<void> saveSrsRecordsBatch(List<SrsRecord> records) async {
    for (final r in records) {
      _srs[r.vocabId] = r;
    }
  }
}

void main() {
  group('Offline A1–C1 Curriculum & Zero-Typing Validation', () {
    test(
        'all 5 CEFR JSON files have zero free_text, speaking drills, and Word Bank distractors',
        () {
      const files = [
        'assets/curriculum/section_a1.json',
        'assets/curriculum/section_a2.json',
        'assets/curriculum/section_b1.json',
        'assets/curriculum/section_b2.json',
        'assets/curriculum/section_c1.json',
      ];

      int totalUnits = 0;
      int totalLessons = 0;
      int totalVocab = 0;
      final seenTypes = <ExerciseType>{};

      for (final path in files) {
        final file = File(path);
        expect(file.existsSync(), isTrue, reason: 'Missing $path');
        final rawText = file.readAsStringSync();
        expect(rawText.contains('"free_text"'), isFalse,
            reason: 'Found legacy free_text in $path');

        final decoded = jsonDecode(rawText) as Map<String, dynamic>;
        final section = CefrSection.fromJson(decoded);
        expect(section.units, isNotEmpty);

        for (final unit in section.units) {
          totalUnits++;
          expect(unit.guidebook.overview, isNotEmpty);
          expect(unit.guidebook.grammarRules, isNotEmpty);
          expect(unit.guidebook.conjugationTables, isNotEmpty);
          expect(unit.vocabulary.length, greaterThanOrEqualTo(8));
          expect(unit.lessons.length, greaterThanOrEqualTo(4));
          totalVocab += unit.vocabulary.length;

          for (final lesson in unit.lessons) {
            totalLessons++;
            final teachCards = LessonVocabHelper.buildTeachCards(unit, lesson);
            expect(teachCards.length, inInclusiveRange(3, 6));

            expect(lesson.exercises.length, greaterThanOrEqualTo(7));
            for (final ex in lesson.exercises) {
              seenTypes.add(ex.type);
              if (ex.type == ExerciseType.wordBank ||
                  ex.type == ExerciseType.listening) {
                final targetWords = ex.correctAnswer
                    .replaceAll(RegExp(r'[¿?¡!.,;:]'), '')
                    .trim()
                    .split(RegExp(r'\s+'))
                    .where((w) => w.isNotEmpty)
                    .toList();
                expect(
                  ex.wordBank.length,
                  greaterThan(targetWords.length),
                  reason: 'Word Bank ${ex.id} should include distractors',
                );
              }
              if (ex.type == ExerciseType.multipleChoice) {
                expect(ex.correctIndex, inInclusiveRange(0, ex.options.length - 1));
              }
              if (ex.type == ExerciseType.conjugation) {
                expect(ex.conjugationRows, isNotEmpty);
                for (final b in ex.blankIndices) {
                  expect(b, inInclusiveRange(0, ex.conjugationRows.length - 1));
                }
              }
              if (ex.type == ExerciseType.matchPairs) {
                expect(ex.pairs.length, greaterThanOrEqualTo(4));
              }
            }
          }
        }
      }

      expect(totalUnits, greaterThanOrEqualTo(25));
      expect(totalLessons, greaterThanOrEqualTo(100));
      expect(totalVocab, greaterThanOrEqualTo(250));
      expect(seenTypes.length, equals(ExerciseType.values.length));
    });

    test('legacy free_text JSON automatically routes to Word Bank with distractors',
        () {
      final ex = Exercise.fromJson({
        'id': 'legacy_ft',
        'type': 'free_text',
        'prompt': 'Good morning, I am very well.',
        'prompt_lang': 'en',
        'answer': 'Buenos días, estoy muy bien.',
      });

      expect(ex.type, ExerciseType.wordBank);
      expect(ex.wordBank.length, greaterThan(5));
      expect(ex.wordBank, contains('Buenos'));
      expect(ex.wordBank, contains('estoy'));
    });
  });

  group('New-Word Tracking, Schema v3 Compatibility & Streak Freeze', () {
    test('seen_words marks completed lesson vocabulary and clears NEW WORD status',
        () async {
      final raw = File('assets/curriculum/section_a1.json').readAsStringSync();
      final section = CefrSection.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      final unit = section.units.first;
      final lesson = unit.lessons.first;

      final db = _InMemoryDatabaseService();
      final state = AppState(
        db: db,
        curriculum: CurriculumRepository(),
        audio: _RecordingAudioService(),
      );
      state.indexVocabForHints(unit.vocabulary);

      // Before completing lesson, vocabulary words are unseen (NEW WORD)
      expect(state.isWordSeen('hola'), isFalse);
      expect(state.isWordSeen('gracias'), isFalse);

      // Complete lesson -> words become seen in SQLite `seen_words`
      await state.completeLesson(
        lesson: lesson,
        accuracy: 100.0,
        earnedXp: 20,
        unitOverride: unit,
      );

      expect(state.isWordSeen('hola'), isTrue);
      final persisted = await db.loadSeenWords();
      expect(persisted.containsKey('hola'), isTrue);
    });

    test('v1.x profile map & schema v3 defaults preserve existing progress cleanly',
        () {
      expect(DatabaseService.schemaVersion, 3);
      // Simulate a v1.x row without avatar_id, hint_nudge_dismissed, or streak_freezes
      final migrated = UserProfile.fromMap({
        'id': 1,
        'total_xp': 420,
        'current_streak': 9,
        'longest_streak': 12,
        'last_active_date': '2026-12-23',
        'daily_goal_xp': 50,
        'total_answered': 80,
        'total_correct': 76,
        'dark_mode': 1,
        'tts_locale': 'es-ES',
        'haptics_enabled': 1,
      });

      expect(migrated.totalXp, 420);
      expect(migrated.currentStreak, 9);
      expect(migrated.avatarId, 'toucan');
      expect(migrated.hintNudgeDismissed, isFalse);
      expect(migrated.streakFreezes, 2);
    });

    test('Daily Streak Freeze protects 1 missed day automatically', () {
      final db = _InMemoryDatabaseService();
      final state = AppState(
        db: db,
        curriculum: CurriculumRepository(),
        audio: _RecordingAudioService(),
      );

      state.reconcileStreakForTest(
        profile: const UserProfile(
          currentStreak: 5,
          longestStreak: 5,
          lastActiveDate: '2026-12-20',
          streakFreezes: 2,
        ),
        nowOverride: DateTime(2026, 12, 22),
      );
      expect(state.profile.currentStreak, 5);
      expect(state.profile.streakFreezes, 1);
      expect(state.streakFreezeNotice, contains('Streak Freeze'));
    });

    test('SM-2 spaced repetition and AnswerChecker remain solid', () {
      final exact = AnswerChecker.check(
        userAnswer: '¡Hola! ¿Cómo estás hoy?',
        correctAnswer: '¡Hola! ¿Cómo estás hoy?',
      );
      expect(exact.isCorrect, isTrue);

      var rec = SrsRecord(vocabId: 'a1_u1_v1', unitId: 'a1_u1', nextReviewAt: 0);
      rec = rec.applyReview(4);
      expect(rec.repetitions, 1);
      rec = rec.applyReview(1);
      expect(rec.repetitions, 0);
      expect(rec.isWeak, isTrue);
    });
  });

  group('NEW WORD Tap-to-Reveal Popover, Word Bank, Speaking & Checkpointing', () {
    late CurriculumUnit unit;
    late Lesson lesson;

    setUp(() {
      final raw = File('assets/curriculum/section_a1.json').readAsStringSync();
      final section = CefrSection.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      unit = section.units.first;
      lesson = unit.lessons.first;
    });

    testWidgets(
        'tapping a highlighted NEW WORD opens inline popover with meaning, phonetic & TTS (zero penalty)',
        (tester) async {
      final db = _InMemoryDatabaseService();
      final audio = _RecordingAudioService();
      final appState = AppState(
        db: db,
        curriculum: CurriculumRepository(),
        audio: audio,
      );
      appState.indexVocabForHints(unit.vocabulary);

      // Start at Exercise 1 (Multiple Choice with Spanish prompt "¡Hola! ¿Cómo estás hoy?")
      await appState.saveActiveSession(
        ActiveLessonSession(
          unitId: unit.id,
          lessonId: lesson.id,
          phase: ActiveLessonSession.phaseQuiz,
          currentIndex: 0,
          lastUpdated: DateTime.now().millisecondsSinceEpoch,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: LessonScreen(appState: appState, unit: unit, lesson: lesson),
        ),
      );
      await tester.pump(const Duration(milliseconds: 350));

      // Unseen vocabulary shows NEW WORD pill & one-time nudge
      expect(find.text('NEW WORD'), findsOneWidget);
      expect(find.text('Tap any highlighted word for a hint'), findsOneWidget);

      // Tap "¡Hola!" to open zero-penalty inline popover
      await tester.tap(find.text('¡Hola!'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.byType(WordHintTooltipCard), findsOneWidget);
      expect(find.text('hello'), findsOneWidget);
      expect(find.textContaining('OH-lah'), findsOneWidget);

      // One-time nudge dismissed after tapping a hint
      expect(appState.profile.hintNudgeDismissed, isTrue);

      // Tapping the tooltip's tiny speaker button plays TTS cleanly
      audio.spokenTexts.clear();
      await tester.tap(find.byTooltip('Hear pronunciation'));
      await tester.pump();
      expect(audio.spokenTexts, contains('hola'));
    });

    testWidgets(
        'Word Bank tiles support zero-penalty hint peek without selecting tile & auto-TTS on correct',
        (tester) async {
      final db = _InMemoryDatabaseService();
      final audio = _RecordingAudioService();
      final appState = AppState(
        db: db,
        curriculum: CurriculumRepository(),
        audio: audio,
      );
      appState.indexVocabForHints(unit.vocabulary);

      // Jump to Exercise 7 (Spanish Word Bank: EN -> ES)
      final esWordBankIndex = lesson.exercises.indexWhere(
        (e) => e.type == ExerciseType.wordBank && e.promptLang == 'en',
      );
      expect(esWordBankIndex, greaterThanOrEqualTo(0));
      final wbEx = lesson.exercises[esWordBankIndex];

      await appState.saveActiveSession(
        ActiveLessonSession(
          unitId: unit.id,
          lessonId: lesson.id,
          phase: ActiveLessonSession.phaseQuiz,
          currentIndex: esWordBankIndex,
          lastUpdated: DateTime.now().millisecondsSinceEpoch,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: LessonScreen(appState: appState, unit: unit, lesson: lesson),
        ),
      );
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.byType(TextField), findsNothing);
      expect(find.byType(SpanishAccentBar), findsNothing);
      expect(find.text('Normal 1.0x'), findsOneWidget);
      expect(find.text('Slow 0.65x'), findsOneWidget);

      // Tap the tiny corner info icon on a Spanish Word Bank tile -> opens hint card cleanly
      final infoIcon = find.byIcon(Icons.info_outline_rounded).first;
      await tester.ensureVisible(infoIcon);
      await tester.pump();
      await tester.tap(infoIcon);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byType(WordHintTooltipCard), findsOneWidget);

      // Close hint card and build the sentence via tile taps
      await tester.tap(find.byIcon(Icons.close_rounded).last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      final targetTokens = wbEx.correctAnswer
          .replaceAll(RegExp(r'[¿?¡!.,;:]'), '')
          .trim()
          .split(RegExp(r'\s+'))
          .where((w) => w.isNotEmpty)
          .toList();

      audio.spokenTexts.clear();
      for (final token in targetTokens) {
        final tileFinder = find.text(token).last;
        await tester.ensureVisible(tileFinder);
        await tester.pump();
        await tester.tap(tileFinder);
        await tester.pump(const Duration(milliseconds: 120));
      }

      await tester.tap(find.text('CHECK'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('¡Excelente!'), findsOneWidget);
      expect(audio.spokenTexts, contains(wbEx.audioText));
    });

    testWidgets(
        'Speaking drill offers one-tap Whisper download, audio shadowing & Can\'t speak now skip when model not downloaded',
        (tester) async {
      final db = _InMemoryDatabaseService();
      final appState = AppState(
        db: db,
        curriculum: CurriculumRepository(),
        audio: _RecordingAudioService(whisperInstalled: false),
      );
      appState.indexVocabForHints(unit.vocabulary);

      final speakingIdx =
          lesson.exercises.indexWhere((e) => e.type == ExerciseType.speaking);
      expect(speakingIdx, greaterThanOrEqualTo(0));

      await appState.saveActiveSession(
        ActiveLessonSession(
          unitId: unit.id,
          lessonId: lesson.id,
          phase: ActiveLessonSession.phaseQuiz,
          currentIndex: speakingIdx,
          lastUpdated: DateTime.now().millisecondsSinceEpoch,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: LessonScreen(appState: appState, unit: unit, lesson: lesson),
        ),
      );
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.text('Download Offline Spanish Voice'), findsOneWidget);
      expect(find.text("Can't speak now"), findsOneWidget);
      expect(find.text('Normal 1.0x'), findsOneWidget);
      expect(find.text('Slow 0.65x'), findsOneWidget);
    });

    testWidgets('force-closing mid Learn Words resumes at exact saved card',
        (tester) async {
      final db = _InMemoryDatabaseService();
      final appState = AppState(
        db: db,
        curriculum: CurriculumRepository(),
        audio: _RecordingAudioService(),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: LessonScreen(appState: appState, unit: unit, lesson: lesson),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));

      await tester.tap(find.text('GOT IT → NEXT'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.tap(find.text('GOT IT → NEXT'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.textContaining('3/5'), findsOneWidget);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();

      final saved = await db.loadActiveLessonSession();
      expect(saved, isNotNull);
      expect(saved!.phase, ActiveLessonSession.phaseLearnWords);
      expect(saved.currentIndex, 2);

      final reopenedState = AppState(
        db: db,
        curriculum: CurriculumRepository(),
        audio: _RecordingAudioService(),
      );
      await reopenedState.saveActiveSession(saved);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: LessonScreen(
            key: const ValueKey('reopened_learn'),
            appState: reopenedState,
            unit: unit,
            lesson: lesson,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Resumed at Word 3 of 5'), findsOneWidget);
    });
  });

  group('5-Character Cast, Avatar Persistence & Public Updater Tests', () {
    testWidgets('Profile Avatar Picker persists selected character to SQLite',
        (tester) async {
      final db = _InMemoryDatabaseService();
      final appState = AppState(
        db: db,
        curriculum: CurriculumRepository(),
        audio: _RecordingAudioService(),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(body: ProfileScreen(appState: appState)),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('avatar_pick_fox')),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('avatar_pick_fox')));
      await tester.pump();

      expect(appState.profile.avatarId, 'fox');
      final persisted = await db.loadProfile();
      expect(persisted.avatarId, 'fox');
    });

    testWidgets('All 5 cast characters and 5 moods render without error',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: ThemeMode.dark,
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  const Wrap(
                    spacing: 8,
                    children: [
                      MascotAvatar(character: CharacterType.toucan, mood: MascotMood.neutral, size: 54),
                      MascotAvatar(character: CharacterType.owl, mood: MascotMood.happy, size: 54),
                      MascotAvatar(character: CharacterType.llama, mood: MascotMood.thinking, size: 54),
                      MascotAvatar(character: CharacterType.fox, mood: MascotMood.encouraging, size: 54),
                      MascotAvatar(character: CharacterType.cat, mood: MascotMood.celebrating, size: 54),
                    ],
                  ),
                  TactileButton(
                    onPressed: () {},
                    child: const Text('READY'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      expect(find.byType(MascotAvatar), findsNWidgets(5));
    });

    test(
        'UpdateService strictly targets public releases repo, compares semver, and handles rate limits/timeouts',
        () async {
      // 1. Public URL verification (NEVER private repo!)
      expect(
        UpdateService.latestReleaseEndpoint,
        equals(
          'https://api.github.com/repos/siwakotiutsav/spanish-lingo-releases/releases/latest',
        ),
      );
      expect(
        UpdateService.latestReleaseEndpoint.contains('spanish-lingo-offline'),
        isFalse,
      );

      // 2. Semver comparisons
      expect(
        UpdateService.isVersionNewer(remoteVersion: 'v2.1.0', localVersion: '2.0.0'),
        isTrue,
      );
      expect(
        UpdateService.isVersionNewer(remoteVersion: 'v2.0.0', localVersion: '2.0.0'),
        isFalse,
      );
      expect(
        UpdateService.isVersionNewer(remoteVersion: 'v1.2.0', localVersion: '2.0.0'),
        isFalse,
      );

      // 3. Rate-limit graceful handling
      final rateLimitClient = MockClient((req) async {
        expect(req.headers.containsKey('Authorization'), isFalse);
        return http.Response(
          '{"message":"API rate limit exceeded"}',
          403,
          headers: {'x-ratelimit-remaining': '0'},
        );
      });
      final rateRes = await UpdateService(
        client: rateLimitClient,
        versionProvider: () async => '2.0.0',
      ).checkForUpdates();
      expect(rateRes.status, UpdateCheckStatus.rateLimited);
      expect(rateRes.message.toLowerCase(), contains('rate limit'));

      // 4. Timeout graceful handling
      final timeoutClient = MockClient((req) async {
        throw TimeoutException('timed out');
      });
      final timeoutRes = await UpdateService(
        client: timeoutClient,
        versionProvider: () async => '2.1.0',
      ).checkForUpdates();
      expect(timeoutRes.status, UpdateCheckStatus.offlineOrError);
      expect(timeoutRes.message.toLowerCase(), contains('timed out'));
    });
  });

  group('v2.1.0 Offline Spanish Whisper, Auto-VAD & Fuzzy Word Grader', () {
    test('SpeechGrader normalizes accents, punctuation & casing accurately', () {
      expect(SpeechGrader.normalize('¿Cómo estás?'), 'como estas');
      expect(
        SpeechGrader.normalize('¡Buenos días, señor! ¿Qué tal?'),
        'buenos dias senor que tal',
      );
      expect(SpeechGrader.normalize('  Pingüino — ¡Ñandú!  '), 'pinguino nandu');
    });

    test('SpeechGrader fuzzy word-level ~80% threshold & Spanish phonetic slips',
        () {
      // 4 out of 5 words matched = 80% -> passes!
      final pass80 = SpeechGrader.grade(
        transcript: 'Hola buenos dias estoy',
        targetSentence: '¡Hola! Buenos días, ¿cómo estoy?',
        isFinal: true,
      );
      expect(pass80.totalWords, 5);
      expect(pass80.matchedCount, 4);
      expect(pass80.matchRatio, closeTo(0.80, 0.001));
      expect(pass80.passed, isTrue);

      // 3 out of 5 words matched = 60% -> does NOT pass
      final fail60 = SpeechGrader.grade(
        transcript: 'Hola buenos dias',
        targetSentence: '¡Hola! Buenos días, ¿cómo estoy?',
        isFinal: true,
      );
      expect(fail60.matchedCount, 3);
      expect(fail60.passed, isFalse);
      expect(fail60.words[3].status, WordMatchStatus.missed);
      expect(fail60.words[4].status, WordMatchStatus.missed);

      // Spanish phonetic tolerance: silent h ("ola" -> "hola"), b/v, s/z, minor slip
      final phonetic = SpeechGrader.grade(
        transcript: 'ola bamos a la caza',
        targetSentence: '¡Hola! Vamos a la casa.',
        isFinal: true,
      );
      expect(phonetic.passed, isTrue);
      expect(phonetic.matchedCount, 5);
    });

    test('Live word-matching index turns matched words green while pending stay neutral',
        () {
      const target = '¿Dónde está el baño?';

      // Partial utterance: first 2 words spoken
      final partial = SpeechGrader.grade(
        transcript: 'donde esta',
        targetSentence: target,
        isFinal: false,
      );
      expect(partial.words[0].status, WordMatchStatus.matched);
      expect(partial.words[1].status, WordMatchStatus.matched);
      expect(partial.words[2].status, WordMatchStatus.pending);
      expect(partial.words[3].status, WordMatchStatus.pending);
      expect(partial.passed, isFalse);

      // Full utterance spoken -> all 4 matched & passed
      final full = SpeechGrader.grade(
        transcript: 'donde esta el bano',
        targetSentence: target,
        isFinal: false,
      );
      expect(
        full.words.every((w) => w.status == WordMatchStatus.matched),
        isTrue,
      );
      expect(full.passed, isTrue);
    });

    test('AutoVadController transitions through armed -> speaking -> silence -> autoStopFinal (1.2s)',
        () {
      final vad = AutoVadController(
        baseSpeechRmsThreshold: 0.025,
        silenceDurationMs: 1200,
        minSpeechMs: 160,
        partialDecodeIntervalMs: 600,
      );

      expect(vad.phase, VadPhase.idle);
      vad.arm();
      expect(vad.phase, VadPhase.armed);

      // Ambient quiet stays armed and adapts noise floor
      expect(vad.processChunk(rms: 0.005, chunkDurationMs: 100), VadEvent.none);
      expect(vad.phase, VadPhase.armed);

      // Speech onset (< minSpeechMs stays armed, >= minSpeechMs transitions to speaking)
      expect(vad.processChunk(rms: 0.08, chunkDurationMs: 80), VadEvent.none);
      expect(
        vad.processChunk(rms: 0.09, chunkDurationMs: 100),
        VadEvent.speechStarted,
      );
      expect(vad.phase, VadPhase.speaking);

      // Continued speech emits requestPartialDecode at 600ms
      expect(vad.processChunk(rms: 0.08, chunkDurationMs: 300), VadEvent.none);
      expect(
        vad.processChunk(rms: 0.08, chunkDurationMs: 300),
        VadEvent.requestPartialDecode,
      );

      // Brief 500ms pause enters silencePending, then resuming speech cancels stop
      // (and triggers the scheduled 600ms partial decode since 500 + 100 == 600ms)
      expect(vad.processChunk(rms: 0.004, chunkDurationMs: 500), VadEvent.none);
      expect(vad.phase, VadPhase.silencePending);
      expect(
        vad.processChunk(rms: 0.09, chunkDurationMs: 100),
        VadEvent.requestPartialDecode,
      );
      expect(vad.phase, VadPhase.speaking);
      expect(vad.silenceMs, 0);

      // Sustained 1200ms silence automatically triggers autoStopFinal!
      expect(vad.processChunk(rms: 0.003, chunkDurationMs: 400), VadEvent.none);
      expect(vad.phase, VadPhase.silencePending);
      expect(vad.processChunk(rms: 0.003, chunkDurationMs: 400), VadEvent.none);
      expect(
        vad.processChunk(rms: 0.003, chunkDurationMs: 400),
        VadEvent.autoStopFinal,
      );
      expect(vad.phase, VadPhase.finalizing);

      // Verify PCM16 byte conversion & RMS helper
      final loudBytes = _makePcm16Chunk(durationMs: 50, amplitude: 0.5);
      final floats = AutoVadController.pcm16BytesToFloat32(loudBytes);
      expect(floats.length, 800);
      expect(AutoVadController.computeRms(floats), closeTo(0.5, 0.01));
    });

    testWidgets(
        'SpeakingExercisePanel highlights matched words live & auto-advances hands-free on >=80% match',
        (tester) async {
      final db = _InMemoryDatabaseService();
      final fakeAudioSource = _FakePcmAudioSource(permissionGranted: true);
      final fakeTranscriber = _FakeWhisperTranscriber([
        'buenos dias', // partial decode -> first 2 words green
        'buenos dias como estas', // full match -> auto-advances!
      ]);
      final fakeModels = _FakeWhisperModelManager(installed: true);
      final audio = _RecordingAudioService(
        whisperInstalled: true,
        fakeTranscriber: fakeTranscriber,
      );
      final appState = AppState(
        db: db,
        curriculum: CurriculumRepository(),
        audio: audio,
      );

      SpeechGradeResult? passedResult;
      final controller = SpeakingSessionController(
        modelManager: fakeModels,
        transcriber: fakeTranscriber,
        audioSource: fakeAudioSource,
        vad: AutoVadController(
          baseSpeechRmsThreshold: 0.02,
          silenceDurationMs: 1200,
          minSpeechMs: 100,
          partialDecodeIntervalMs: 400,
        ),
        onAutoPassed: (res, _) => passedResult = res,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: SpeakingExercisePanel(
                appState: appState,
                targetSentence: '¡Buenos días! ¿Cómo estás?',
                translation: 'Good morning! How are you?',
                controllerOverride: controller,
                onPassed: (res, _) => passedResult = res,
                onSkip: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(controller.state, SpeakingSessionState.armed);

      // Stream speech onset + partial audio -> first 2 words turn green
      fakeAudioSource.controller.add(
        _makePcm16Chunk(durationMs: 200, amplitude: 0.12),
      );
      fakeAudioSource.controller.add(
        _makePcm16Chunk(durationMs: 450, amplitude: 0.12),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byKey(const ValueKey('speak_word_0_matched')), findsOneWidget);
      expect(find.byKey(const ValueKey('speak_word_1_matched')), findsOneWidget);
      expect(find.byKey(const ValueKey('speak_word_2_pending')), findsOneWidget);

      // Continue speaking -> next partial hits 100% -> instant hands-free auto-advance!
      fakeAudioSource.controller.add(
        _makePcm16Chunk(durationMs: 450, amplitude: 0.12),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));

      expect(
        controller.state,
        SpeakingSessionState.passed,
        reason:
            'transcript="${controller.liveTranscript}", matched=${controller.gradeResult.matchedCount}/${controller.gradeResult.totalWords}, vad=${controller.vad.phase}, err=${controller.errorMessage}',
      );
      expect(passedResult, isNotNull);
      expect(passedResult!.passed, isTrue);
      expect(fakeAudioSource.stopped, isTrue);

      controller.dispose();
    });

    test('WhisperModelManager verifies SHA-256 digests and rejects corrupt downloads',
        () async {
      final tmpDir = await Directory.systemTemp.createTemp('whisper_mgr_test_');
      try {
        final goodBytes = utf8.encode('valid-whisper-file-payload');
        final goodHash = sha256.convert(goodBytes).toString();
        final testSpec = [
          WhisperModelFileSpec(
            fileName: 'tiny-tokens.txt',
            label: 'Test tokens',
            downloadUrl: 'https://example.test/tiny-tokens.txt',
            expectedBytes: goodBytes.length,
            sha256Hex: goodHash,
          ),
        ];

        // 1. Corrupt download rejected cleanly
        final badClient = MockClient.streaming((req, _) async {
          return http.StreamedResponse(
            Stream.value(utf8.encode('corrupted-payload-bytes!!')),
            200,
          );
        });
        final badMgr = WhisperModelManager(
          client: badClient,
          directoryResolver: () async => tmpDir,
          files: testSpec,
        );
        await expectLater(
          badMgr.downloadModel(),
          throwsA(isA<Exception>()),
        );
        expect(await badMgr.isModelInstalled(), isFalse);

        // 2. Valid download passes SHA-256 verification and installs cleanly
        final goodClient = MockClient.streaming((req, _) async {
          return http.StreamedResponse(Stream.value(goodBytes), 200);
        });
        final goodMgr = WhisperModelManager(
          client: goodClient,
          directoryResolver: () async => tmpDir,
          files: testSpec,
        );
        await goodMgr.downloadModel();
        expect(await goodMgr.isModelInstalled(), isTrue);
        expect(await goodMgr.verifyIntegrity(), isTrue);
      } finally {
        if (await tmpDir.exists()) {
          await tmpDir.delete(recursive: true);
        }
      }
    });
  });
}
