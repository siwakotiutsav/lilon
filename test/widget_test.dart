import 'dart:convert';
import 'dart:io';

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
import 'package:spanish_lingo_offline/services/update_service.dart';
import 'package:spanish_lingo_offline/state/app_state.dart';
import 'package:spanish_lingo_offline/theme/app_theme.dart';
import 'package:spanish_lingo_offline/utils/answer_checker.dart';
import 'package:spanish_lingo_offline/utils/lesson_vocab_helper.dart';
import 'package:spanish_lingo_offline/widgets/mascot_avatar.dart';
import 'package:spanish_lingo_offline/widgets/spanish_accent_bar.dart';
import 'package:spanish_lingo_offline/widgets/tactile_button.dart';

class _RecordingAudioService extends AudioService {
  final List<String> spokenTexts = [];
  final List<bool> slowFlags = [];

  @override
  Future<void> speak(String text, {bool slow = false}) async {
    spokenTexts.add(text);
    slowFlags.add(slow);
  }

  @override
  Future<void> stopSpeaking() async {}
}

class _InMemoryDatabaseService extends DatabaseService {
  UserProfile _profile = const UserProfile();
  ActiveLessonSession? _session;
  final Map<String, DailyActivity> _activities = {};
  final Map<String, LessonProgress> _lessons = {};
  final Map<String, SrsRecord> _srs = {};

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
  group('Offline A1–C1 Curriculum & Word-Bank-Only Validation', () {
    test(
        'all 5 CEFR JSON files have zero free_text items and rich Word Bank distractors',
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

            expect(lesson.exercises.length, greaterThanOrEqualTo(6));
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

  group('AnswerChecker, SRS & Daily Streak Freeze', () {
    test('checks exact, punctuation-insensitive, and accent-forgiving answers', () {
      final exact = AnswerChecker.check(
        userAnswer: '¡Hola! ¿Cómo estás hoy?',
        correctAnswer: '¡Hola! ¿Cómo estás hoy?',
      );
      expect(exact.isCorrect, isTrue);
      expect(exact.accentWarning, isFalse);

      final missingAccent = AnswerChecker.check(
        userAnswer: 'Hola como estas hoy',
        correctAnswer: '¡Hola! ¿Cómo estás hoy?',
      );
      expect(missingAccent.isCorrect, isTrue);
      expect(missingAccent.accentWarning, isTrue);

      final wrong = AnswerChecker.check(
        userAnswer: 'Buenos dias',
        correctAnswer: 'Buenas noches',
      );
      expect(wrong.isCorrect, isFalse);
    });

    test('SM-2 spaced repetition advances interval and resets on lapse', () {
      var rec = SrsRecord(
        vocabId: 'a1_u1_v1',
        unitId: 'a1_u1',
        nextReviewAt: 0,
      );
      rec = rec.applyReview(4);
      expect(rec.repetitions, 1);
      expect(rec.intervalDays, 1);

      rec = rec.applyReview(5);
      expect(rec.repetitions, 2);
      expect(rec.intervalDays, 3);

      rec = rec.applyReview(1);
      expect(rec.repetitions, 0);
      expect(rec.intervalDays, 0);
      expect(rec.wrongCount, 1);
      expect(rec.isWeak, isTrue);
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

      state.reconcileStreakForTest(
        profile: const UserProfile(
          currentStreak: 5,
          longestStreak: 5,
          lastActiveDate: '2026-12-18',
          streakFreezes: 2,
        ),
        nowOverride: DateTime(2026, 12, 22),
      );
      expect(state.profile.currentStreak, 0);
    });
  });

  group('Speaking-First Word Bank, Checkpointing & Mistake Review Loop', () {
    late CurriculumUnit unit;
    late Lesson lesson;

    setUp(() {
      final raw = File('assets/curriculum/section_a1.json').readAsStringSync();
      final section = CefrSection.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      unit = section.units.first;
      lesson = unit.lessons.first;
    });

    testWidgets(
        'Word Bank exercises have zero typing/accent bar, prominent audio, and auto-TTS on correct',
        (tester) async {
      final db = _InMemoryDatabaseService();
      final audio = _RecordingAudioService();
      final appState = AppState(
        db: db,
        curriculum: CurriculumRepository(),
        audio: audio,
      );

      // Start directly at exercise #2 (Word Bank) via saved quiz session
      final wordBankIndex =
          lesson.exercises.indexWhere((e) => e.type == ExerciseType.wordBank);
      expect(wordBankIndex, greaterThanOrEqualTo(0));
      final wbEx = lesson.exercises[wordBankIndex];

      await appState.saveActiveSession(
        ActiveLessonSession(
          unitId: unit.id,
          lessonId: lesson.id,
          phase: ActiveLessonSession.phaseQuiz,
          currentIndex: wordBankIndex,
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

      // Zero TextField or SpanishAccentBar in active lessons!
      expect(find.byType(TextField), findsNothing);
      expect(find.byType(SpanishAccentBar), findsNothing);

      // Prominent Normal 1.0x and Slow 0.65x audio buttons for speaking/shadowing
      expect(find.text('Normal 1.0x'), findsOneWidget);
      expect(find.text('Slow 0.65x'), findsOneWidget);

      // Tap each target word in order to build the correct sentence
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

      // Snappy correct banner + automatic TTS playback of Spanish phrase!
      expect(find.text('¡Excelente!'), findsOneWidget);
      expect(audio.spokenTexts, contains(wbEx.audioText));
    });

    testWidgets(
        'Listening exercise uses Word Bank only (zero keyboard toggle) with audio & skip',
        (tester) async {
      final db = _InMemoryDatabaseService();
      final appState = AppState(
        db: db,
        curriculum: CurriculumRepository(),
        audio: _RecordingAudioService(),
      );

      final listenIdx =
          lesson.exercises.indexWhere((e) => e.type == ExerciseType.listening);
      expect(listenIdx, greaterThanOrEqualTo(0));

      await appState.saveActiveSession(
        ActiveLessonSession(
          unitId: unit.id,
          lessonId: lesson.id,
          phase: ActiveLessonSession.phaseQuiz,
          currentIndex: listenIdx,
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

      expect(find.text('NORMAL 1.0x'), findsOneWidget);
      expect(find.text('SLOW 0.65x'), findsOneWidget);
      expect(find.text("Can't listen now"), findsOneWidget);
      expect(find.text('Use Keyboard'), findsNothing);
      expect(find.byType(TextField), findsNothing);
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
      expect(find.textContaining('3/5'), findsOneWidget);
    });

    testWidgets(
        'mistake review re-queues wrong answer and force-close resumes exact quiz step',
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

      await tester.tap(find.text('Skip to Quiz'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      final firstEx = lesson.exercises.first;
      final wrongIdx = (firstEx.correctIndex + 1) % firstEx.options.length;
      final wrongOptionFinder = find.text(firstEx.options[wrongIdx]);
      await tester.ensureVisible(wrongOptionFinder);
      await tester.pump();
      await tester.tap(wrongOptionFinder);
      await tester.pump();
      await tester.tap(find.text('CHECK'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.textContaining('review this at the end'), findsOneWidget);

      await tester.tap(find.text('CONTINUE'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('2/${lesson.exercises.length + 1}'), findsOneWidget);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();

      final savedQuiz = await db.loadActiveLessonSession();
      expect(savedQuiz, isNotNull);
      expect(savedQuiz!.phase, ActiveLessonSession.phaseQuiz);
      expect(savedQuiz.currentIndex, 1);
      expect(savedQuiz.retryExerciseIds, contains(firstEx.id));

      final reopenedQuizState = AppState(
        db: db,
        curriculum: CurriculumRepository(),
        audio: _RecordingAudioService(),
      );
      await reopenedQuizState.saveActiveSession(savedQuiz);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: LessonScreen(
            key: const ValueKey('reopened_quiz'),
            appState: reopenedQuizState,
            unit: unit,
            lesson: lesson,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 350));
      expect(
        find.text('Resumed at Step 2 of ${lesson.exercises.length + 1}'),
        findsOneWidget,
      );

      await tester.tap(find.byIcon(Icons.menu_book_rounded));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Lesson Vocab Cards'), findsOneWidget);
    });
  });

  group('Zero-Token Public GitHub Releases Updater & MascotAvatar', () {
    test(
        'UpdateService queries public releases endpoint anonymously with zero tokens',
        () async {
      Uri? capturedUri;
      Map<String, String>? capturedHeaders;

      final mockClient = MockClient((request) async {
        capturedUri = request.url;
        capturedHeaders = request.headers;
        return http.Response(
          jsonEncode({
            'tag_name': 'v1.2.0',
            'body': 'Word Bank polish and speaking-first lessons!',
            'html_url':
                'https://github.com/siwakotiutsav/spanish-lingo-releases/releases/tag/v1.2.0',
            'assets': [
              {
                'name': 'app-release.apk',
                'size': 55000000,
                'browser_download_url':
                    'https://github.com/siwakotiutsav/spanish-lingo-releases/releases/download/v1.2.0/app-release.apk',
              },
            ],
          }),
          200,
        );
      });

      final service = UpdateService(
        client: mockClient,
        versionProvider: () async => '1.1.0',
      );
      final result = await service.checkForUpdates();

      expect(
        capturedUri.toString(),
        'https://api.github.com/repos/siwakotiutsav/spanish-lingo-releases/releases/latest',
      );
      expect(capturedHeaders?.containsKey('Authorization'), isFalse);
      expect(result.status, UpdateCheckStatus.updateAvailable);
      expect(result.release?.tagName, 'v1.2.0');
    });

    testWidgets(
        'ProfileScreen shows manual zero-token Check for Updates with no PAT input',
        (tester) async {
      final mockClient = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'tag_name': 'v1.1.0',
            'body': 'Latest build',
            'html_url': '',
            'assets': [],
          }),
          200,
        );
      });

      final appState = AppState(
        db: _InMemoryDatabaseService(),
        curriculum: CurriculumRepository(),
        audio: _RecordingAudioService(),
      );
      final updateService = UpdateService(
        client: mockClient,
        versionProvider: () async => '1.1.0',
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: ProfileScreen(
              appState: appState,
              updateService: updateService,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.textContaining('Personal Access Token'), findsNothing);
      expect(find.byType(TextField), findsNothing);

      await tester.scrollUntilVisible(
        find.text('CHECK FOR UPDATES'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump();
      await tester.tap(find.text('CHECK FOR UPDATES'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text("You're on the latest version! (v1.1.0)"), findsOneWidget);
    });

    testWidgets('MascotAvatar renders all 4 emotional states cleanly',
        (tester) async {
      bool tapped = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: ThemeMode.dark,
          home: Scaffold(
            body: Column(
              children: [
                const Row(
                  children: [
                    MascotAvatar(mood: MascotMood.idle, size: 60),
                    MascotAvatar(mood: MascotMood.happy, size: 60),
                    MascotAvatar(mood: MascotMood.encouraging, size: 60),
                    MascotAvatar(mood: MascotMood.celebrating, size: 60),
                  ],
                ),
                TactileButton(
                  onPressed: () => tapped = true,
                  child: const Text('START'),
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.byType(MascotAvatar), findsNWidgets(4));
      await tester.tap(find.text('START'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(tapped, isTrue);
    });
  });
}
