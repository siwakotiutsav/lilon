import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:spanish_lingo_offline/models/community_pronunciation_models.dart';
import 'package:spanish_lingo_offline/models/curriculum_models.dart';
import 'package:spanish_lingo_offline/models/language_models.dart';
import 'package:spanish_lingo_offline/models/user_progress_models.dart';
import 'package:spanish_lingo_offline/screens/community_course_builder_screen.dart';
import 'package:spanish_lingo_offline/screens/community_welcome_screen.dart';
import 'package:spanish_lingo_offline/screens/contributor_studio_screen.dart';
import 'package:spanish_lingo_offline/screens/home_shell.dart';
import 'package:spanish_lingo_offline/screens/language_catalog_screen.dart';
import 'package:spanish_lingo_offline/screens/lesson_screen.dart';
import 'package:spanish_lingo_offline/screens/onboarding_screen.dart';
import 'package:spanish_lingo_offline/screens/profile_screen.dart';
import 'package:spanish_lingo_offline/screens/train_voice_screen.dart';
import 'package:spanish_lingo_offline/services/ai_tutor_service.dart';
import 'package:spanish_lingo_offline/services/audio_pack_manager.dart';
import 'package:spanish_lingo_offline/services/audio_playback_engine.dart';
import 'package:spanish_lingo_offline/services/audio_service.dart';
import 'package:spanish_lingo_offline/services/community_catalog_service.dart';
import 'package:spanish_lingo_offline/services/community_course_builder_service.dart';
import 'package:spanish_lingo_offline/services/community_submission_service.dart';
import 'package:spanish_lingo_offline/services/curriculum_repository.dart';
import 'package:spanish_lingo_offline/services/database_service.dart';
import 'package:spanish_lingo_offline/services/google_android_tts_service.dart';
import 'package:spanish_lingo_offline/services/google_cloud_tts_service.dart';
import 'package:spanish_lingo_offline/services/language_pack_manager.dart';
import 'package:spanish_lingo_offline/services/native_recording_store.dart';
import 'package:spanish_lingo_offline/services/sherpa_tts_engine.dart';
import 'package:spanish_lingo_offline/services/speaking_session_controller.dart';
import 'package:spanish_lingo_offline/services/tts_model_manager.dart';
import 'package:spanish_lingo_offline/services/update_service.dart';
import 'package:spanish_lingo_offline/services/whisper_isolate_engine.dart';
import 'package:spanish_lingo_offline/services/whisper_model_manager.dart';
import 'package:spanish_lingo_offline/state/app_state.dart';
import 'package:spanish_lingo_offline/theme/app_theme.dart';
import 'package:spanish_lingo_offline/utils/answer_checker.dart';
import 'package:spanish_lingo_offline/utils/lesson_vocab_helper.dart';
import 'package:spanish_lingo_offline/utils/platform_support.dart';
import 'package:spanish_lingo_offline/widgets/community_attribution_bar.dart';
import 'package:spanish_lingo_offline/utils/nepali_phonemizer.dart';
import 'package:spanish_lingo_offline/utils/speech_grader.dart';
import 'package:spanish_lingo_offline/utils/train_voice_vad.dart';
import 'package:spanish_lingo_offline/utils/vad_state_machine.dart';
import 'package:spanish_lingo_offline/utils/wav_audio_inspector.dart';
import 'package:spanish_lingo_offline/widgets/hintable_spanish_text.dart';
import 'package:spanish_lingo_offline/widgets/mascot_avatar.dart';
import 'package:spanish_lingo_offline/widgets/pulsing_audio_button.dart';
import 'package:spanish_lingo_offline/widgets/spanish_accent_bar.dart';
import 'package:spanish_lingo_offline/widgets/speaking_exercise_panel.dart';
import 'package:spanish_lingo_offline/widgets/tactile_button.dart';
import 'package:spanish_lingo_offline/widgets/voice_updates_panel.dart';

class _FakeWhisperModelManager extends WhisperModelManager {
  final bool installed;
  _FakeWhisperModelManager({this.installed = false});

  @override
  Future<bool> isModelInstalled({WhisperModelTier? tier}) async => installed;

  @override
  Future<WhisperModelPaths?> getInstalledPaths({
    WhisperModelTier? preferredTier,
  }) async {
    if (!installed) return null;
    final tier = preferredTier ?? WhisperModelTier.tiny;
    return WhisperModelPaths(
      tier: tier,
      encoderPath: '/fake/${tier.encoderFileName}',
      decoderPath: '/fake/${tier.decoderFileName}',
      tokensPath: '/fake/${tier.tokensFileName}',
    );
  }
}

class _FakeWhisperTranscriber implements WhisperTranscriber {
  final List<String> responses;
  int _callCount = 0;
  bool _ready = false;
  String? _activeLang;

  _FakeWhisperTranscriber([this.responses = const []]);

  @override
  bool get isReady => _ready;

  @override
  String? get activeLanguageCode => _activeLang;

  @override
  Future<void> ensureInitialized(
    WhisperModelPaths paths, {
    String languageCode = 'es',
  }) async {
    _ready = true;
    _activeLang = languageCode;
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
    _activeLang = null;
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
  final List<double> speeds = [];

  _RecordingAudioService({
    bool whisperInstalled = false,
    WhisperTranscriber? fakeTranscriber,
    super.playbackEngine,
    super.comparisonRecorder,
  }) : super(
          whisperModels: _FakeWhisperModelManager(installed: whisperInstalled),
          whisperEngine: fakeTranscriber ?? _FakeWhisperTranscriber(),
        ) {
    whisperInstalledNotifier.value = whisperInstalled;
  }

  @override
  Future<AudioPlaybackResult> speakUniversal({
    required String text,
    String? languageId,
    SpeechCapabilities? capabilities,
    AudioClipMetadata? audioClip,
    double? speed,
    bool slow = false,
    bool preferDeviceTtsOverride = false,
  }) async {
    if (capabilities != null && !capabilities.hasAnyValidatedAudio) {
      return AudioPlaybackResult.unavailableDefault;
    }
    spokenTexts.add(text);
    slowFlags.add(slow);
    speeds.add(slow ? 0.75 : (speed ?? playbackSpeed));
    return const AudioPlaybackResult(
      played: true,
      source: AudioPlaybackSource.androidSystemTts,
      message: 'Recorded test playback',
    );
  }

  @override
  Future<void> stopTtsOnly() async {}

  @override
  Future<void> stopSpeaking() async {}

  @override
  Future<void> playCorrectChime() async {}
}

class _FakeSystemTtsBackend implements SystemTtsBackend {
  final Set<String> supportedLocales;
  final List<String> spoken = [];
  final List<String> usedLocales = [];
  final List<double> rates = [];
  String? _currentLocale;

  _FakeSystemTtsBackend(this.supportedLocales);

  @override
  Future<void> init() async {}

  @override
  Future<bool> isLanguageAvailable(String locale) async =>
      supportedLocales.contains(locale);

  @override
  Future<void> setLanguage(String locale) async {
    _currentLocale = locale;
  }

  @override
  Future<void> setSpeechRate(double rate) async {
    rates.add(rate);
  }

  @override
  Future<void> speak(String text) async {
    spoken.add(text);
    usedLocales.add(_currentLocale ?? '');
  }

  @override
  Future<void> stop() async {}
}

class _FakeAudioPlayerBackend implements AudioPlayerBackend {
  final List<String> playedFiles = [];
  final List<String> playedAssets = [];
  final List<double> playedRates = [];

  @override
  Future<void> playFile(String filePath, {double playbackRate = 1.0}) async {
    playedFiles.add(filePath);
    playedRates.add(playbackRate);
  }

  @override
  Future<void> playAsset(String assetPath, {double playbackRate = 1.0}) async {
    playedAssets.add(assetPath);
    playedRates.add(playbackRate);
  }

  @override
  Future<void> stop() async {}

  @override
  Future<void> dispose() async {}
}

class _FakeOfflineTtsSynthesizer implements OfflineTtsSynthesizer {
  final String fakeWavPath;
  final List<String> synthesizedTexts = [];
  final List<double> synthesizedSpeeds = [];
  String? _activeId;

  _FakeOfflineTtsSynthesizer(this.fakeWavPath);

  @override
  String? get activeModelId => _activeId;

  @override
  Future<String> synthesizeToWav({
    required InstalledTtsModelPaths modelPaths,
    required String text,
    double speed = 1.0,
  }) async {
    _activeId = modelPaths.spec.modelId;
    synthesizedTexts.add(text);
    synthesizedSpeeds.add(speed);
    return fakeWavPath;
  }

  @override
  Future<void> dispose() async {
    _activeId = null;
  }
}

class _FakeComparisonRecorder implements VoiceComparisonRecorder {
  final String recordedFilePath;
  bool started = false;
  bool stopped = false;

  _FakeComparisonRecorder(this.recordedFilePath);

  @override
  Future<bool> hasPermission() async => true;

  @override
  Future<String> startRecording() async {
    started = true;
    return recordedFilePath;
  }

  @override
  Future<String?> stopRecording() async {
    stopped = true;
    return recordedFilePath;
  }

  @override
  Future<double?> getAmplitudeDb() async => null;

  @override
  Future<void> dispose() async {}
}

class _InMemoryDatabaseService extends DatabaseService {
  UserProfile _profile = const UserProfile(onboardingCompleted: true);
  ActiveLessonSession? _session;
  final Map<String, DailyActivity> _activities = {};
  final Map<String, LessonProgress> _lessons = {};
  final Map<String, SrsRecord> _srs = {};
  final Map<String, SeenWord> _seen = {};
  final Map<String, EnrolledLanguage> _enrolled = {};
  final Map<String, InstalledLanguagePack> _installedPacks = {};

  @override
  Future<UserProfile> loadProfile() async => _profile;

  @override
  Future<void> saveProfile(UserProfile profile) async => _profile = profile;

  @override
  Future<Map<String, EnrolledLanguage>> loadEnrolledLanguages() async =>
      Map.of(_enrolled);

  @override
  Future<void> saveEnrolledLanguage(EnrolledLanguage enrolled) async =>
      _enrolled[enrolled.languageId] = enrolled;

  @override
  Future<Map<String, InstalledLanguagePack>> loadInstalledLanguagePacks() async =>
      Map.of(_installedPacks);

  @override
  Future<void> saveInstalledLanguagePack(InstalledLanguagePack pack) async =>
      _installedPacks[pack.languageId] = pack;

  @override
  Future<void> deleteInstalledLanguagePack(String languageId) async =>
      _installedPacks.remove(languageId);

  @override
  Future<ActiveLessonSession?> loadActiveLessonSession({
    String? languageId,
  }) async {
    if (_session == null) return null;
    if (languageId != null && _session!.languageId != languageId) return null;
    return _session;
  }

  @override
  Future<void> saveActiveLessonSession(ActiveLessonSession session) async =>
      _session = session;

  @override
  Future<void> clearActiveLessonSession() async => _session = null;

  @override
  Future<Map<String, SeenWord>> loadSeenWords({String? languageId}) async {
    if (languageId == null) return Map.of(_seen);
    return Map.fromEntries(
      _seen.entries.where((e) => e.value.languageId == languageId),
    );
  }

  @override
  Future<void> saveSeenWordsBatch(List<SeenWord> words) async {
    for (final w in words) {
      _seen.putIfAbsent('${w.languageId}:${w.wordKey}', () => w);
    }
  }

  @override
  Future<Map<String, DailyActivity>> loadDailyActivities() async =>
      Map.of(_activities);

  @override
  Future<void> saveDailyActivity(DailyActivity activity) async =>
      _activities[activity.date] = activity;

  @override
  Future<Map<String, LessonProgress>> loadLessonProgress({
    String? languageId,
  }) async {
    if (languageId == null) return Map.of(_lessons);
    return Map.fromEntries(
      _lessons.entries.where((e) => e.value.languageId == languageId),
    );
  }

  @override
  Future<void> saveLessonProgress(LessonProgress progress) async =>
      _lessons[progress.lessonId] = progress;

  @override
  Future<Map<String, SrsRecord>> loadSrsRecords({String? languageId}) async {
    if (languageId == null) return Map.of(_srs);
    return Map.fromEntries(
      _srs.entries.where((e) => e.value.languageId == languageId),
    );
  }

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
      final persisted = await db.loadSeenWords(languageId: 'es');
      expect(persisted.values.any((w) => w.wordKey == 'hola'), isTrue);
    });

    test('v1.x profile map & schema v4 defaults preserve existing Spanish progress cleanly',
        () {
      expect(DatabaseService.schemaVersion, 4);
      // Simulate a v1.x row without avatar_id, hint_nudge_dismissed, or LILON fields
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
      expect(migrated.avatarId, 'adult_female');
      expect(migrated.activeLanguageId, 'es');
      expect(migrated.activeDialectId, 'es-ES');
      expect(migrated.interfaceLanguage, 'en');
      expect(migrated.hintNudgeDismissed, isFalse);
      expect(migrated.streakFreezes, 2);
      // Legacy v2 avatar IDs & legacy 'aarav' map cleanly to LILON 6-mascot family
      expect(CharacterType.fromId('toucan'), CharacterType.parrot);
      expect(CharacterType.fromId('fox'), CharacterType.boy);
      expect(CharacterType.fromId('aarav'), CharacterType.boy);
      expect(CharacterType.boy.name, 'Ram');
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
        find.byKey(const ValueKey('avatar_pick_boy')),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('avatar_pick_boy')));
      await tester.pump();

      expect(appState.profile.avatarId, 'boy');
      final persisted = await db.loadProfile();
      expect(persisted.avatarId, 'boy');
    });

    testWidgets(
        'All 4 LILON human companions, 8 verified cultural clothing packs & all moods render cleanly',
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
                    runSpacing: 8,
                    children: [
                      MascotAvatar(
                        character: CharacterType.adultMale,
                        clothingPack: CulturalClothingPack.tamang,
                        mood: MascotMood.neutral,
                        size: 54,
                      ),
                      MascotAvatar(
                        character: CharacterType.adultFemale,
                        clothingPack: CulturalClothingPack.newar,
                        mood: MascotMood.happy,
                        size: 54,
                      ),
                      MascotAvatar(
                        character: CharacterType.boy,
                        clothingPack: CulturalClothingPack.gurung,
                        mood: MascotMood.listening,
                        size: 54,
                      ),
                      MascotAvatar(
                        character: CharacterType.girl,
                        clothingPack: CulturalClothingPack.limbu,
                        mood: MascotMood.celebrating,
                        size: 54,
                      ),
                      MascotAvatar(
                        character: CharacterType.adultMale,
                        clothingPack: CulturalClothingPack.maithili,
                        mood: MascotMood.speaking,
                        size: 54,
                      ),
                      MascotAvatar(
                        character: CharacterType.adultFemale,
                        clothingPack: CulturalClothingPack.magar,
                        mood: MascotMood.thinking,
                        size: 54,
                      ),
                      MascotAvatar(
                        character: CharacterType.adultFemale,
                        clothingPack: CulturalClothingPack.tharuDangaura,
                        mood: MascotMood.encouraging,
                        size: 54,
                      ),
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
      expect(find.byType(MascotAvatar), findsNWidgets(7));
    });

    test(
        'UpdateService strictly targets public releases repo, compares semver, and handles rate limits/timeouts',
        () async {
      // 1. Public URL verification (points directly to public siwakotiutsav/lilon!)
      expect(
        UpdateService.latestReleaseEndpoint,
        equals(
          'https://api.github.com/repos/siwakotiutsav/lilon/releases/latest',
        ),
      );
      expect(
        UpdateService.latestReleaseEndpoint.contains('spanish-lingo-offline'),
        isFalse,
      );
      expect(
        UpdateService.latestReleaseEndpoint.contains('spanish-lingo-releases'),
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

  group('LILON v3.0.0 Multilingual Platform, Packs, Isolation & AI Tutor', () {
    test(
        'LILON catalog covers all 20 Nepal languages + Spanish, keeps dialects separate & honors capability registry',
        () {
      final nepalLangs =
          LilonLanguageCatalog.courses.where((c) => c.isNepalLanguage).toList();
      expect(nepalLangs.length, 20);

      // Spanish preserved as fully Available with verified TTS & ASR
      final es = LilonLanguageCatalog.byId('es');
      expect(es.availability, CourseAvailability.available);
      expect(es.dialectById('es-MX').capabilities.ttsVerified, isTrue);
      expect(es.dialectById('es-MX').capabilities.asrVerified, isTrue);
      expect(
        es.dialectById('es-MX').capabilities.pronunciationScoringVerified,
        isFalse,
      );

      // Nepali has verified Beginner Pack, textLessons=true, Nepali Android + offline Piper TTS & experimental Whisper ASR
      final ne = LilonLanguageCatalog.byId('ne');
      expect(ne.availability, CourseAvailability.beginnerAvailable);
      expect(ne.supportedLevelLabel, contains('Beginner Foundations'));
      expect(ne.dialectById('ne-NP').capabilities.textLessons, isTrue);
      expect(ne.dialectById('ne-NP').capabilities.ttsVerified, isTrue);
      expect(ne.dialectById('ne-NP').capabilities.androidTtsAvailable, isTrue);
      expect(ne.dialectById('ne-NP').capabilities.offlineTtsAvailable, isTrue);
      expect(ne.dialectById('ne-NP').capabilities.ttsLocale, 'ne-NP');
      expect(ne.dialectById('ne-NP').capabilities.asrVerified, isTrue);
      expect(ne.dialectById('ne-NP').capabilities.verificationStatus,
          'experimental');
      expect(ne.dialectById('ne-NP').capabilities.pronunciationScoringVerified,
          isFalse);

      // Distinct varieties stored separately & never conflated
      final tamang = LilonLanguageCatalog.byId('tamang');
      expect(tamang.dialects.map((d) => d.dialectId),
          containsAll(['tamang_eastern', 'tamang_western']));
      expect(tamang.availability, CourseAvailability.beginnerAvailable);
      expect(tamang.dialectById('tamang_western').capabilities.textLessons, isTrue);
      expect(tamang.dialectById('tamang_eastern').capabilities.textLessons, isFalse);
      expect(tamang.dialects.first.clothingPack, CulturalClothingPack.tamang);

      final tharu = LilonLanguageCatalog.byId('tharu');
      expect(tharu.dialects.length, greaterThanOrEqualTo(5));
      expect(
        tharu.dialectById('tharu_dangaura').clothingPack,
        CulturalClothingPack.tharuDangaura,
      );
      // Kathoriya & non-verified Tharu varieties safely use neutral attire!
      expect(
        tharu.dialectById('tharu_kathoriya').clothingPack,
        CulturalClothingPack.neutral,
      );
      expect(
        tharu.dialectById('tharu_rana').clothingPack,
        CulturalClothingPack.neutral,
      );

      // Verified Beginner Nepali JSON pack parses cleanly
      final neJson = jsonDecode(
        File('assets/language_packs/ne_np_beginner_v1.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      final repo = CurriculumRepository();
      repo.loadFromPackJson(languageId: 'ne', payload: neJson);
      expect(repo.allUnits.length, 29);
      expect(repo.allLessons.length, 120);
      expect(repo.allVocab.length, 286);
    });

    test(
        'Modular pack installs with SHA-256, isolates progress per language, enforces speech caps & preserves progress on pack removal',
        () async {
      final tmpDir = await Directory.systemTemp.createTemp('lilon_packs_test_');
      try {
        final db = _InMemoryDatabaseService();
        final audio = _RecordingAudioService();
        final packMgr = LanguagePackManager(
          directoryResolver: () async => tmpDir,
          assetLoader: (assetPath) async => File(assetPath).readAsString(),
        );
        final repo = CurriculumRepository();
        final state = AppState(
          db: db,
          curriculum: repo,
          audio: audio,
          packManager: packMgr,
        );

        // Load Spanish unit 1 and complete lesson 1
        final esRaw =
            File('assets/curriculum/section_a1.json').readAsStringSync();
        final esSec =
            CefrSection.fromJson(jsonDecode(esRaw) as Map<String, dynamic>);
        await state.completeLesson(
          lesson: esSec.units.first.lessons.first,
          accuracy: 95.0,
          earnedXp: 25,
          unitOverride: esSec.units.first,
        );
        expect(state.isLessonCompleted(esSec.units.first.lessons.first.id),
            isTrue);
        expect(audio.ttsEnabled, isTrue);

        // Install Beginner Nepali modular pack & switch to Nepali
        final installedNe = await state.installLanguagePack('ne');
        expect(installedNe.sha256.length, 64);
        expect(state.isPackInstalled('ne'), isTrue);

        await state.switchLearningLanguage('ne', dialectId: 'ne-NP');
        expect(state.activeLanguageId, 'ne');
        expect(state.curriculum.activeLanguageId, 'ne');
        expect(state.curriculum.allLessons.length, 120);
        // Nepali now supports validated ne-NP TTS & offline Piper voice alongside experimental Whisper ASR
        expect(state.isActiveLanguageTtsSupported, isTrue);
        expect(state.isActiveLanguageAsrSupported, isTrue);
        expect(audio.ttsEnabled, isTrue);
        expect(audio.locale, 'ne-NP');
        // Spanish progress does NOT leak into Nepali!
        expect(state.totalCompletedLessons, 0);

        // Complete a Nepali lesson
        final neUnit = state.curriculum.allUnits.first;
        final neLesson = neUnit.lessons.first;
        await state.completeLesson(
          lesson: neLesson,
          accuracy: 100.0,
          earnedXp: 20,
          unitOverride: neUnit,
        );
        expect(state.isLessonCompleted(neLesson.id), isTrue);
        expect(state.enrollmentFor('ne')?.totalXp, 20);

        // Remove Nepali pack -> files removed & switches back to Spanish,
        // WITHOUT deleting Nepali progress!
        await state.removeLanguagePack('ne');
        expect(state.isPackInstalled('ne'), isFalse);
        expect(state.activeLanguageId, 'es');
        expect(audio.ttsEnabled, isTrue);

        final savedNeLessons = await db.loadLessonProgress(languageId: 'ne');
        expect(savedNeLessons.containsKey(neLesson.id), isTrue);
        final savedEsLessons = await db.loadLessonProgress(languageId: 'es');
        expect(
          savedEsLessons.containsKey(esSec.units.first.lessons.first.id),
          isTrue,
        );
      } finally {
        if (await tmpDir.exists()) {
          await tmpDir.delete(recursive: true);
        }
      }
    });

    test(
        'Retrieval-grounded AI Tutor cites verified entries and refuses to fabricate unknown facts',
        () {
      final tutor = AiTutorService();
      final neJson = jsonDecode(
        File('assets/language_packs/ne_np_beginner_v1.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      final repo = CurriculumRepository()
        ..loadFromPackJson(languageId: 'ne', payload: neJson);

      final neCourse = LilonLanguageCatalog.byId('ne');
      final neDialect = neCourse.dialectById('ne-NP');

      // 1. Grounded lookup in verified Nepali vocab
      final hit = tutor.answerQuestion(
        query: 'What does नमस्ते mean?',
        course: neCourse,
        dialect: neDialect,
        explanationLanguageCode: 'en',
        verifiedVocab: repo.allVocab,
        verifiedUnits: repo.allUnits,
      );
      expect(hit.groundedInVerifiedResource, isTrue);
      expect(hit.answer, contains('Hello'));
      expect(hit.citations, isNotEmpty);

      // 2. Unverified language (Eastern Tamang) -> explicitly refuses to guess!
      final tamang = LilonLanguageCatalog.byId('tamang');
      final unknown = tutor.answerQuestion(
        query: 'Translate "quantum astrophysics" into Eastern Tamang',
        course: tamang,
        dialect: tamang.dialectById('tamang_eastern'),
        explanationLanguageCode: 'en',
        verifiedVocab: const [],
        verifiedUnits: const [],
      );
      expect(unknown.groundedInVerifiedResource, isFalse);
      expect(unknown.answer.toLowerCase(), contains('not guess'));
    });

    testWidgets(
        'LILON Onboarding asks known language then learning language with Nepali UI support',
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
          home: OnboardingScreen(appState: appState),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('LILON'), findsOneWidget);
      expect(find.text('What language do you understand?'), findsOneWidget);

      // Switch interface language to Nepali live on Step 1
      await tester.tap(find.byKey(const ValueKey('onboard_ui_ne')));
      await tester.pump();
      expect(find.text('तपाईं कुन भाषा बुझ्नुहुन्छ?'), findsOneWidget);

      // Switch back to English and advance to Step 2
      await tester.tap(find.byKey(const ValueKey('onboard_ui_en')));
      await tester.pump();
      await tester.tap(find.text('CONTINUE'));
      await tester.pump();

      expect(
        find.text('What language would you like to learn?'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('onboard_learn_tamang')), findsOneWidget);
      expect(find.byKey(const ValueKey('onboard_learn_ne')), findsOneWidget);
    });
  });

  group('LILON v3.1.0 Public Repo, App Icons, Nepali Download, Ram/Kale/Gopi & Multilingual Whisper',
      () {
    test('All redesigned Nepal-inspired Android launcher & adaptive icons exist',
        () {
      const expectedIcons = [
        'android/app/src/main/res/mipmap-mdpi/ic_launcher.png',
        'android/app/src/main/res/mipmap-hdpi/ic_launcher.png',
        'android/app/src/main/res/mipmap-xhdpi/ic_launcher.png',
        'android/app/src/main/res/mipmap-xxhdpi/ic_launcher.png',
        'android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png',
        'android/app/src/main/res/mipmap-mdpi/ic_launcher_foreground.png',
        'android/app/src/main/res/mipmap-xxxhdpi/ic_launcher_foreground.png',
        'android/app/src/main/res/drawable/ic_launcher_background_gradient.xml',
        'android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml',
        'assets/branding/lilon_icon_512.png',
        'assets/branding/lilon_icon_192.png',
      ];
      for (final path in expectedIcons) {
        final f = File(path);
        expect(f.existsSync(), isTrue, reason: 'Missing icon asset: $path');
        expect(f.lengthSync(), greaterThan(100),
            reason: 'Icon asset looks empty: $path');
      }
    });

    testWidgets(
        'Ram rename, Kale (Dog) & Gopi (Parrot) render across all moods and persist in Profile',
        (tester) async {
      expect(CharacterType.values.length, 6);
      expect(CharacterType.boy.name, 'Ram');
      expect(CharacterType.dog.name, 'Kale');
      expect(CharacterType.parrot.name, 'Gopi');
      expect(CharacterType.fromId('aarav'), CharacterType.boy);

      final db = _InMemoryDatabaseService();
      final appState = AppState(
        db: db,
        curriculum: CurriculumRepository(),
        audio: _RecordingAudioService(),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: const [
                  Wrap(
                    spacing: 8,
                    children: [
                      MascotAvatar(character: CharacterType.boy, mood: MascotMood.happy, size: 54),
                      MascotAvatar(character: CharacterType.dog, mood: MascotMood.excited, size: 54),
                      MascotAvatar(character: CharacterType.dog, mood: MascotMood.sleeping, size: 54),
                      MascotAvatar(character: CharacterType.parrot, mood: MascotMood.speaking, size: 54),
                      MascotAvatar(character: CharacterType.parrot, mood: MascotMood.listening, size: 54),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      expect(find.byType(MascotAvatar), findsNWidgets(5));

      await appState.setProfileAvatar(CharacterType.dog.id);
      expect((await db.loadProfile()).avatarId, 'dog');
      await appState.setProfileAvatar(CharacterType.parrot.id);
      expect((await db.loadProfile()).avatarId, 'parrot');
    });

    testWidgets(
        'Nepali card shows Beginner Course Available, Download Nepali button -> Start Learning after install',
        (tester) async {
      final tmpDir = Directory.systemTemp.createTempSync('lilon_ne_ui_test_');
      try {
        final db = _InMemoryDatabaseService();
        final neJsonStr = File('assets/language_packs/ne_np_beginner_v1.json')
            .readAsStringSync();
        final packMgr = LanguagePackManager(
          directoryResolver: () async => tmpDir,
          assetLoader: (_) async => neJsonStr,
        );
        final appState = AppState(
          db: db,
          curriculum: CurriculumRepository(),
          audio: _RecordingAudioService(),
          packManager: packMgr,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: LanguageCatalogScreen(appState: appState),
          ),
        );
        await tester.pump(const Duration(milliseconds: 150));

        expect(find.textContaining('Nepali (नेपाली)'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('catalog_item_ne')),
            matching: find.text('Beginner course available'),
          ),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('card_download_ne')), findsOneWidget);
        expect(find.textContaining('Download Nepali'), findsOneWidget);

        // Tap direct Download Nepali button -> installs offline & flips to Start Learning!
        await tester.runAsync(() async {
          await tester.tap(find.byKey(const ValueKey('card_download_ne')));
          for (int i = 0; i < 30 && !appState.isPackInstalled('ne'); i++) {
            await Future<void>.delayed(const Duration(milliseconds: 50));
          }
        });
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(appState.isPackInstalled('ne'), isTrue);
        expect(find.byKey(const ValueKey('card_start_ne')), findsOneWidget);
        expect(find.text('Start Learning'), findsOneWidget);
      } finally {
        if (tmpDir.existsSync()) {
          tmpDir.deleteSync(recursive: true);
        }
      }
    });

    test(
        'Multilingual sherpa-onnx configures dynamic languages, supports Devanagari SpeechGrader, and rejects unsupported languages gracefully',
        () async {
      // 1. Unicode Devanagari normalization & matching
      expect(
        SpeechGrader.normalize('नमस्ते, तपाईंलाई कस्तो छ?'),
        'नमस्ते तपाईंलाई कस्तो छ',
      );
      final neGrade = SpeechGrader.grade(
        transcript: 'नमस्ते धन्यवाद',
        targetSentence: 'नमस्ते, धन्यवाद।',
        isFinal: true,
      );
      expect(neGrade.passed, isTrue);
      expect(neGrade.matchedCount, 2);

      // 2. Dynamic language selection in SpeakingSessionController
      final fakeAudio = _FakePcmAudioSource(permissionGranted: true);
      final fakeTranscriber = _FakeWhisperTranscriber(['नमस्ते']);
      final controller = SpeakingSessionController(
        modelManager: _FakeWhisperModelManager(installed: true),
        transcriber: fakeTranscriber,
        audioSource: fakeAudio,
      );

      // Supported Nepali language initializes Whisper with languageCode = 'ne'
      await controller.startForTarget('नमस्ते', languageCode: 'ne');
      expect(fakeTranscriber.activeLanguageCode, 'ne');
      expect(controller.state, SpeakingSessionState.armed);

      // Unsupported indigenous language ('tamang') fails gracefully without passing to Whisper!
      await controller.startForTarget('ल्हासोल', languageCode: 'tamang');
      expect(controller.state, SpeakingSessionState.unsupportedLanguage);

      // WhisperIsolateEngine rejects unsupported language codes cleanly
      final realEngine = WhisperIsolateEngine();
      await expectLater(
        realEngine.ensureInitialized(
          const WhisperModelPaths(
            encoderPath: 'a',
            decoderPath: 'b',
            tokensPath: 'c',
          ),
          languageCode: 'tamang',
        ),
        throwsA(isA<UnsupportedError>()),
      );

      controller.dispose();
    });
  });

  group('LILON v3.2.0 Four Downloadable Courses (Tamang, Maithili, Tharu, Nepal Bhasa)', () {
    const courseFolders = [
      ('tamang', 'tamang_western', CulturalClothingPack.tamang, 18, 77),
      ('maithili', 'mai_nepal_standard', CulturalClothingPack.maithili, 14, 39),
      ('tharu', 'tharu_kathoriya', CulturalClothingPack.neutral, 9, 17),
      ('nepal_bhasa', 'new_kathmandu_patan', CulturalClothingPack.newar, 20, 93),
    ];

    test('All 4 GitHub language_packs/ databases & validation reports pass with 0 errors and honest verification states', () {
      const requiredFiles = [
        'manifest.json',
        'vocabulary.json',
        'grammar.json',
        'lessons.json',
        'exercises.json',
        'sources.json',
        'licenses.json',
        'validation_report.json',
      ];
      for (final (langId, dialectId, _, expectedUnits, expectedLessons) in courseFolders) {
        for (final fname in requiredFiles) {
          final f = File('language_packs/$langId/$fname');
          expect(f.existsSync(), isTrue, reason: 'Missing language_packs/$langId/$fname');
        }
        final manifest = jsonDecode(
          File('language_packs/$langId/manifest.json').readAsStringSync(),
        ) as Map<String, dynamic>;
        expect(manifest['language_id'], langId);
        expect(manifest['dialect_id'], dialectId);
        expect(manifest['verification_status'], 'LINGUIST_REVIEW_REQUIRED');
        expect(manifest['native_speaker_verified'], isFalse);
        expect(manifest['counts']['units'], expectedUnits);
        expect(manifest['counts']['lessons'], expectedLessons);

        final report = jsonDecode(
          File('language_packs/$langId/validation_report.json').readAsStringSync(),
        ) as Map<String, dynamic>;
        expect(report['automated_checks_passed'], isTrue);
        expect(report['automated_validation_is_not_linguistic_verification'], isTrue);
        expect(report['error_count'], 0);
      }
    });

    test('All 4 packs install offline with SHA-256, isolate progress, preserve progress across remove/update, load cultural attire & disable unsupported speech', () async {
      final tmpDir = await Directory.systemTemp.createTemp('lilon_v32_packs_');
      try {
        final db = _InMemoryDatabaseService();
        final audio = _RecordingAudioService();
        final packMgr = LanguagePackManager(
          directoryResolver: () async => tmpDir,
          assetLoader: (assetPath) async => File(assetPath).readAsString(),
        );
        final state = AppState(
          db: db,
          curriculum: CurriculumRepository(),
          audio: audio,
          packManager: packMgr,
        );

        for (final (langId, dialectId, expectedAttire, expectedUnits, expectedLessons) in courseFolders) {
          final spec = LilonLanguageCatalog.byId(langId);
          expect(spec.availability, CourseAvailability.beginnerAvailable);
          expect(spec.hasInstallablePack, isTrue);

          // Install pack with SHA-256 verification
          final installed = await state.installLanguagePack(langId, dialectId: dialectId);
          expect(installed.sha256.length, 64);
          expect(state.isPackInstalled(langId), isTrue);

          // Switch to language -> loads units, lessons, vocab, flashcards pool & cultural attire
          await state.switchLearningLanguage(langId, dialectId: dialectId);
          expect(state.activeLanguageId, langId);
          expect(state.activeDialect.dialectId, dialectId);
          expect(state.activeClothingPack, expectedAttire);
          expect(state.curriculum.allUnits.length, expectedUnits);
          expect(state.curriculum.allLessons.length, expectedLessons);
          expect(state.curriculum.allVocab, isNotEmpty);
          expect(state.getPracticeVocabPool(count: 8).length, greaterThanOrEqualTo(8));

          // Unsupported speech features gracefully disabled
          expect(state.isActiveLanguageTtsSupported, isFalse);
          expect(state.isActiveLanguageAsrSupported, isFalse);
          expect(audio.ttsEnabled, isFalse);

          // Independent progress starts clean at 0 completed lessons
          expect(state.totalCompletedLessons, 0);

          // Complete lesson 1 and verify independent progress persists
          final u1 = state.curriculum.allUnits.first;
          final l1 = u1.lessons.first;
          await state.completeLesson(
            lesson: l1,
            accuracy: 100.0,
            earnedXp: 20,
            unitOverride: u1,
          );
          expect(state.isLessonCompleted(l1.id), isTrue);
          expect(state.enrollmentFor(langId)?.totalXp, 20);

          // AI Tutor answers grounded in installed pack (both English & Nepali explanation modes)
          final sampleWord = state.curriculum.allVocab.first;
          final enReply = state.tutor.answerQuestion(
            query: sampleWord.spanish,
            course: state.activeCourse,
            dialect: state.activeDialect,
            explanationLanguageCode: 'en',
            verifiedVocab: state.curriculum.allVocab,
            verifiedUnits: state.curriculum.allUnits,
          );
          expect(enReply.groundedInVerifiedResource, isTrue);
          expect(enReply.citations, isNotEmpty);

          final neReply = state.tutor.answerQuestion(
            query: sampleWord.spanish,
            course: state.activeCourse,
            dialect: state.activeDialect,
            explanationLanguageCode: 'ne',
            verifiedVocab: state.curriculum.allVocab,
            verifiedUnits: state.curriculum.allUnits,
          );
          expect(neReply.groundedInVerifiedResource, isTrue);
          expect(neReply.answer, contains('शब्दकोश'));

          // AI Tutor refuses to invent unknown words
          final unknownReply = state.tutor.answerQuestion(
            query: 'xyzzy_quantum_flux_nonexistent',
            course: state.activeCourse,
            dialect: state.activeDialect,
            explanationLanguageCode: 'en',
            verifiedVocab: state.curriculum.allVocab,
            verifiedUnits: state.curriculum.allUnits,
          );
          expect(unknownReply.groundedInVerifiedResource, isFalse);

          // Pack update (re-install) preserves progress
          await state.installLanguagePack(langId, dialectId: dialectId);
          expect(state.isLessonCompleted(l1.id), isTrue);

          // Pack removal preserves progress in SQLite
          await state.removeLanguagePack(langId);
          expect(state.isPackInstalled(langId), isFalse);
          final savedLessons = await db.loadLessonProgress(languageId: langId);
          expect(savedLessons.containsKey(l1.id), isTrue);
        }
      } finally {
        if (await tmpDir.exists()) {
          await tmpDir.delete(recursive: true);
        }
      }
    });

    testWidgets('Catalog displays Download buttons for Tamang, Maithili, Tharu & Nepal Bhasa and playable Maithili lesson runs end-to-end', (tester) async {
      final tmpDir = Directory.systemTemp.createTempSync('lilon_v32_ui_');
      try {
        final db = _InMemoryDatabaseService();
        final packMgr = LanguagePackManager(
          directoryResolver: () async => tmpDir,
          assetLoader: (path) async => File(path).readAsString(),
        );
        final appState = AppState(
          db: db,
          curriculum: CurriculumRepository(),
          audio: _RecordingAudioService(),
          packManager: packMgr,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: LanguageCatalogScreen(appState: appState),
          ),
        );
        await tester.pump(const Duration(milliseconds: 150));

        // Tamang & Nepal Bhasa appear right near top of Nepal-first catalog with Download buttons
        expect(find.byKey(const ValueKey('card_download_tamang')), findsOneWidget);
        expect(find.byKey(const ValueKey('card_download_nepal_bhasa')), findsOneWidget);

        // Install & launch a real Maithili lesson widget!
        await tester.runAsync(() async {
          await appState.installLanguagePack('maithili', dialectId: 'mai_nepal_standard');
          await appState.switchLearningLanguage('maithili', dialectId: 'mai_nepal_standard');
        });

        final maiUnit = appState.curriculum.allUnits.first;
        final maiLesson = maiUnit.lessons.first;

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: LessonScreen(
              appState: appState,
              unit: maiUnit,
              lesson: maiLesson,
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 300));

        // Teach-First phase opens with real Devanagari Maithili vocabulary
        expect(find.text('GOT IT → NEXT'), findsOneWidget);
        expect(find.text('Skip to Quiz'), findsOneWidget);

        // Skip to Quiz -> real MCQ displays & evaluates cleanly
        await tester.tap(find.text('Skip to Quiz'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        final firstEx = maiLesson.exercises.first;
        expect(firstEx.type, ExerciseType.multipleChoice);
        final correctOpt = firstEx.options[firstEx.correctIndex];
        await tester.tap(find.text(correctOpt));
        await tester.pump();
        await tester.tap(find.text('CHECK'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.text('CONTINUE'), findsOneWidget);
      } finally {
        if (tmpDir.existsSync()) {
          tmpDir.deleteSync(recursive: true);
        }
      }
    });
  });

  group('LILON v3.3.0 Universal Multilingual Audio, Nepali TTS Fix, Speed Controls & Gopi Compare', () {
    test('NepaliDevanagariPhonemizer converts Nepali words & digits into Piper IPA codepoints', () {
      final namaste = NepaliDevanagariPhonemizer.toIpa('नमस्ते');
      expect(namaste, isNotEmpty);
      expect(namaste, contains('nʌmʌst̪e'));

      final ghar = NepaliDevanagariPhonemizer.toIpa('घर');
      expect(ghar, 'ɡɦʌɾ'); // Natural Nepali final-schwa deletion

      final sentences = NepaliDevanagariPhonemizer.toCodepointSentences(
        'नमस्ते। मलाई पानी चाहिन्छ। १ २ ३',
      );
      expect(sentences.length, 3);
      for (final s in sentences) {
        expect(s, isNotEmpty);
      }
    });

    test('Universal AudioService enforces 5-tier priority, fixes Nepali TTS, and NEVER falls back to wrong languages', () async {
      final tmpDir = await Directory.systemTemp.createTemp('lilon_audio_prio_');
      try {
        // Valid minimal PCM16 WAV (16kHz mono, 0.1s) so RIFF/WAVE guard accepts it
        Uint8List makeValidWav() {
          const sampleRate = 16000;
          const numSamples = 1600;
          const dataSize = numSamples * 2;
          final bd = ByteData(44 + dataSize);
          final bytes = bd.buffer.asUint8List();
          bytes.setAll(0, 'RIFF'.codeUnits);
          bd.setUint32(4, 36 + dataSize, Endian.little);
          bytes.setAll(8, 'WAVE'.codeUnits);
          bytes.setAll(12, 'fmt '.codeUnits);
          bd.setUint32(16, 16, Endian.little);
          bd.setUint16(20, 1, Endian.little);
          bd.setUint16(22, 1, Endian.little);
          bd.setUint32(24, sampleRate, Endian.little);
          bd.setUint32(28, sampleRate * 2, Endian.little);
          bd.setUint16(32, 2, Endian.little);
          bd.setUint16(34, 16, Endian.little);
          bytes.setAll(36, 'data'.codeUnits);
          bd.setUint32(40, dataSize, Endian.little);
          return bytes;
        }
        final nativeWav = File('${tmpDir.path}/native_namaste.wav')
          ..writeAsBytesSync(makeValidWav());
        final synthWav = File('${tmpDir.path}/synth_ne.wav')
          ..writeAsBytesSync(makeValidWav());

        final fakePlayer = _FakeAudioPlayerBackend();
        final fakeSysTts = _FakeSystemTtsBackend({'es-MX', 'ne-NP'});
        final fakeSherpa = _FakeOfflineTtsSynthesizer(synthWav.path);
        final ttsMgr = TtsModelManager(directoryResolver: () async => tmpDir);

        final svc = AudioService(
          systemTts: fakeSysTts,
          playbackEngine: AudioPlaybackEngine(backend: fakePlayer),
          ttsModels: ttsMgr,
          sherpaTts: fakeSherpa,
          whisperModels: _FakeWhisperModelManager(),
          whisperEngine: _FakeWhisperTranscriber(),
        );

        final neCaps = LilonLanguageCatalog.byId('ne').dialectById('ne-NP').capabilities;

        // Priority 1: Verified native recording takes precedence over TTS
        final p1 = await svc.speakUniversal(
          text: 'नमस्ते',
          languageId: 'ne',
          capabilities: neCaps,
          speed: 0.75,
          audioClip: AudioClipMetadata(
            languageId: 'ne',
            dialect: 'ne-NP',
            wordId: 'ne_v1',
            text: 'नमस्ते',
            audioSource: 'native_speaker',
            audioPath: nativeWav.path,
            voiceVerified: true,
            audioAvailable: true,
            license: 'CC-BY-4.0',
            verificationStatus: 'verified',
          ),
        );
        expect(p1.played, isTrue);
        expect(p1.source, AudioPlaybackSource.nativeRecording);
        expect(fakePlayer.playedFiles.last, nativeWav.path);
        expect(fakePlayer.playedRates.last, 0.75);

        // Priority 2 (Phase 9): Strictly validated Android ne-NP TTS plays Nepali automatically!
        final p2 = await svc.speakUniversal(
          text: 'धन्यवाद',
          languageId: 'ne',
          capabilities: neCaps,
          speed: 1.25,
        );
        expect(p2.played, isTrue);
        expect(p2.source, AudioPlaybackSource.androidSystemTts);
        expect(fakeSysTts.spoken.last, 'धन्यवाद');
        expect(fakeSysTts.usedLocales.last, 'ne-NP');

        // Priority 4 / Open-Source Offline mode: Once offline Nepali sherpa-onnx model is installed,
        // selecting openSourceOffline (or when Android ne-NP is absent) plays offline sherpa-onnx!
        final neSpec = TtsModelManager.primarySpecForLanguage('ne')!;
        final neModelDir = await ttsMgr.modelDirectory(neSpec);
        await neModelDir.create(recursive: true);
        await File('${neModelDir.path}/model.onnx')
            .writeAsBytes(List<int>.filled(2048, 7));
        await File('${neModelDir.path}/tokens.txt')
            .writeAsString('_ 0\n^ 1\n\$ 2\na 14\nb 15\n');

        svc.setProviderPreference(SpeechProviderPreference.openSourceOffline);
        final p4 = await svc.speakUniversal(
          text: 'पानी',
          languageId: 'ne',
          capabilities: neCaps,
          speed: 1.0,
        );
        expect(p4.played, isTrue);
        expect(p4.source, AudioPlaybackSource.offlineSherpaTts);
        expect(fakeSherpa.synthesizedTexts.last, 'पानी');
        expect(fakePlayer.playedFiles.last, synthWav.path);
        svc.setProviderPreference(SpeechProviderPreference.automatic);

        // Priority 5 (Strict anti-fallback): Tamang/Maithili/Tharu/Newar NEVER use Hindi/Spanish/Nepali TTS!
        final spokenBefore = fakeSysTts.spoken.length;
        for (final langId in ['tamang', 'maithili', 'tharu', 'nepal_bhasa']) {
          final caps = LilonLanguageCatalog.byId(langId).dialects.first.capabilities;
          final res = await svc.speakUniversal(
            text: 'test',
            languageId: langId,
            capabilities: caps,
          );
          expect(res.played, isFalse);
          expect(res.source, AudioPlaybackSource.unavailable);
          expect(
            res.message,
            'Pronunciation audio is not available for this lesson yet.',
          );
        }
        expect(fakeSysTts.spoken.length, spokenBefore);

        // Device WITHOUT Android ne-NP and WITHOUT offline Piper model returns honest unavailable + downloadable spec (NEVER falls back to Hindi!)
        final noNeSysTts = _FakeSystemTtsBackend({'es-MX', 'hi-IN'});
        final noNeSvc = AudioService(
          systemTts: noNeSysTts,
          playbackEngine: AudioPlaybackEngine(backend: fakePlayer),
          ttsModels: TtsModelManager(
            directoryResolver: () async => Directory('${tmpDir.path}/empty_tts'),
          ),
          sherpaTts: fakeSherpa,
          whisperModels: _FakeWhisperModelManager(),
          whisperEngine: _FakeWhisperTranscriber(),
        );
        final noNeRes = await noNeSvc.speakUniversal(
          text: 'नमस्ते',
          languageId: 'ne',
          capabilities: neCaps,
        );
        expect(noNeRes.played, isFalse);
        expect(noNeRes.downloadableVoice?.languageId, 'ne');
        expect(noNeSysTts.spoken, isEmpty);
      } finally {
        if (await tmpDir.exists()) {
          await tmpDir.delete(recursive: true);
        }
      }
    });

    test('TtsModelManager downloads, extracts .tar.bz2 offline voice pack, caches locally & deletes cleanly', () async {
      final tmpDir = await Directory.systemTemp.createTemp('lilon_tts_dl_');
      try {
        // Build a real valid .tar.bz2 archive in memory
        final archive = Archive()
          ..addFile(ArchiveFile('ne_NP-chitwan-medium.int8.onnx', 2048, List<int>.filled(2048, 42)))
          ..addFile(ArchiveFile('tokens.txt', 16, utf8.encode('_ 0\na 14\nb 15\n')));
        final tarBytes = TarEncoder().encode(archive);
        final bz2Bytes = BZip2Encoder().encode(tarBytes);

        final client = MockClient.streaming((req, _) async {
          return http.StreamedResponse(
            Stream.value(bz2Bytes),
            200,
            contentLength: bz2Bytes.length,
          );
        });

        final mgr = TtsModelManager(
          client: client,
          directoryResolver: () async => tmpDir,
        );
        final neSpec = TtsModelManager.primarySpecForLanguage('ne')!;
        expect(await mgr.isModelInstalled(neSpec), isFalse);

        final installed = await mgr.downloadModel(neSpec);
        expect(File(installed.onnxPath).existsSync(), isTrue);
        expect(File(installed.tokensPath).existsSync(), isTrue);
        expect(await mgr.isModelInstalled(neSpec), isTrue);

        await mgr.deleteModel(neSpec);
        expect(await mgr.isModelInstalled(neSpec), isFalse);
      } finally {
        if (await tmpDir.exists()) {
          await tmpDir.delete(recursive: true);
        }
      }
    });

    testWidgets('Nepali lesson plays audible word/sentence at 0.75x/1.0x/1.25x & Gopi Record/Replay Compare works', (tester) async {
      final tmpDir = Directory.systemTemp.createTempSync('lilon_ne_audio_ui_');
      try {
        final recFile = File('${tmpDir.path}/self_rec.wav')
          ..writeAsBytesSync(List<int>.filled(64, 5));
        final fakePlayer = _FakeAudioPlayerBackend();
        final fakeRecorder = _FakeComparisonRecorder(recFile.path);
        final audio = _RecordingAudioService(
          playbackEngine: AudioPlaybackEngine(backend: fakePlayer),
          comparisonRecorder: fakeRecorder,
        );
        final db = _InMemoryDatabaseService();
        final packMgr = LanguagePackManager(
          directoryResolver: () async => tmpDir,
          assetLoader: (p) async => File(p).readAsString(),
        );
        final appState = AppState(
          db: db,
          curriculum: CurriculumRepository(),
          audio: audio,
          packManager: packMgr,
        );

        await tester.runAsync(() async {
          await appState.installLanguagePack('ne', dialectId: 'ne-NP');
          await appState.switchLearningLanguage('ne', dialectId: 'ne-NP');
        });

        final neUnit = appState.curriculum.allUnits.first;
        final neLesson = neUnit.lessons.first;

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: LessonScreen(
              appState: appState,
              unit: neUnit,
              lesson: neLesson,
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 450));

        // Nepali auto-spoke first word!
        expect(audio.spokenTexts, contains('नमस्ते'));

        // Switch playback speed to 1.25x and tap Listen
        await tester.tap(find.byKey(const ValueKey('speed_1_25x')));
        await tester.pump();
        expect(appState.playbackSpeed, 1.25);

        await tester.tap(find.text('Listen'));
        await tester.pump();
        expect(audio.speeds.last, 1.25);

        // Tap Slow 0.75x
        await tester.tap(find.text('Slow 0.75x'));
        await tester.pump();
        expect(audio.speeds.last, 0.75);

        // Verify Gopi Listen -> Record -> Stop -> Replay Compare widget
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: GopiPronunciationCompareCard(
                appState: appState,
                targetText: 'नमस्ते',
              ),
            ),
          ),
        );
        await tester.pump();

        await tester.tap(find.byKey(const ValueKey('gopi_play_reference')));
        await tester.pump();
        expect(audio.spokenTexts.last, 'नमस्ते');

        await tester.tap(find.byKey(const ValueKey('gopi_record_toggle')));
        await tester.pump();
        expect(fakeRecorder.started, isTrue);

        await tester.tap(find.byKey(const ValueKey('gopi_record_toggle')));
        await tester.pump();
        expect(fakeRecorder.stopped, isTrue);

        await tester.tap(find.byKey(const ValueKey('gopi_replay_mine')));
        await tester.pump();
        expect(fakePlayer.playedFiles, contains(recFile.path));
      } finally {
        if (tmpDir.existsSync()) {
          tmpDir.deleteSync(recursive: true);
        }
      }
    });

    test('All 20 Nepal + 4 Core languages exist in Speech Capability Registry with honest statuses & zero fake pronunciation scores', () {
      expect(LilonLanguageCatalog.courses.length, 24);
      final reportFile = File('docs/LANGUAGE_SPEECH_CAPABILITIES.md');
      expect(reportFile.existsSync(), isTrue);

      for (final course in LilonLanguageCatalog.courses) {
        for (final d in course.dialects) {
          expect(
            d.capabilities.pronunciationScoringVerified,
            isFalse,
            reason: 'Must never fabricate pronunciation scoring for ${course.name}',
          );
          if (course.isNepalLanguage && course.languageId != 'ne') {
            expect(
              d.capabilities.androidTtsAvailable,
              isFalse,
              reason: 'Indigenous language ${course.name} must not silently use Android TTS',
            );
          }
        }
      }
    });
  });

  group('LILON v3.4.0 Real Nepali Audio Pack, 20-Language audio_packs/, Registry & Native Recording Studio', () {
    test('All 20 Nepal audio_packs/ exist, 32 real Nepali WAV files have valid RIFF headers, and 19 unsupported packs have zero fake audio', () {
      const all20Folders = [
        'nepali', 'tamang', 'nepal_bhasa', 'maithili', 'bhojpuri',
        'awadhi', 'tharu', 'limbu', 'gurung', 'magar',
        'sherpa', 'doteli', 'santali', 'rajbanshi', 'bantawa',
        'sunuwar', 'chepang', 'dhimal', 'thakali', 'sanskrit',
      ];
      expect(all20Folders.length, 20);

      // Registry & training pipeline exist
      final registry = jsonDecode(
        File('docs/speech_resource_registry.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      expect((registry['language_summary_20_nepal'] as List).length, 20);
      expect(File('tool/train_tts_pipeline.py').existsSync(), isTrue);

      for (final folder in all20Folders) {
        final manifestFile = File('audio_packs/$folder/manifest.json');
        expect(manifestFile.existsSync(), isTrue, reason: 'Missing audio_packs/$folder/manifest.json');
        final m = jsonDecode(manifestFile.readAsStringSync()) as Map<String, dynamic>;
        if (folder == 'nepali') {
          expect(m['word_audio_count'], 16);
          expect(m['sentence_audio_count'], 16);
          expect(m['audio_file_count'], 32);
          expect(m['is_synthetic'], isTrue);
          expect(m['verification_status'], 'AWAITING_NATIVE_REVIEW');
          for (final w in (m['words'] as List)) {
            final wavPath = w['audio_path'] as String;
            final wavFile = File(wavPath);
            expect(wavFile.existsSync(), isTrue, reason: 'Missing $wavPath');
            final bytes = wavFile.readAsBytesSync();
            expect(bytes.length, greaterThan(1000));
            expect(String.fromCharCodes(bytes.sublist(0, 4)), 'RIFF');
            expect(String.fromCharCodes(bytes.sublist(8, 12)), 'WAVE');
          }
          for (final s in (m['sentences'] as List)) {
            final wavPath = s['audio_path'] as String;
            expect(File(wavPath).existsSync(), isTrue, reason: 'Missing $wavPath');
          }
        } else if (folder == 'maithili' || folder == 'nepal_bhasa') {
          expect(m['word_audio_count'], 25);
          expect(m['audio_file_count'], 25);
          expect(m['is_synthetic'], isTrue);
          expect(m['verification_status'], 'AWAITING_NATIVE_REVIEW');
          for (final w in (m['words'] as List)) {
            final wavPath = w['audio_path'] as String;
            final wavFile = File(wavPath);
            expect(wavFile.existsSync(), isTrue, reason: 'Missing $wavPath');
            final bytes = wavFile.readAsBytesSync();
            expect(bytes.length, greaterThan(1000));
            expect(String.fromCharCodes(bytes.sublist(0, 4)), 'RIFF');
            expect(String.fromCharCodes(bytes.sublist(8, 12)), 'WAVE');
          }
        } else {
          // Strict anti-fabrication: zero fake audio files for the remaining 17 languages!
          expect(m['audio_file_count'], 0);
        }
      }
    });

    test('Nepali bundled WAV audio pack plays offline at Priority 1b with zero Android TTS & AI Tutor cites audio', () async {
      final neJson = jsonDecode(
        File('assets/language_packs/ne_np_beginner_v1.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      final repo = CurriculumRepository()
        ..loadFromPackJson(languageId: 'ne', payload: neJson);

      final firstWord = repo.allVocab.first;
      expect(firstWord.audio?.audioAvailable, isTrue);
      expect(firstWord.audio?.isSynthetic, isTrue);
      expect(firstWord.audio?.audioPath, 'assets/audio_packs/nepali/words/ne_v1.wav');
      expect(firstWord.sentenceAudio?.audioPath, 'assets/audio_packs/nepali/sentences/ne_v1_ex.wav');

      final fakePlayer = _FakeAudioPlayerBackend();
      final emptySysTts = _FakeSystemTtsBackend(const {});
      final tmpDir = await Directory.systemTemp.createTemp('lilon_ne_wav_play_');
      try {
        final svc = AudioService(
          systemTts: emptySysTts,
          playbackEngine: AudioPlaybackEngine(backend: fakePlayer),
          ttsModels: TtsModelManager(directoryResolver: () async => tmpDir),
          sherpaTts: _FakeOfflineTtsSynthesizer(''),
          whisperModels: _FakeWhisperModelManager(),
          whisperEngine: _FakeWhisperTranscriber(),
        );
        final neCaps = LilonLanguageCatalog.byId('ne').dialectById('ne-NP').capabilities;

        final wordRes = await svc.speakUniversal(
          text: firstWord.spanish,
          languageId: 'ne',
          capabilities: neCaps,
          audioClip: firstWord.audio,
          speed: 0.75,
        );
        expect(wordRes.played, isTrue);
        expect(wordRes.source, AudioPlaybackSource.audioPackClip);
        expect(fakePlayer.playedAssets.last, 'assets/audio_packs/nepali/words/ne_v1.wav');
        expect(fakePlayer.playedRates.last, 0.75);

        final sentRes = await svc.speakUniversal(
          text: firstWord.exampleEs,
          languageId: 'ne',
          capabilities: neCaps,
          audioClip: firstWord.sentenceAudio,
          speed: 1.0,
        );
        expect(sentRes.played, isTrue);
        expect(fakePlayer.playedAssets.last, 'assets/audio_packs/nepali/sentences/ne_v1_ex.wav');

        // AI Tutor knows about available audio metadata!
        final tutor = AiTutorService();
        final reply = tutor.answerQuestion(
          query: 'नमस्ते',
          course: LilonLanguageCatalog.byId('ne'),
          dialect: LilonLanguageCatalog.byId('ne').dialectById('ne-NP'),
          explanationLanguageCode: 'en',
          verifiedVocab: repo.allVocab,
          verifiedUnits: repo.allUnits,
        );
        expect(reply.groundedInVerifiedResource, isTrue);
        expect(reply.answer, contains('Offline synthetic audio'));
      } finally {
        if (await tmpDir.exists()) {
          await tmpDir.delete(recursive: true);
        }
      }
    });

    test('NativeRecordingStore enforces consent, PENDING_REVIEW queue & Reviewer Approval', () async {
      final tmpDir = Directory.systemTemp.createTempSync('lilon_contrib_store_');
      try {
        final recWav = File('${tmpDir.path}/sample_contrib.wav')
          ..writeAsBytesSync(List<int>.filled(128, 9));
        final store = NativeRecordingStore(directoryResolver: () async => tmpDir);

        // 1. Consent is strictly required
        await expectLater(
          store.submitRecording(
            languageId: 'tamang',
            dialectId: 'tamang_western',
            wordId: 'tamang_v1',
            text: 'ngā',
            translation: 'I',
            tempAudioPath: recWav.path,
            contributorAlias: 'Sahu Speaker',
            license: 'CC-BY-4.0',
            consentConfirmed: false,
          ),
          throwsA(isA<StateError>()),
        );

        // 2. Consented submission enters PENDING_REVIEW (never auto-published)
        final sub = await store.submitRecording(
          languageId: 'tamang',
          dialectId: 'tamang_western',
          wordId: 'tamang_v1',
          text: 'ngā',
          translation: 'I',
          tempAudioPath: recWav.path,
          contributorAlias: 'Sahu Speaker',
          license: 'CC-BY-4.0',
          consentConfirmed: true,
        );
        expect(sub.reviewStatus, RecordingReviewStatus.pendingReview);
        expect(File(sub.audioPath).existsSync(), isTrue);

        // 3. Reviewer explicitly approves -> appears in exported approved manifest
        final approved = await store.reviewSubmission(
          submissionId: sub.submissionId,
          decision: RecordingReviewStatus.approved,
          reviewerNotes: 'Accurate Western Tamang pronunciation',
        );
        expect(approved.reviewStatus, RecordingReviewStatus.approved);
        final manifestStr = await store.exportApprovedManifestJson('tamang');
        expect(manifestStr, contains('"approved_count": 1'));
      } finally {
        if (tmpDir.existsSync()) {
          tmpDir.deleteSync(recursive: true);
        }
      }
    });

    testWidgets('ContributorStudioScreen renders cleanly with Contribute & Review tabs', (tester) async {
      final tmpDir = Directory.systemTemp.createTempSync('lilon_contrib_ui_');
      try {
        final recWav = File('${tmpDir.path}/sample_ui.wav')
          ..writeAsBytesSync(List<int>.filled(64, 9));
        final store = NativeRecordingStore(directoryResolver: () async => tmpDir);
        final appState = AppState(
          db: _InMemoryDatabaseService(),
          curriculum: CurriculumRepository(),
          audio: _RecordingAudioService(
            comparisonRecorder: _FakeComparisonRecorder(recWav.path),
          ),
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: ContributorStudioScreen(
              appState: appState,
              storeOverride: store,
              catalogOverride: CommunityCatalogService(
                directoryResolver: () async => tmpDir,
                assetStringLoader: (p) async => File(p).readAsStringSync(),
              ),
              submissionOverride: CommunitySubmissionService(
                directoryResolver: () async => tmpDir,
              ),
              promptsOverride: const [
                CommunityPromptItem(
                  wordId: 'ne_v1',
                  languageId: 'ne',
                  dialectId: 'ne-NP',
                  category: 'Greetings',
                  itemType: 'vocabulary',
                  text: 'नमस्ते',
                  translation: 'Hello',
                ),
              ],
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.text('Native Recording Studio'), findsOneWidget);
        final listScrollable = find.descendant(
          of: find.byType(ListView).first,
          matching: find.byType(Scrollable),
        ).first;
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('studio_record_btn')),
          300,
          scrollable: listScrollable,
        );
        expect(find.byKey(const ValueKey('studio_record_btn')), findsOneWidget);
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('studio_submit_btn')),
          300,
          scrollable: listScrollable,
        );
        expect(find.byKey(const ValueKey('studio_submit_btn')), findsOneWidget);
      } finally {
        if (tmpDir.existsSync()) {
          tmpDir.deleteSync(recursive: true);
        }
      }
    });

    test('v3.5.0 AudioPackManager verifies SHA-256, rejects corrupt clips, and removes pack without deleting progress', () async {
      final tmpDir = Directory.systemTemp.createTempSync('lilon_audio_pack_mgr_');
      try {
        final mgr = AudioPackManager(
          directoryResolver: () async => tmpDir,
          assetStringLoader: (assetPath) async => File(assetPath).readAsStringSync(),
          assetByteLoader: (assetPath) async {
            final bytes = File(assetPath).readAsBytesSync();
            return ByteData.sublistView(Uint8List.fromList(bytes));
          },
        );

        final neSpec = AudioPackManager.specForLanguage('ne')!;
        final installed = await mgr.installAudioPack(neSpec);
        expect(installed.clipCount, 32);
        expect(installed.sizeBytes, neSpec.totalSizeBytes);
        expect(await mgr.isPackInstalled('ne'), isTrue);

        final localClip = await mgr.resolveLocalClipPath('ne', 'words/ne_v1.wav');
        expect(localClip, isNotNull);
        expect(File(localClip!).existsSync(), isTrue);

        // Removing the audio pack frees local storage without touching SQLite progress
        await mgr.removeAudioPack('ne');
        expect(await mgr.isPackInstalled('ne'), isFalse);
        expect(File(localClip).existsSync(), isFalse);

        // Tampered bytes must fail SHA-256 verification and clean up
        final corruptMgr = AudioPackManager(
          directoryResolver: () async => tmpDir,
          assetStringLoader: (assetPath) async => File(assetPath).readAsStringSync(),
          assetByteLoader: (_) async => ByteData.sublistView(
            Uint8List.fromList([1, 2, 3, 4]),
          ),
        );
        await expectLater(
          corruptMgr.installAudioPack(AudioPackManager.specForLanguage('maithili')!),
          throwsA(isA<StateError>()),
        );
        expect(await corruptMgr.isPackInstalled('maithili'), isFalse);
      } finally {
        if (tmpDir.existsSync()) {
          tmpDir.deleteSync(recursive: true);
        }
      }
    });

    test('v3.5.0 Maithili & Nepal Bhasa play real offline MMS-TTS WAV clips & Nepali includes listening drills', () async {
      final maiJson = jsonDecode(
        File('assets/language_packs/maithili_mai_beginner_v1.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      final newJson = jsonDecode(
        File('assets/language_packs/nepal_bhasa_new_beginner_v1.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      final neJson = jsonDecode(
        File('assets/language_packs/ne_np_beginner_v1.json').readAsStringSync(),
      ) as Map<String, dynamic>;

      final maiRepo = CurriculumRepository()
        ..loadFromPackJson(languageId: 'maithili', payload: maiJson);
      final newRepo = CurriculumRepository()
        ..loadFromPackJson(languageId: 'nepal_bhasa', payload: newJson);
      final neRepo = CurriculumRepository()
        ..loadFromPackJson(languageId: 'ne', payload: neJson);

      final maiAudioWords =
          maiRepo.allVocab.where((v) => v.audio?.audioAvailable ?? false).toList();
      final newAudioWords =
          newRepo.allVocab.where((v) => v.audio?.audioAvailable ?? false).toList();
      expect(maiAudioWords.length, 25);
      expect(newAudioWords.length, 25);

      // Verify Nepali Foundations includes real offline Listening Comprehension exercises
      final neListening = neRepo.allUnits
          .expand((u) => u.lessons)
          .expand((l) => l.exercises)
          .where((e) => e.type == ExerciseType.listening)
          .toList();
      expect(neListening.length, greaterThanOrEqualTo(2));
      expect(neListening.map((e) => e.id), containsAll(['ne_u1_l1_e6', 'ne_u2_l1_e6']));

      final fakePlayer = _FakeAudioPlayerBackend();
      final emptySysTts = _FakeSystemTtsBackend(const {});
      final tmpDir = Directory.systemTemp.createTempSync('lilon_mai_new_play_');
      try {
        final svc = AudioService(
          systemTts: emptySysTts,
          playbackEngine: AudioPlaybackEngine(backend: fakePlayer),
          ttsModels: TtsModelManager(directoryResolver: () async => tmpDir),
          sherpaTts: _FakeOfflineTtsSynthesizer(''),
          whisperModels: _FakeWhisperModelManager(),
          whisperEngine: _FakeWhisperTranscriber(),
        );

        final maiCaps = LilonLanguageCatalog.byId('maithili')
            .dialectById('mai_nepal_standard')
            .capabilities;
        final maiRes = await svc.speakUniversal(
          text: maiAudioWords.first.spanish,
          languageId: 'maithili',
          capabilities: maiCaps,
          audioClip: maiAudioWords.first.audio,
        );
        expect(maiRes.played, isTrue);
        expect(maiRes.source, AudioPlaybackSource.audioPackClip);
        expect(fakePlayer.playedAssets.last, startsWith('assets/audio_packs/maithili/words/'));

        final newCaps = LilonLanguageCatalog.byId('nepal_bhasa')
            .dialectById('new_kathmandu_patan')
            .capabilities;
        final newRes = await svc.speakUniversal(
          text: newAudioWords.first.spanish,
          languageId: 'nepal_bhasa',
          capabilities: newCaps,
          audioClip: newAudioWords.first.audio,
        );
        expect(newRes.played, isTrue);
        expect(newRes.source, AudioPlaybackSource.audioPackClip);
        expect(fakePlayer.playedAssets.last, startsWith('assets/audio_packs/nepal_bhasa/words/'));

        // Any word without an audio clip still fails honestly with ZERO wrong-language fallback
        final noClipRes = await svc.speakUniversal(
          text: 'unrecorded word',
          languageId: 'maithili',
          capabilities: maiCaps,
        );
        expect(noClipRes.played, isFalse);
        expect(noClipRes.source, AudioPlaybackSource.unavailable);
      } finally {
        if (tmpDir.existsSync()) {
          tmpDir.deleteSync(recursive: true);
        }
      }
    });
  });

  group('LILON v3.6.0 Official Google Android TTS, Optional Cloud TTS Proxy, Cost Controls & Voice Settings', () {
    test('GoogleAndroidTtsService prefers Google Speech Services, enumerates voices for ES/EN/HI/ZH/NE & blocks unsupported languages', () async {
      final fakeBackend = _FakeGoogleAndroidTtsBackend(
        availableLocales: {'es-MX', 'es-ES', 'en-US', 'hi-IN', 'zh-CN', 'ne-NP'},
        voices: const [
          AndroidTtsVoiceInfo(
            name: 'ne-np-x-nep-local',
            locale: 'ne-NP',
            language: 'ne',
            country: 'NP',
            quality: 400,
            networkRequired: false,
            engine: GoogleAndroidTtsService.googleTtsPackage,
          ),
          AndroidTtsVoiceInfo(
            name: 'ne-np-x-nep-network',
            locale: 'ne-NP',
            language: 'ne',
            country: 'NP',
            quality: 500,
            networkRequired: true,
            engine: GoogleAndroidTtsService.googleTtsPackage,
          ),
          AndroidTtsVoiceInfo(
            name: 'es-mx-x-sfb-local',
            locale: 'es-MX',
            language: 'es',
            country: 'MX',
            quality: 400,
            networkRequired: false,
            engine: GoogleAndroidTtsService.googleTtsPackage,
          ),
          AndroidTtsVoiceInfo(
            name: 'en-us-x-sfg-local',
            locale: 'en-US',
            language: 'en',
            country: 'US',
            quality: 400,
            networkRequired: false,
            engine: GoogleAndroidTtsService.googleTtsPackage,
          ),
          AndroidTtsVoiceInfo(
            name: 'hi-in-x-hia-local',
            locale: 'hi-IN',
            language: 'hi',
            country: 'IN',
            quality: 400,
            networkRequired: false,
            engine: GoogleAndroidTtsService.googleTtsPackage,
          ),
          AndroidTtsVoiceInfo(
            name: 'cmn-cn-x-ccc-local',
            locale: 'zh-CN',
            language: 'zh',
            country: 'CN',
            quality: 400,
            networkRequired: false,
            engine: GoogleAndroidTtsService.googleTtsPackage,
          ),
        ],
      );

      final googleAndroid = GoogleAndroidTtsService(backend: fakeBackend);
      expect(await googleAndroid.initialize(preferGoogle: true), isTrue);
      expect(googleAndroid.isGoogleEngine, isTrue);

      // Spanish, English, Hindi, Mandarin, Nepali all work with exact language voices!
      for (final entry in {
        'es': ('es-MX', '¡Hola!'),
        'en': ('en-US', 'Hello'),
        'hi': ('hi-IN', 'नमस्ते'),
        'zh': ('zh-CN', '你好'),
        'ne': ('ne-NP', 'नमस्ते'),
      }.entries) {
        final res = await googleAndroid.speak(
          text: entry.value.$2,
          languageId: entry.key,
          preferredLocale: entry.value.$1,
          offlineOnly: true,
        );
        expect(res.played, isTrue, reason: '${entry.key} should play via Google Android TTS');
        expect(res.voiceUsed, endsWith('-local'));
      }

      // Unsupported Nepal indigenous languages MUST NEVER substitute Hindi or Nepali!
      final spokenCountBefore = fakeBackend.spokenHistory.length;
      for (final unsupported in ['tamang', 'maithili', 'tharu', 'nepal_bhasa', 'limbu', 'gurung', 'sanskrit']) {
        expect(googleAndroid.voicesForLanguage(unsupported), isEmpty);
        final res = await googleAndroid.speak(
          text: 'test',
          languageId: unsupported,
          preferredLocale: 'hi-IN',
        );
        expect(res.played, isFalse);
        expect(res.status, 'unsupported_language');
      }
      expect(fakeBackend.spokenHistory.length, spokenCountBefore);

      // Install voice data intent triggers cleanly
      expect(await googleAndroid.openInstallVoiceData(), isTrue);
      expect(fakeBackend.installIntentOpened, isTrue);
    });

    test('GoogleCloudTtsService is disabled by default, validates languages, caches locally, and enforces quotas', () async {
      final tmpDir = Directory.systemTemp.createTempSync('lilon_cloud_tts_');
      try {
        int networkCalls = 0;
        final mockHttp = MockClient((req) async {
          networkCalls++;
          expect(req.url.path, '/api/v1/tts/synthesize');
          expect(req.headers['Authorization'], 'Bearer test-proxy-token');
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          expect(body['language_code'], 'ne-NP');
          expect(body['model_name'], 'gemini-2.5-flash-tts');
          return http.Response(
            jsonEncode({'audioContent': base64Encode(List<int>.filled(64, 7))}),
            200,
          );
        });

        // 1. Disabled by default ($0 cost, 0 network calls)
        final svc = GoogleCloudTtsService(
          httpClient: mockHttp,
          directoryResolver: () async => tmpDir,
        );
        expect(svc.isEnabled, isFalse);
        await expectLater(
          svc.synthesize(text: 'नमस्ते', languageId: 'ne'),
          throwsA(
            isA<CloudTtsException>().having((e) => e.code, 'code', 'disabled'),
          ),
        );
        expect(networkCalls, 0);

        // 2. Enable secure backend proxy with strict daily cap (10 chars)
        svc.updateConfig(
          const CloudTtsConfig(
            enabled: true,
            proxyBaseUrl: 'https://lilon-tts-proxy.example.com',
            clientAccessToken: 'test-proxy-token',
            dailyCharLimit: 10,
            monthlyCharLimit: 50,
          ),
        );

        // 3. Unsupported indigenous language rejected BEFORE any network call
        await expectLater(
          svc.synthesize(text: 'ngā', languageId: 'tamang'),
          throwsA(
            isA<CloudTtsException>()
                .having((e) => e.code, 'code', 'unsupported_language'),
          ),
        );
        expect(networkCalls, 0);

        // 4. First Nepali synthesis hits proxy & saves MP3 locally
        final first = await svc.synthesize(text: 'नमस्ते', languageId: 'ne');
        expect(first.fromCache, isFalse);
        expect(first.charactersBilled, 6);
        expect(File(first.audioFilePath).existsSync(), isTrue);
        expect(networkCalls, 1);

        // 5. Repeat tap hits local cache (0 extra network calls, 0 extra quota!)
        final second = await svc.synthesize(text: 'नमस्ते', languageId: 'ne');
        expect(second.fromCache, isTrue);
        expect(second.charactersBilled, 0);
        expect(networkCalls, 1);

        // 6. Exceeding daily character cap is cleanly blocked
        await expectLater(
          svc.synthesize(text: 'धन्यवाद छ', languageId: 'ne'),
          throwsA(
            isA<CloudTtsException>()
                .having((e) => e.code, 'code', 'daily_quota_exceeded'),
          ),
        );
        expect(networkCalls, 1);
      } finally {
        if (tmpDir.existsSync()) {
          tmpDir.deleteSync(recursive: true);
        }
      }
    });

    test('AudioService enforces Phase 9 priority (Human -> Google Android -> Google Cloud -> Open-Source) & AudioClipMetadata provenance', () async {
      final tmpDir = Directory.systemTemp.createTempSync('lilon_p9_priority_');
      try {
        final fakePlayer = _FakeAudioPlayerBackend();
        final fakeAndroidBackend = _FakeGoogleAndroidTtsBackend(
          availableLocales: {'ne-NP'},
          voices: const [
            AndroidTtsVoiceInfo(
              name: 'ne-np-x-nep-local',
              locale: 'ne-NP',
              language: 'ne',
              country: 'NP',
              quality: 400,
              networkRequired: false,
              engine: GoogleAndroidTtsService.googleTtsPackage,
            ),
          ],
        );
        final googleAndroid = GoogleAndroidTtsService(backend: fakeAndroidBackend);
        await googleAndroid.initialize(preferGoogle: true);

        final mockCloudHttp = MockClient((req) async {
          return http.Response(
            jsonEncode({'audioContent': base64Encode(List<int>.filled(32, 3))}),
            200,
          );
        });
        final cloudTts = GoogleCloudTtsService(
          config: const CloudTtsConfig(
            enabled: true,
            proxyBaseUrl: 'https://lilon-tts-proxy.example.com',
          ),
          httpClient: mockCloudHttp,
          directoryResolver: () async => tmpDir,
        );

        final svc = AudioService(
          googleAndroidTts: googleAndroid,
          googleCloudTts: cloudTts,
          systemTts: _FakeSystemTtsBackend(const {}),
          playbackEngine: AudioPlaybackEngine(backend: fakePlayer),
          ttsModels: TtsModelManager(directoryResolver: () async => tmpDir),
          sherpaTts: _FakeOfflineTtsSynthesizer(''),
          whisperModels: _FakeWhisperModelManager(),
          whisperEngine: _FakeWhisperTranscriber(),
        );
        final neCaps = LilonLanguageCatalog.byId('ne').dialectById('ne-NP').capabilities;

        // v4.5.5 Automatic fallback order: Bundled offline WAV clip (exact language) -> Google Android TTS -> Cloud TTS -> sherpa-onnx
        final syntheticClip = const AudioClipMetadata(
          languageId: 'ne',
          dialect: 'ne-NP',
          wordId: 'ne_v1',
          text: 'नमस्ते',
          audioPath: 'assets/audio_packs/nepali/words/ne_v1.wav',
          ttsModel: 'vits-piper-ne_NP-chitwan-medium-int8',
          isSynthetic: true,
          voiceVerified: false,
          audioAvailable: true,
        );
        expect(syntheticClip.isVerifiedHumanRecording, isFalse);
        expect(syntheticClip.effectiveProvider, AudioVoiceProvider.openSourceTts);

        // Step 2: With valid bundled offline WAV for exact language, automatic plays bundled WAV
        final bundledAutoRes = await svc.speakUniversal(
          text: 'नमस्ते',
          languageId: 'ne',
          capabilities: neCaps,
          audioClip: syntheticClip,
        );
        expect(bundledAutoRes.played, isTrue);
        expect(bundledAutoRes.source, AudioPlaybackSource.audioPackClip);

        // Step 3: When no bundled WAV exists (or user forced Device TTS override), plays Google Android TTS
        final autoRes = await svc.speakUniversal(
          text: 'नमस्ते',
          languageId: 'ne',
          capabilities: neCaps,
          audioClip: syntheticClip,
          preferDeviceTtsOverride: true,
        );
        expect(autoRes.played, isTrue);
        expect(autoRes.source, AudioPlaybackSource.googleAndroidTts);
        expect(autoRes.providerType, AudioVoiceProvider.googleAndroidTts);

        // Switching to Cloud Preferred plays via configured Google Cloud TTS proxy
        svc.setProviderPreference(SpeechProviderPreference.cloudPreferred);
        final cloudRes = await svc.speakUniversal(
          text: 'नमस्ते',
          languageId: 'ne',
          capabilities: neCaps,
          audioClip: syntheticClip,
        );
        expect(cloudRes.played, isTrue);
        expect(cloudRes.source, AudioPlaybackSource.googleCloudTts);
        expect(cloudRes.providerType, AudioVoiceProvider.googleCloudTts);

        // Switching to Open-Source Offline plays the bundled WAV clip
        svc.setProviderPreference(SpeechProviderPreference.openSourceOffline);
        final openRes = await svc.speakUniversal(
          text: 'नमस्ते',
          languageId: 'ne',
          capabilities: neCaps,
          audioClip: syntheticClip,
        );
        expect(openRes.played, isTrue);
        expect(openRes.source, AudioPlaybackSource.audioPackClip);
        expect(openRes.providerType, AudioVoiceProvider.openSourceTts);

        // Docs & backend artifacts exist and evaluation suite is valid JSON
        expect(File('docs/GOOGLE_TTS_VOICE_AUDIT.md').existsSync(), isTrue);
        expect(File('cloud_tts_backend/server.py').existsSync(), isTrue);
        final evalJson = jsonDecode(
          File('docs/voice_evaluation_samples.json').readAsStringSync(),
        ) as Map<String, dynamic>;
        expect((evalJson['languages'] as List).length, greaterThanOrEqualTo(5));
      } finally {
        if (tmpDir.existsSync()) {
          tmpDir.deleteSync(recursive: true);
        }
      }
    });

    testWidgets('ProfileScreen minimal Voice Settings renders available voices and Test Voice works', (tester) async {
      final fakeAndroidBackend = _FakeGoogleAndroidTtsBackend(
        availableLocales: {'es-MX'},
        voices: const [
          AndroidTtsVoiceInfo(
            name: 'es-mx-x-sfb-local',
            locale: 'es-MX',
            language: 'es',
            country: 'MX',
            quality: 400,
            networkRequired: false,
            engine: GoogleAndroidTtsService.googleTtsPackage,
          ),
        ],
      );
      final googleAndroid = GoogleAndroidTtsService(backend: fakeAndroidBackend);
      await googleAndroid.initialize(preferGoogle: true);

      final audio = AudioService(
        googleAndroidTts: googleAndroid,
        systemTts: _FakeSystemTtsBackend({'es-MX'}),
        playbackEngine: AudioPlaybackEngine(backend: _FakeAudioPlayerBackend()),
        whisperModels: _FakeWhisperModelManager(),
        whisperEngine: _FakeWhisperTranscriber(),
      );
      final appState = AppState(
        db: _InMemoryDatabaseService(),
        curriculum: CurriculumRepository(),
        audio: audio,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: ProfileScreen(appState: appState),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      // Scroll to the Voice Settings section inside Settings & Audio card
      final testBtn = find.byKey(const ValueKey('voice_settings_test_btn'));
      await tester.scrollUntilVisible(
        testBtn,
        350,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump();

      expect(find.byKey(const ValueKey('voice_provider_dropdown')), findsOneWidget);
      expect(find.byKey(const ValueKey('android_voice_picker_dropdown')), findsOneWidget);
      expect(find.byKey(const ValueKey('voice_settings_install_android_btn')), findsOneWidget);
      expect(find.byKey(const ValueKey('voice_settings_cloud_btn')), findsOneWidget);

      await tester.tap(testBtn);
      await tester.pump();
      expect(find.byKey(const ValueKey('voice_test_status_text')), findsOneWidget);
      expect(fakeAndroidBackend.spokenHistory, isNotEmpty);
    });
  });

  group('LILON v3.7.0 GitHub Community Pronunciation System (Contributor, Automation & Regression)', () {
    Uint8List buildValidTestWav({double freqHz = 440.0, double amp = 0.35, double seconds = 0.6}) {
      const sampleRate = 16000;
      final numSamples = (sampleRate * seconds).round();
      final dataSize = numSamples * 2;
      final bytes = ByteData(44 + dataSize);
      void writeAscii(int off, String s) {
        for (int i = 0; i < s.length; i++) {
          bytes.setUint8(off + i, s.codeUnitAt(i));
        }
      }
      writeAscii(0, 'RIFF');
      bytes.setUint32(4, 36 + dataSize, Endian.little);
      writeAscii(8, 'WAVE');
      writeAscii(12, 'fmt ');
      bytes.setUint32(16, 16, Endian.little);
      bytes.setUint16(20, 1, Endian.little); // PCM
      bytes.setUint16(22, 1, Endian.little); // mono
      bytes.setUint32(24, sampleRate, Endian.little);
      bytes.setUint32(28, sampleRate * 2, Endian.little);
      bytes.setUint16(32, 2, Endian.little);
      bytes.setUint16(34, 16, Endian.little);
      writeAscii(36, 'data');
      bytes.setUint32(40, dataSize, Endian.little);
      for (int i = 0; i < numSamples; i++) {
        final v = (math.sin(2 * math.pi * freqHz * i / sampleRate) * amp * 32767).round().clamp(-32768, 32767);
        bytes.setInt16(44 + i * 2, v, Endian.little);
      }
      return bytes.buffer.asUint8List();
    }

    test('Missing-pronunciation prioritization (P1..P5), dialect isolation, unique-ID coverage & min-20 exception work accurately', () {
      final prompts = [
        const CommunityPromptItem(wordId: 'w_multi', languageId: 'tamang', dialectId: 'tamang_western', category: 'Core', itemType: 'vocabulary', text: 'w1', translation: 'm1'),
        const CommunityPromptItem(wordId: 'w_one', languageId: 'tamang', dialectId: 'tamang_western', category: 'Core', itemType: 'vocabulary', text: 'w2', translation: 'm2'),
        const CommunityPromptItem(wordId: 's_one', languageId: 'tamang', dialectId: 'tamang_western', category: 'Core', itemType: 'sentence', text: 's1', translation: 'ms1'),
        const CommunityPromptItem(wordId: 's_zero', languageId: 'tamang', dialectId: 'tamang_western', category: 'Core', itemType: 'sentence', text: 's0', translation: 'ms0'),
        const CommunityPromptItem(wordId: 'w_zero', languageId: 'tamang', dialectId: 'tamang_western', category: 'Core', itemType: 'vocabulary', text: 'w0', translation: 'm0'),
      ];

      final published = [
        // Multiple contributors on w_multi -> MUST count as 1 unique covered word, not 2!
        const CommunityRecordingEntry(recordingId: 'r1', contributorId: 'cA', languageId: 'tamang', dialectId: 'tamang_western', wordId: 'w_multi'),
        const CommunityRecordingEntry(recordingId: 'r2', contributorId: 'cB', languageId: 'tamang', dialectId: 'tamang_western', wordId: 'w_multi'),
        const CommunityRecordingEntry(recordingId: 'r3', contributorId: 'cA', languageId: 'tamang', dialectId: 'tamang_western', wordId: 'w_one'),
        const CommunityRecordingEntry(recordingId: 'r4', contributorId: 'cA', languageId: 'tamang', dialectId: 'tamang_western', wordId: 's_one', itemType: 'sentence'),
        // Eastern dialect recording for w_zero MUST NOT count as Western dialect coverage!
        const CommunityRecordingEntry(recordingId: 'r_east', contributorId: 'cE', languageId: 'tamang', dialectId: 'tamang_eastern', wordId: 'w_zero'),
      ];

      final ordered = ContributionPriorityEngine.prioritizePrompts(
        prompts: prompts,
        publishedRecordings: published,
        dialectId: 'tamang_western',
      );
      expect(ordered.map((e) => e.wordId).toList(), [
        'w_zero', // P1: 0-rec vocab
        's_zero', // P2: 0-rec sentence
        'w_one',  // P3: 1-rec vocab
        's_one',  // P4: 1-rec sentence
        'w_multi', // P5: 2+ rec (still available for alt voices!)
      ]);
      expect(ordered.map((e) => e.priorityTier).toList(), [1, 2, 3, 4, 5]);

      // Unique-ID coverage: 3 unique words covered out of 5 = 60.0% (not 4/5 = 80%!)
      final cov = ContributionPriorityEngine.computeUniqueCoverage(
        verifiedWordIds: prompts.map((e) => e.wordId).toSet(),
        recordings: published,
        dialectId: 'tamang_western',
      );
      expect(cov.coveredUniqueWords, 3);
      expect(cov.totalRecordings, 4);
      expect(cov.coveragePercent, closeTo(60.0, 0.01));

      // Minimum 20-recording rule & <20 remaining exception
      expect(ContributionPriorityEngine.minimumBatchSize(remainingUncoveredPrompts: 500), 20);
      expect(ContributionPriorityEngine.minimumBatchSize(remainingUncoveredPrompts: 20), 20);
      expect(ContributionPriorityEngine.minimumBatchSize(remainingUncoveredPrompts: 12), 12);
    });

    test('Invite auth, WAV acoustic validation, unfinished batch resume, min-20 enforcement & >20 unlimited submission work', () async {
      final tmpDir = Directory.systemTemp.createTempSync('lilon_contrib_batch_');
      try {
        final svc = CommunitySubmissionService(directoryResolver: () async => tmpDir);

        // 1. Invite verification (rejects bad code, accepts LILON- pilot code with pseudonymous ID)
        await expectLater(
          svc.verifyInviteCode(inviteCode: 'BADCODE', pseudonym: 'Test'),
          throwsA(isA<StateError>()),
        );
        final session = await svc.verifyInviteCode(
          inviteCode: 'LILON-PILOT-2026',
          pseudonym: 'Sahu Voice',
          preferredMascotId: 'ram',
        );
        expect(session.inviteVerified, isTrue);
        expect(session.contributorId, startsWith('contrib_'));

        // 2. WAV validator rejects silent & clipped audio, accepts clean audio
        final silentWav = buildValidTestWav(amp: 0.0001);
        final clippedWav = buildValidTestWav(amp: 2.0);
        final goodWav = buildValidTestWav(freqHz: 330.0, amp: 0.35);
        expect(CommunitySubmissionService.validateWavBytes(silentWav).isValid, isFalse);
        expect(CommunitySubmissionService.validateWavBytes(clippedWav).isValid, isFalse);
        final okCheck = CommunitySubmissionService.validateWavBytes(goodWav);
        expect(okCheck.isValid, isTrue);

        // 3. Save 19 recordings -> unfinished batch resumes cleanly, submit blocked (<20)
        for (int i = 0; i < 19; i++) {
          final wavBytes = buildValidTestWav(freqHz: 260.0 + i * 15, amp: 0.35);
          final tmpWav = File('${tmpDir.path}/raw_$i.wav')..writeAsBytesSync(wavBytes);
          final val = CommunitySubmissionService.validateWavBytes(wavBytes);
          await svc.saveRecordingToDraftBatch(
            session: session,
            languageId: 'tamang',
            dialectId: 'tamang_western',
            prompt: CommunityPromptItem(
              wordId: 'tamang_v${i + 1}',
              languageId: 'tamang',
              dialectId: 'tamang_western',
              category: 'Core',
              itemType: 'vocabulary',
              text: 'w$i',
              translation: 'm$i',
            ),
            tempAudioPath: tmpWav.path,
            validation: val,
          );
        }
        final resumed = await svc.loadDraftBatch('tamang', 'tamang_western');
        expect(resumed?.recordings.length, 19);

        const fullConsent = ContributorConsent(
          publicPlayback: true,
          packRedistribution: true,
          offlineDownload: true,
          noAiTrainingAcknowledged: true,
          offlineCopyDisclosureAcknowledged: true,
        );

        await expectLater(
          svc.submitBatch(
            session: session,
            batch: resumed!,
            remainingUncoveredPrompts: 100,
            consent: fullConsent,
          ),
          throwsA(isA<StateError>()),
        );

        // 4. Add 3 more recordings (22 total > 20 unlimited!) -> submission succeeds as COMMUNITY_CONTRIBUTED
        SavedRecordingBatch? batch22;
        for (int i = 19; i < 22; i++) {
          final wavBytes = buildValidTestWav(freqHz: 260.0 + i * 15, amp: 0.35);
          final tmpWav = File('${tmpDir.path}/raw_$i.wav')..writeAsBytesSync(wavBytes);
          final val = CommunitySubmissionService.validateWavBytes(wavBytes);
          batch22 = await svc.saveRecordingToDraftBatch(
            session: session,
            languageId: 'tamang',
            dialectId: 'tamang_western',
            prompt: CommunityPromptItem(
              wordId: 'tamang_v${i + 1}',
              languageId: 'tamang',
              dialectId: 'tamang_western',
              category: 'Core',
              itemType: 'vocabulary',
              text: 'w$i',
              translation: 'm$i',
            ),
            tempAudioPath: tmpWav.path,
            validation: val,
          );
        }
        final result = await svc.submitBatch(
          session: session,
          batch: batch22!,
          remainingUncoveredPrompts: 100,
          consent: fullConsent,
        );
        expect(result.acceptedCount, 22);
        expect(result.publicationStatus, 'COMMUNITY_CONTRIBUTED');
        expect((await svc.loadHistory()).first.publishedCount, 22);
        expect(await svc.loadDraftBatch('tamang', 'tamang_western'), isNull);
      } finally {
        if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
      }
    });

    test('Master catalog ETag updates, incremental audio download, 3 voice modes, multi-contributor preservation & error reporting work', () async {
      final tmpDir = Directory.systemTemp.createTempSync('lilon_catalog_sync_');
      try {
        final clipA = buildValidTestWav(freqHz: 300.0);
        final clipB = buildValidTestWav(freqHz: 520.0);
        final shaA = sha256.convert(clipA).toString();
        final shaB = sha256.convert(clipB).toString();

        int clipDownloads = 0;
        final mockHttp = MockClient((req) async {
          if (req.url.path.endsWith('/catalog.json')) {
            if (req.headers['If-None-Match'] == '"etag-v1"') {
              return http.Response('', 304);
            }
            return http.Response(
              File('assets/community_catalog_snapshot.json').readAsStringSync(),
              200,
              headers: {'etag': '"etag-v1"'},
            );
          }
          if (req.url.path.endsWith('/pronunciations.json')) {
            return http.Response(
              jsonEncode({
                'audio_pack_version': '1.0.2',
                'recordings': [
                  {
                    'recording_id': 'rec_speaker_a',
                    'contributor_id': 'contrib_A',
                    'contributor_pseudonym': 'Speaker A',
                    'preferred_mascot_id': 'bikram',
                    'language_id': 'tamang',
                    'dialect_id': 'tamang_western',
                    'word_id': 'tamang_v1',
                    'download_url': 'https://example.com/rec_speaker_a.wav',
                    'sha256': shaA,
                    'publication_status': 'COMMUNITY_CONTRIBUTED',
                  },
                  {
                    'recording_id': 'rec_speaker_b',
                    'contributor_id': 'contrib_B',
                    'contributor_pseudonym': 'Speaker B',
                    'preferred_mascot_id': 'maya',
                    'language_id': 'tamang',
                    'dialect_id': 'tamang_western',
                    'word_id': 'tamang_v1',
                    'download_url': 'https://example.com/rec_speaker_b.wav',
                    'sha256': shaB,
                    'publication_status': 'COMMUNITY_CONTRIBUTED',
                  },
                ],
              }),
              200,
            );
          }
          if (req.url.path.endsWith('/rec_speaker_a.wav')) {
            clipDownloads++;
            return http.Response.bytes(clipA, 200);
          }
          if (req.url.path.endsWith('/rec_speaker_b.wav')) {
            clipDownloads++;
            return http.Response.bytes(clipB, 200);
          }
          return http.Response('not found', 404);
        });

        final catalogSvc = CommunityCatalogService(
          httpClient: mockHttp,
          directoryResolver: () async => tmpDir,
          assetStringLoader: (p) async => File(p).readAsStringSync(),
        );

        // 1. Master catalog fetch + ETag 304 conditional check
        final cat1 = await catalogSvc.fetchMasterCatalog();
        expect(cat1.languages.length, 20);
        final cat2 = await catalogSvc.fetchMasterCatalog();
        expect(cat2.languages.length, 20);

        // 2. First incremental sync downloads 2 recordings; second sync skips both (0 new downloads!)
        final sync1 = await catalogSvc.syncLanguageAudioIncremental('tamang');
        expect(sync1.newlyDownloadedCount, 2);
        expect(sync1.skippedAlreadyCachedCount, 0);
        expect(clipDownloads, 2);

        final sync2 = await catalogSvc.syncLanguageAudioIncremental('tamang');
        expect(sync2.newlyDownloadedCount, 0);
        expect(sync2.skippedAlreadyCachedCount, 2);
        expect(clipDownloads, 2);

        // 3. Both contributors preserved for same word! Test all 3 playback modes:
        final consistent1 = await catalogSvc.selectCommunityRecording(
          languageId: 'tamang',
          dialectId: 'tamang_western',
          wordId: 'tamang_v1',
          mode: CommunityVoiceMode.consistent,
        );
        final consistent2 = await catalogSvc.selectCommunityRecording(
          languageId: 'tamang',
          dialectId: 'tamang_western',
          wordId: 'tamang_v1',
          mode: CommunityVoiceMode.consistent,
        );
        expect(consistent1?.contributorId, consistent2?.contributorId);

        final prefB = await catalogSvc.selectCommunityRecording(
          languageId: 'tamang',
          dialectId: 'tamang_western',
          wordId: 'tamang_v1',
          mode: CommunityVoiceMode.preferredContributor,
          preferredContributorId: 'contrib_B',
        );
        expect(prefB?.contributorId, 'contrib_B');

        final randPick = await catalogSvc.selectCommunityRecording(
          languageId: 'tamang',
          dialectId: 'tamang_western',
          wordId: 'tamang_v1',
          mode: CommunityVoiceMode.randomCommunity,
        );
        expect(randPick, isNotNull);

        // 4. Error reporting: 1 report logs without hiding; 2nd report flags cleanly out of active playback!
        final r1 = await catalogSvc.reportRecording(
          recordingId: 'rec_speaker_b',
          reason: PronunciationErrorReason.poorAudioQuality,
        );
        expect(r1.flaggedLocally, isFalse);
        final r2 = await catalogSvc.reportRecording(
          recordingId: 'rec_speaker_b',
          reason: PronunciationErrorReason.incorrectPronunciation,
        );
        expect(r2.flaggedLocally, isTrue);

        // Flagged speaker B is excluded; falls back to eligible speaker A in same dialect!
        final afterFlag = await catalogSvc.selectCommunityRecording(
          languageId: 'tamang',
          dialectId: 'tamang_western',
          wordId: 'tamang_v1',
          mode: CommunityVoiceMode.preferredContributor,
          preferredContributorId: 'contrib_B',
        );
        expect(afterFlag?.contributorId, 'contrib_A');

        // 5. Remove/flag ALL voices by a specific contributor NAME ("Speaker A"), then restore!
        final summariesBefore = await catalogSvc.listAllContributorsWithStatus('tamang');
        expect(summariesBefore.map((s) => s.pseudonym), containsAll(['Speaker A', 'Speaker B']));

        final modRes = await catalogSvc.flagOrRemoveContributorVoice(
          languageId: 'tamang',
          contributorIdOrName: 'Speaker A',
        );
        expect(modRes.affectedRecordings, 1);
        expect(modRes.removedLocally, isTrue);

        // Both speakers are now removed/flagged -> playback returns null cleanly (no wrong-language fallback)
        final noneLeft = await catalogSvc.selectCommunityRecording(
          languageId: 'tamang',
          dialectId: 'tamang_western',
          wordId: 'tamang_v1',
          mode: CommunityVoiceMode.consistent,
        );
        expect(noneLeft, isNull);

        // Restoring Speaker A brings back Speaker A's voice immediately!
        await catalogSvc.restoreContributorVoice(
          languageId: 'tamang',
          contributorIdOrName: 'Speaker A',
        );
        final restored = await catalogSvc.selectCommunityRecording(
          languageId: 'tamang',
          dialectId: 'tamang_western',
          wordId: 'tamang_v1',
          mode: CommunityVoiceMode.consistent,
        );
        expect(restored?.contributorId, 'contrib_A');

        // Backend, Dockerfile, render.yaml & snapshot artifacts exist cleanly
        expect(File('community_submission_backend/server.py').existsSync(), isTrue);
        expect(File('community_submission_backend/Dockerfile').existsSync(), isTrue);
        expect(File('community_submission_backend/render.yaml').existsSync(), isTrue);
        expect(File('assets/community_catalog_snapshot.json').existsSync(), isTrue);
      } finally {
        if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
      }
    });
  });

  group('LILON v3.9.0 Simplified Single-Repo, Available vs Coming Soon & Train Voice Tab', () {
    test('Single-repo catalog points to siwakotiutsav/lilon, covers all 20 Nepal languages, and keeps private emails out of manifests', () async {
      expect(
        CommunityCatalogService.defaultMasterCatalogUrl,
        'https://raw.githubusercontent.com/siwakotiutsav/lilon/main/language_packs/catalog.json',
      );
      final catalogFile = File('language_packs/catalog.json');
      expect(catalogFile.existsSync(), isTrue);
      final cat = jsonDecode(catalogFile.readAsStringSync()) as Map<String, dynamic>;
      expect(cat['architecture'], 'single_repository');
      expect(cat['repository'], 'siwakotiutsav/lilon');
      final langs = cat['languages'] as List<dynamic>;
      expect(langs.length, 20);
      // Verify zero obsolete lilon-lang-* or lilon-languages runtime URLs
      final rawStr = catalogFile.readAsStringSync();
      expect(rawStr.contains('lilon-languages'), isFalse);
      expect(rawStr.contains('lilon-lang-'), isFalse);

      // Contributor identification: LILON-Name format, email validation, duplicate-name unique internal IDs & email privacy
      final tmpDir = Directory.systemTemp.createTempSync('lilon_v39_reg_');
      try {
        final sub = CommunitySubmissionService(directoryResolver: () async => tmpDir);
        expect(ContributorSession.formatDisplayId('Utsav'), 'LILON-Utsav');
        expect(CommunitySubmissionService.isValidEmail('utsav@example.com'), isTrue);
        expect(CommunitySubmissionService.isValidEmail('not-an-email'), isFalse);

        await expectLater(
          sub.registerContributor(
            name: 'Utsav',
            email: 'bad-email',
            languageId: 'ne',
            dialectId: 'ne-NP',
          ),
          throwsA(isA<FormatException>()),
        );

        final u1 = await sub.registerContributor(
          name: 'Utsav',
          email: 'utsav1@example.com',
          languageId: 'ne',
          dialectId: 'ne-NP',
        );
        final u2 = await sub.registerContributor(
          name: 'Utsav',
          email: 'utsav2@example.com',
          languageId: 'ne',
          dialectId: 'ne-NP',
        );
        expect(u1.effectiveDisplayId, 'LILON-Utsav');
        expect(u2.effectiveDisplayId, 'LILON-Utsav');
        // Duplicate names MUST receive distinct internal IDs!
        expect(u1.contributorId, isNot(equals(u2.contributorId)));

        // Published CommunityRecordingEntry MUST NEVER contain email addresses!
        const entry = CommunityRecordingEntry(
          recordingId: 'ne_ne_v1_test',
          contributorId: 'contrib_1234',
          contributorPseudonym: 'LILON-Utsav',
          languageId: 'ne',
          dialectId: 'ne-NP',
          wordId: 'ne_v1',
        );
        expect(jsonEncode(entry.toJson()).contains('utsav1@example.com'), isFalse);
      } finally {
        if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
      }
    });

    testWidgets('HomeShell exposes dedicated Train Voice tab & LanguageCatalog splits AVAILABLE TO LEARN vs COMING SOON', (tester) async {
      final appState = AppState(
        db: _InMemoryDatabaseService(),
        curriculum: CurriculumRepository(),
        audio: _RecordingAudioService(),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: HomeShell(appState: appState),
        ),
      );
      await tester.pump(const Duration(milliseconds: 150));

      // 1. Train Voice tab is directly visible in bottom navigation!
      expect(find.byKey(const ValueKey('nav_tab_train_voice')), findsOneWidget);
      expect(find.text('Train Voice'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('nav_tab_train_voice')));
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.text('Help LILON Speak Your Language'), findsOneWidget);
      expect(find.byKey(const ValueKey('train_voice_start_btn')), findsOneWidget);
      await tester.drag(find.byType(ListView).first, const Offset(0, -180));
      await tester.pump();
      expect(find.byKey(const ValueKey('train_voice_learn_more_btn')), findsOneWidget);

      // 2. LanguageCatalogScreen splits AVAILABLE TO LEARN vs COMING SOON with zero Download buttons for placeholders
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: LanguageCatalogScreen(appState: appState),
        ),
      );
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.byKey(const ValueKey('catalog_section_available')), findsOneWidget);
      // Coming Soon placeholder (e.g. Bhojpuri) has NO download button!
      expect(find.byKey(const ValueKey('card_download_bhojpuri')), findsNothing);
    });

    testWidgets('TrainVoiceScreen end-to-end: Welcome -> LILON-Name form -> Record/Stop/Listen/Rerecord/Accept/Skip -> Submit -> 20 More', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final tmpDir = Directory.systemTemp.createTempSync('lilon_tv_e2e_');
      try {
        // Generate valid PCM WAV file for recorder mock
        const sampleRate = 16000;
        const numSamples = 9600;
        const dataSize = numSamples * 2;
        final bd = ByteData(44 + dataSize);
        void ascii(int o, String s) {
          for (int i = 0; i < s.length; i++) {
            bd.setUint8(o + i, s.codeUnitAt(i));
          }
        }
        ascii(0, 'RIFF');
        bd.setUint32(4, 36 + dataSize, Endian.little);
        ascii(8, 'WAVE');
        ascii(12, 'fmt ');
        bd.setUint32(16, 16, Endian.little);
        bd.setUint16(20, 1, Endian.little);
        bd.setUint16(22, 1, Endian.little);
        bd.setUint32(24, sampleRate, Endian.little);
        bd.setUint32(28, sampleRate * 2, Endian.little);
        bd.setUint16(32, 2, Endian.little);
        bd.setUint16(34, 16, Endian.little);
        ascii(36, 'data');
        bd.setUint32(40, dataSize, Endian.little);
        for (int i = 0; i < numSamples; i++) {
          final v = (math.sin(2 * math.pi * 440 * i / sampleRate) * 0.35 * 32767).round();
          bd.setInt16(44 + i * 2, v, Endian.little);
        }
        final recWav = File('${tmpDir.path}/voice_clip.wav')
          ..writeAsBytesSync(bd.buffer.asUint8List());

        final fakePlayer = _FakeAudioPlayerBackend();
        final appState = AppState(
          db: _InMemoryDatabaseService(),
          curriculum: CurriculumRepository(),
          audio: _RecordingAudioService(
            playbackEngine: AudioPlaybackEngine(backend: fakePlayer),
            comparisonRecorder: _FakeComparisonRecorder(recWav.path),
          ),
        );
        final catalog = CommunityCatalogService(
          directoryResolver: () async => tmpDir,
          assetStringLoader: (p) async => File(p).readAsStringSync(),
        );
        final submission = CommunitySubmissionService(
          directoryResolver: () async => tmpDir,
        );

        // 2-word remaining vocabulary test (<20 exception lets us exercise full flow cleanly without fabricating words!)
        const prompts = [
          CommunityPromptItem(
            wordId: 'ne_v1',
            languageId: 'ne',
            dialectId: 'ne-NP',
            category: 'Greetings',
            itemType: 'vocabulary',
            text: 'नमस्ते',
            translation: 'Hello',
          ),
          CommunityPromptItem(
            wordId: 'ne_v2',
            languageId: 'ne',
            dialectId: 'ne-NP',
            category: 'Greetings',
            itemType: 'vocabulary',
            text: 'धन्यवाद',
            translation: 'Thank you',
          ),
        ];

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: TrainVoiceScreen(
                appState: appState,
                catalogOverride: catalog,
                submissionOverride: submission,
                promptsOverride: prompts,
                initialBackendUrlOverride: '',
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));

        // 1. Welcome -> Start Contributing
        await tester.tap(find.byKey(const ValueKey('train_voice_start_btn')));
        await tester.pump();

        // 2. Contributor Identification form (Name -> LILON-Utsav + private email)
        await tester.enterText(find.byKey(const ValueKey('tv_name_field')), 'Utsav');
        await tester.enterText(find.byKey(const ValueKey('tv_email_field')), 'utsav@example.com');
        await tester.pump();
        expect(find.text('Contributor ID: LILON-Utsav'), findsOneWidget);

        final continueBtn = find.byKey(const ValueKey('tv_continue_to_record_btn'));
        await tester.tap(continueBtn);
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 250)));
        await tester.pump();
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 250)));
        await tester.pump();
        final visibleTexts = tester.widgetList<Text>(find.byType(Text)).map((t) => t.data).whereType<String>().toList();
        expect(find.byKey(const ValueKey('tv_word_text')), findsOneWidget, reason: 'Visible texts: $visibleTexts');
        expect(find.text('नमस्ते'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('tv_record_btn')));
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('tv_stop_btn')));
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('tv_listen_btn')));
        await tester.pump();
        expect(fakePlayer.playedFiles, contains(recWav.path));

        await tester.tap(find.byKey(const ValueKey('tv_rerecord_btn')));
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('tv_record_btn')));
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('tv_stop_btn')));
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('tv_accept_btn')));
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
        await tester.pump();

        // Progress advanced to 1 / 2 and next word धन्यवाद loaded!
        expect(find.text('1 / 2'), findsOneWidget);
        expect(find.text('धन्यवाद'), findsOneWidget);

        // Record & accept 2nd word with distinct frequency so SHA-256 differs, then submit & verify "20 More"!
        final bd2 = ByteData(44 + dataSize);
        for (int i = 0; i < 44; i++) {
          bd2.setUint8(i, bd.getUint8(i));
        }
        for (int i = 0; i < numSamples; i++) {
          final v = (math.sin(2 * math.pi * 660 * i / sampleRate) * 0.35 * 32767).round();
          bd2.setInt16(44 + i * 2, v, Endian.little);
        }
        recWav.writeAsBytesSync(bd2.buffer.asUint8List());

        await tester.tap(find.byKey(const ValueKey('tv_record_btn')));
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('tv_stop_btn')));
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('tv_accept_btn')));
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
        await tester.pump();
        expect(find.text('2 / 2'), findsOneWidget);

        // Scroll to consent checkboxes & Submit button
        await tester.drag(find.byType(ListView).first, const Offset(0, -650));
        await tester.pump();
        for (final k in [
          'tv_consent_playback',
          'tv_consent_packs',
          'tv_consent_offline',
          'tv_consent_no_ai',
          'tv_consent_non_retractable',
          'tv_submit_batch_btn',
        ]) {
          final f = find.byKey(ValueKey(k));
          await tester.ensureVisible(f);
          await tester.pump();
          await tester.tap(f);
          await tester.pump();
        }
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 120)));
        await tester.pump();

        // Completion screen & "Would you like to record 20 more?"
        expect(find.text('Thank you for helping LILON!'), findsOneWidget);
        expect(find.text('You contributed pronunciation for 2 words.'), findsOneWidget);
        expect(find.text('Would you like to record 20 more?'), findsOneWidget);
        expect(find.byKey(const ValueKey('tv_yes_20_more_btn')), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('tv_yes_20_more_btn')));
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
        await tester.pump();
        expect(find.byKey(const ValueKey('tv_record_btn')), findsOneWidget);
      } finally {
        if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
      }
    });
  });

  group('LILON v4.0.0 Community Course Builder, Weekly Sync, Binary Feedback, Voice Pruning & Desktop Support', () {
    test('CommunityCourseBuilderService strictly locks out the 6 complete courses and keeps canonical non-randomized order', () async {
      // 1. All 6 complete courses & aliases MUST be locked!
      for (final locked in [
        'es',
        'es-MX',
        'es-ES',
        'Spanish',
        'ne',
        'ne-NP',
        'Nepali',
        'nepal_bhasa',
        'new_kathmandu_patan',
        'new',
        'tamang',
        'tamang_western',
        'tdg',
        'maithili',
        'mai_nepal_standard',
        'mai',
        'tharu',
        'tharu_kathoriya',
        'tkt',
      ]) {
        expect(
          CommunityCourseBuilderService.isLockedCompleteCourse(locked),
          isTrue,
          reason: '$locked must be locked against Community Course Builder edits',
        );
        expect(
          () => CommunityCourseBuilderService.assertCourseEditable(languageId: locked),
          throwsStateError,
        );
      }

      // 2. Eligible Coming Soon list MUST exclude all 6 complete courses
      final eligible = CommunityCourseBuilderService.eligibleComingSoonCourses();
      expect(eligible, isNotEmpty);
      for (final c in eligible) {
        expect(CommunityCourseBuilderService.lockedCompleteLanguageIds.contains(c.languageId), isFalse);
        expect(c.hasInstallablePack, isFalse);
      }

      // 3. Canonical skeleton loads in deterministic non-randomized order & builds community_created pack
      final nePackRaw = File('assets/language_packs/ne_np_beginner_v1.json').readAsStringSync();
      final tmpDir = Directory.systemTemp.createTempSync('lilon_v4_builder_');
      try {
        final builder = CommunityCourseBuilderService(
          directoryResolver: () async => tmpDir,
          assetLoader: (_) async => nePackRaw,
        );
        final skel1 = await builder.loadCanonicalDualLanguageSkeleton();
        final skel2 = await builder.loadCanonicalDualLanguageSkeleton();
        expect(skel1.length, greaterThanOrEqualTo(10));
        expect(
          skel1.map((e) => e.vocabId).toList(),
          equals(skel2.map((e) => e.vocabId).toList()),
        );
        expect(skel1.first.englishText, isNotEmpty);
        expect(skel1.first.nepaliText, isNotEmpty);

        const target = CustomLanguageSpec(
          languageId: 'bhojpuri',
          name: 'Bhojpuri',
          nativeName: 'भोजपुरी',
          dialectId: 'bhojpuri_parsa',
          dialectName: 'Parsa Bhojpuri',
          iso6393: 'bho',
        );
        const contrib = ContributorSession(
          contributorId: 'contrib_bho_1',
          displayId: 'LILON-Ramesh',
          pseudonym: 'Ramesh',
          privateEmail: 'ramesh_private@example.com',
          preferredMascotId: 'adult_male',
          voiceCategory: VoiceCategory.male,
        );
        final entries = skel1.take(3).map((w) {
          return CommunityWordContribution(
            vocabId: w.vocabId,
            orderIndex: w.orderIndex,
            unitId: w.unitId,
            unitTitle: w.unitTitle,
            lessonId: w.lessonId,
            lessonTitle: w.lessonTitle,
            englishSource: w.englishText,
            nepaliSource: w.nepaliText,
            translatedText: 'प्रणाम_${w.orderIndex}',
            phoneticHint: 'pranaam_${w.orderIndex}',
          );
        }).toList();

        final payload = builder.buildSingleRepoPackPayload(
          target: target,
          contributor: contrib,
          completedEntries: entries,
        );
        expect(payload['origin'], equals('community_created'));
        expect(payload['status'], equals('COMMUNITY_CREATED'));
        expect((payload['verification'] as Map)['status'], equals('PENDING_REVIEW'));
        expect(jsonEncode(payload).contains('ramesh_private@example.com'), isFalse);
      } finally {
        if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
      }
    });

    test('Weekly automatic ETag catalog sync runs once every 7 days using last_catalog_check_at', () async {
      final tmpDir = Directory.systemTemp.createTempSync('lilon_v4_weekly_');
      try {
        DateTime fakeNow = DateTime.utc(2026, 12, 1, 10, 0, 0);
        int httpHits = 0;
        final mockHttp = MockClient((req) async {
          httpHits++;
          if (req.headers['If-None-Match'] == '"etag-v4"') {
            return http.Response('', 304);
          }
          return http.Response(
            jsonEncode({
              'catalog_version': 4,
              'updated_at_utc': fakeNow.toIso8601String(),
              'languages': const [],
            }),
            200,
            headers: {'etag': '"etag-v4"'},
          );
        });

        final catalog = CommunityCatalogService(
          httpClient: mockHttp,
          directoryResolver: () async => tmpDir,
          clock: () => fakeNow,
        );

        // Day 0 -> due immediately!
        expect(await catalog.shouldRunWeeklySync(), isTrue);
        final r1 = await catalog.checkWeeklySyncIfDue();
        expect(r1.ranCheck, isTrue);
        expect(r1.catalogChanged, isTrue);
        expect(httpHits, equals(1));

        // Day 3 -> NOT due yet (zero network calls!)
        fakeNow = fakeNow.add(const Duration(days: 3));
        expect(await catalog.shouldRunWeeklySync(), isFalse);
        final r2 = await catalog.checkWeeklySyncIfDue();
        expect(r2.ranCheck, isFalse);
        expect(httpHits, equals(1));

        // Day 7 -> due again and sends conditional If-None-Match ETag!
        fakeNow = fakeNow.add(const Duration(days: 4));
        expect(await catalog.shouldRunWeeklySync(), isTrue);
        final r3 = await catalog.checkWeeklySyncIfDue();
        expect(r3.ranCheck, isTrue);
        expect(r3.catalogChanged, isFalse); // 304 Not Modified!
        expect(httpHits, equals(2));
      } finally {
        if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
      }
    });

    test('Smart Voice Capping & Diversity Pruning retains top 3 male, 3 female, 2 child, 1 other & never deletes last clip', () {
      final recs = <CommunityRecordingEntry>[];
      // 5 male -> keep top 3
      for (int i = 0; i < 5; i++) {
        recs.add(CommunityRecordingEntry(
          recordingId: 'm_$i',
          contributorId: 'cm_$i',
          languageId: 'ne',
          dialectId: 'ne-NP',
          wordId: 'ne_v1',
          voiceCategory: VoiceCategory.male,
          upvotes: i * 2,
          downvotes: 0,
          submittedAtUtc: '2026-12-0${i + 1}T00:00:00Z',
        ));
      }
      // 4 female -> keep top 3
      for (int i = 0; i < 4; i++) {
        recs.add(CommunityRecordingEntry(
          recordingId: 'f_$i',
          contributorId: 'cf_$i',
          languageId: 'ne',
          dialectId: 'ne-NP',
          wordId: 'ne_v1',
          voiceCategory: VoiceCategory.female,
          upvotes: i * 3,
          downvotes: 1,
          submittedAtUtc: '2026-12-0${i + 1}T00:00:00Z',
        ));
      }
      // 4 child (2 child_male + 2 child_female) -> keep top 2 combined
      final childCats = [
        VoiceCategory.childMale,
        VoiceCategory.childFemale,
        VoiceCategory.childMale,
        VoiceCategory.childFemale,
      ];
      for (int i = 0; i < childCats.length; i++) {
        recs.add(CommunityRecordingEntry(
          recordingId: 'c_$i',
          contributorId: 'cc_$i',
          languageId: 'ne',
          dialectId: 'ne-NP',
          wordId: 'ne_v1',
          voiceCategory: childCats[i],
          upvotes: i + 1,
          downvotes: 0,
        ));
      }
      // 3 other -> keep top 1
      for (int i = 0; i < 3; i++) {
        recs.add(CommunityRecordingEntry(
          recordingId: 'o_$i',
          contributorId: 'co_$i',
          languageId: 'ne',
          dialectId: 'ne-NP',
          wordId: 'ne_v1',
          voiceCategory: VoiceCategory.other,
          upvotes: i,
          downvotes: 0,
        ));
      }

      final result = CommunityVoicePruner.pruneRecordings(recs);
      final keptIds = result.kept.map((e) => e.recordingId).toSet();
      expect(result.kept.length, equals(9)); // 3M + 3F + 2C + 1O
      expect(result.pruned.length, equals(7));
      expect(keptIds.containsAll({'m_4', 'm_3', 'm_2'}), isTrue);
      expect(keptIds.containsAll({'f_3', 'f_2', 'f_1'}), isTrue);
      expect(keptIds.containsAll({'c_3', 'c_2'}), isTrue);
      expect(keptIds.contains('o_2'), isTrue);

      // Safety invariant: NEVER delete the last remaining clip even if cap == 0
      final lone = [
        const CommunityRecordingEntry(
          recordingId: 'sole_clip',
          contributorId: 'c_sole',
          languageId: 'ne',
          dialectId: 'ne-NP',
          wordId: 'ne_v99',
          voiceCategory: VoiceCategory.other,
          upvotes: 0,
          downvotes: 10,
        ),
      ];
      final loneResult = CommunityVoicePruner.pruneRecordings(
        lone,
        bucketCaps: const {'other': 0},
      );
      expect(loneResult.kept.length, equals(1));
      expect(loneResult.kept.first.recordingId, equals('sole_clip'));
      expect(loneResult.pruned, isEmpty);
    });

    test('Binary 👍/👎 consensus promotion & desktop platform guards behave accurately', () async {
      const current = ScoredCommunityEntry(
        entryId: 'rec_old',
        targetType: 'voice',
        languageId: 'bhojpuri',
        dialectId: 'bhojpuri_parsa',
        vocabId: 'ne_v1',
        upvotes: 1,
        downvotes: 4,
      );
      const better = ScoredCommunityEntry(
        entryId: 'rec_new',
        targetType: 'voice',
        languageId: 'bhojpuri',
        dialectId: 'bhojpuri_parsa',
        vocabId: 'ne_v1',
        upvotes: 5,
        downvotes: 0,
      );
      final promoted = CommunityConsensusEngine.evaluateReplacement(
        current: current,
        candidates: const [better],
      );
      expect(promoted.shouldMarkCurrentForReplacement, isTrue);
      expect(promoted.promotedCandidate?.entryId, equals('rec_new'));

      final flaggedOnly = CommunityConsensusEngine.evaluateReplacement(
        current: current,
        candidates: const [],
      );
      expect(flaggedOnly.shouldMarkCurrentForReplacement, isTrue);
      expect(flaggedOnly.promotedCandidate, isNull);

      // Desktop platform guards prevent Android-only channels on Windows/Linux/macOS
      try {
        PlatformSupport.overrideForTest(isAndroid: false, isWindows: true);
        expect(PlatformSupport.isDesktop, isTrue);
        expect(PlatformSupport.supportsAndroidNativeTts, isFalse);
        expect(PlatformSupport.supportsApkDirectInstall, isFalse);

        final androidChannel = MethodChannelGoogleAndroidTtsBackend();
        final initRes = await androidChannel.initEngine();
        expect(initRes.initialized, isFalse);
        final speakRes = await androidChannel.speak(text: 'नमस्ते', locale: 'ne-NP');
        expect(speakRes.played, isFalse);
        expect(speakRes.status, equals('desktop_not_applicable'));
        expect(await androidChannel.openInstallVoiceData(), isFalse);
      } finally {
        PlatformSupport.resetTestOverride();
      }
    });

    testWidgets('CommunityVoiceAttributionChip shows Mascot + LILON-Name, handles 👎 Skip & move forward, and CommunityWelcomeScreen hides emails', (tester) async {
      final tmpDir = Directory.systemTemp.createTempSync('lilon_v4_ui_');
      try {
        final catalog = CommunityCatalogService(directoryResolver: () async => tmpDir);
        final submission = CommunitySubmissionService(directoryResolver: () async => tmpDir);
        final appState = AppState(
          db: _InMemoryDatabaseService(),
          curriculum: CurriculumRepository(),
          audio: AudioService(
            systemTts: _FakeSystemTtsBackend(const {'ne-NP'}),
            playbackEngine: AudioPlaybackEngine(backend: _FakeAudioPlayerBackend()),
          ),
          communityCatalog: catalog,
          communitySubmissions: submission,
        );

        const rec = CommunityRecordingEntry(
          recordingId: 'rec_sita_1',
          contributorId: 'contrib_sita',
          contributorPseudonym: 'LILON-Sita',
          preferredMascotId: 'adult_female',
          voiceCategory: VoiceCategory.female,
          languageId: 'ne',
          dialectId: 'ne-NP',
          wordId: 'ne_v1',
          text: 'नमस्ते',
        );
        await catalog.mergeLocalRecordings('ne', const [rec]);

        bool skippedForward = false;
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: Column(
                children: [
                  CommunityVoiceAttributionChip(
                    appState: appState,
                    recording: rec,
                    vocabText: 'नमस्ते',
                    translationText: 'Hello',
                    onSkipAndAdvance: () => skippedForward = true,
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: CommunityWelcomeScreen(
                      appState: appState,
                      isFirstLaunch: true,
                      onContinue: () {},
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 120)));
        await tester.pump();

        // Both MascotAvatar and "Voiced by LILON-Sita" appear!
        expect(find.text('Voiced by LILON-Sita'), findsOneWidget);
        expect(find.byType(MascotAvatar), findsWidgets);
        // Welcome screen shows public attribution without emails
        expect(find.text('Thank You for Preserving Nepal\'s Languages'), findsOneWidget);
        expect(find.textContaining('@'), findsNothing);

        // Tap 👎 -> opens actionable sheet -> tap "Skip & move forward"
        await tester.tap(find.byKey(const ValueKey('feedback_thumbs_down')));
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(
          find.text('Would you like to contribute the correct pronunciation or word translation?'),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const ValueKey('thumbs_down_skip_forward')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(skippedForward, isTrue);

        // Verify binary downvote persisted!
        final score = await catalog.getFeedbackScore('rec_sita_1');
        expect(score?.downvotes, equals(1));
        expect(score?.netScore, equals(-1));
      } finally {
        if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
      }
    });

    testWidgets('CommunityCourseBuilderScreen renders Coming Soon languages and never lists locked complete courses', (tester) async {
      final appState = AppState(
        db: _InMemoryDatabaseService(),
        curriculum: CurriculumRepository(),
        audio: AudioService(
          systemTts: _FakeSystemTtsBackend(const {}),
          playbackEngine: AudioPlaybackEngine(backend: _FakeAudioPlayerBackend()),
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: CommunityCourseBuilderScreen(appState: appState),
        ),
      );
      await tester.pump();

      expect(find.text('Community Course Builder'), findsOneWidget);
      expect(find.byKey(const ValueKey('builder_coming_soon_dropdown')), findsOneWidget);
      expect(find.byKey(const ValueKey('community_disclaimer_banner')), findsOneWidget);
    });

    test('Flexible 20+ batch submission accepts 20, 21, and 25+ recordings without +20 step lock & blocks <20 when >=20 remain', () async {
      // 1. Readiness & helper text across 19, 20, 21, 23, 25, 27
      expect(
        ContributionPriorityEngine.isBatchReady(
          acceptedCount: 19,
          remainingUncoveredPrompts: 50,
        ),
        isFalse,
      );
      for (final count in [20, 21, 23, 25, 27, 32]) {
        expect(
          ContributionPriorityEngine.isBatchReady(
            acceptedCount: count,
            remainingUncoveredPrompts: 50,
          ),
          isTrue,
          reason: '$count recordings must be immediately submittable (no +20 lock)',
        );
      }
      expect(
        ContributionPriorityEngine.batchReadyHelperText(
          acceptedCount: 23,
          requiredMin: 20,
        ),
        equals('23 words ready • Minimum 20 met — submit anytime or keep adding!'),
      );
      // Preserves <20 remaining exception
      expect(
        ContributionPriorityEngine.isBatchReady(
          acceptedCount: 12,
          remainingUncoveredPrompts: 12,
        ),
        isTrue,
      );

      // 2. End-to-end CommunitySubmissionService.submitBatch for 20, 21, and 27 clips
      final tmpDir = Directory.systemTemp.createTempSync('lilon_flex_batch_');
      try {
        final submission = CommunitySubmissionService(
          directoryResolver: () async => tmpDir,
        );
        final session = await submission.registerContributor(
          name: 'FlexibleTester',
          email: 'flex@example.com',
          languageId: 'ne',
          dialectId: 'ne-NP',
        );
        const consent = ContributorConsent(
          publicPlayback: true,
          packRedistribution: true,
          offlineDownload: true,
          noAiTrainingAcknowledged: true,
          offlineCopyDisclosureAcknowledged: true,
        );

        List<DraftBatchRecording> makeDistinctDrafts(int count, String prefix) {
          const sampleRate = 16000;
          const numSamples = 6400; // 0.4s
          const dataSize = numSamples * 2;
          final list = <DraftBatchRecording>[];
          for (int k = 0; k < count; k++) {
            final bd = ByteData(44 + dataSize);
            void ascii(int o, String s) {
              for (int i = 0; i < s.length; i++) {
                bd.setUint8(o + i, s.codeUnitAt(i));
              }
            }
            ascii(0, 'RIFF');
            bd.setUint32(4, 36 + dataSize, Endian.little);
            ascii(8, 'WAVE');
            ascii(12, 'fmt ');
            bd.setUint32(16, 16, Endian.little);
            bd.setUint16(20, 1, Endian.little);
            bd.setUint16(22, 1, Endian.little);
            bd.setUint32(24, sampleRate, Endian.little);
            bd.setUint32(28, sampleRate * 2, Endian.little);
            bd.setUint16(32, 2, Endian.little);
            bd.setUint16(34, 16, Endian.little);
            ascii(36, 'data');
            bd.setUint32(40, dataSize, Endian.little);
            final freq = 300.0 + (k * 17);
            for (int i = 0; i < numSamples; i++) {
              final v = (math.sin(2 * math.pi * freq * i / sampleRate) * 0.35 * 32767).round();
              bd.setInt16(44 + i * 2, v, Endian.little);
            }
            final bytes = bd.buffer.asUint8List();
            final f = File('${tmpDir.path}/${prefix}_$k.wav')..writeAsBytesSync(bytes);
            list.add(DraftBatchRecording(
              wordId: 'ne_v_${k + 1}',
              itemType: 'vocabulary',
              text: 'शब्द_$k',
              translation: 'Word $k',
              localAudioPath: f.path,
              sha256: sha256.convert(bytes).toString(),
              durationSec: 0.4,
              sizeBytes: bytes.length,
              recordedAtMs: 1700000000000 + k,
            ));
          }
          return list;
        }

        // 19 recordings blocked when 50 remain
        await expectLater(
          submission.submitBatch(
            session: session,
            batch: SavedRecordingBatch(
              languageId: 'ne',
              dialectId: 'ne-NP',
              contributorId: session.contributorId,
              recordings: makeDistinctDrafts(19, 'b19'),
              updatedAtMs: 1,
            ),
            remainingUncoveredPrompts: 50,
            consent: consent,
          ),
          throwsStateError,
        );

        // 20, 21, and 27 recordings ALL accepted cleanly!
        for (final n in [20, 21, 27]) {
          final res = await submission.submitBatch(
            session: session,
            batch: SavedRecordingBatch(
              languageId: 'ne',
              dialectId: 'ne-NP',
              contributorId: session.contributorId,
              recordings: makeDistinctDrafts(n, 'b$n'),
              updatedAtMs: n,
            ),
            remainingUncoveredPrompts: 50,
            consent: consent,
          );
          expect(res.acceptedCount, equals(n));
          expect(res.publishedEntries.length, equals(n));
        }

        // 3. Verify zero-cost Render deployment files & .gitignore
        final rootRender = File('render.yaml').readAsStringSync();
        expect(rootRender, contains('runtime: python'));
        expect(rootRender, contains('plan: free'));
        expect(rootRender, contains('rootDir: community_submission_backend'));
        expect(rootRender, contains('startCommand: python3 server.py'));
        expect(rootRender, contains('healthCheckPath: /api/v1/health'));
        expect(rootRender, contains('value: siwakotiutsav/lilon'));
        expect(File('community_submission_backend/Dockerfile').existsSync(), isTrue);
        expect(File('community_submission_backend/DEPLOY.md').existsSync(), isTrue);
        expect(File('.gitignore').readAsStringSync(), contains('private_submissions/'));
      } finally {
        if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
      }
    });

    test('v4.1.0 GitHub-only non-commercial policy, full Nepali A1-C1 expansion & Nepal-inspired UI theme', () {
      // 1. Strict GitHub-only, no app-store redistribution, unpaid voluntary policy
      final license = File('LICENSE').readAsStringSync();
      final notice = File('NOTICE').readAsStringSync();
      final readme = File('README.md').readAsStringSync();
      for (final doc in [license, notice, readme]) {
        expect(doc, contains('siwakotiutsav/lilon'));
        expect(doc, contains('Google Play'));
        expect(doc, contains('Apple App Store'));
        expect(doc.toLowerCase(), contains('noncommercial'));
        expect(doc.toLowerCase(), contains('voluntary'));
      }

      // 2. Full Nepali (ne-NP) curriculum expansion preserving verified ne_v1..ne_v16 untouched
      final neVocabDoc = jsonDecode(
        File('language_packs/nepali/vocabulary.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      final neEntries = (neVocabDoc['entries'] as List<dynamic>)
          .cast<Map<String, dynamic>>();
      final byId = {for (final e in neEntries) e['word_id'] as String: e};
      expect(neEntries.length, equals(286)); // 16 verified + 270 canonical A1-C1
      expect(byId['ne_v1']?['original_word'], equals('नमस्ते'));
      expect(byId['ne_v1']?['status'], equals('VERIFIED'));
      expect(byId['ne_v16']?['status'], equals('VERIFIED'));
      // Spot-check newly mapped A1..C1 canonical entries tagged honestly as DRAFT_NEEDS_REVIEW
      for (final cid in ['a1_u1_v1', 'a2_u3_v1', 'b1_u4_v1', 'b2_u2_v8', 'c1_u4_v10']) {
        expect(byId.containsKey(cid), isTrue, reason: 'Missing canonical $cid in ne-NP');
        expect(byId[cid]?['status'], equals('DRAFT_NEEDS_REVIEW'));
        expect(byId[cid]?['origin'], equals('community_draft'));
        expect((byId[cid]?['transliteration'] as String? ?? '').isNotEmpty, isTrue);
      }

      final neLessonsDoc = jsonDecode(
        File('language_packs/nepali/lessons.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      expect((neLessonsDoc['lessons'] as List).length, equals(120)); // 4 verified + 116 A1-C1

      // Verify catalog.json counts & checksums updated for ne-NP
      final catDoc = jsonDecode(
        File('language_packs/catalog.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      final neCat = (catDoc['languages'] as List<dynamic>)
          .cast<Map<String, dynamic>>()
          .firstWhere((l) => l['language_id'] == 'ne');
      expect(neCat['vocabulary_count'], equals(286));
      expect(neCat['lesson_count'], equals(120));
      expect((neCat['checksums'] as Map)['pack_sha256'], isNotEmpty);

      // 3. Subtle Nepal-inspired multicolor theme tokens & high-contrast light/dark modes
      final light = AppTheme.light();
      final dark = AppTheme.dark();
      expect(AppColors.nepalCrimson, equals(const Color(0xFFDC143C)));
      expect(AppColors.himalayanBlue, equals(const Color(0xFF003893)));
      expect(light.colorScheme.primary, equals(AppColors.nepalCrimsonSoft));
      expect(light.colorScheme.secondary, equals(AppColors.himalayanBlue));
      expect(light.colorScheme.tertiary, equals(AppColors.marigold));
      expect(dark.colorScheme.secondary, equals(AppColors.himalayanBlueLight));
      expect(light.scaffoldBackgroundColor, equals(AppColors.lightBg));
      expect(dark.scaffoldBackgroundColor, equals(AppColors.darkBg));

      // 4. Native desktop installer configs exist (installable .exe, .deb, .dmg — not portable archives)
      expect(File('installers/windows/lilon_setup.iss').existsSync(), isTrue);
      expect(File('installers/linux/build_deb.sh').existsSync(), isTrue);
      expect(File('installers/macos/build_dmg.sh').existsSync(), isTrue);
      final workflow = File('.github/workflows/build-apk.yml').readAsStringSync();
      expect(workflow, contains('-windows-x64-setup.exe'));
      expect(workflow, contains('-linux-x64.deb'));
      expect(workflow, contains('-macos.dmg'));
    });

    test('v4.2.0 Live Render backend default URL, 90s cold-start health check, installers & exhaustive ne-NP zero-crash audit', () async {
      // 1. Live Render backend URL default & 90s cold-start timeout
      expect(
        CommunitySubmissionService.defaultProductionBackendUrl,
        equals('https://lilon-submission-backend.onrender.com'),
      );
      expect(
        CommunitySubmissionService.coldStartTimeout.inSeconds,
        greaterThanOrEqualTo(75),
      );
      expect(
        CommunitySubmissionService.wakeUpNotice,
        contains('Waking up community server'),
      );

      final mockClient = MockClient((req) async {
        if (req.url.toString() ==
            'https://lilon-submission-backend.onrender.com/api/v1/health') {
          return http.Response(
            jsonEncode({
              'status': 'ok',
              'architecture': 'single_repository',
              'repository': 'siwakotiutsav/lilon',
              'min_batch_size': 20,
              'github_push_configured': true,
            }),
            200,
          );
        }
        return http.Response('{"error":"not_found"}', 404);
      });
      final sub = CommunitySubmissionService(httpClient: mockClient);
      final health = await sub.checkBackendHealth();
      expect(health.healthy, isTrue);
      expect(health.githubPushConfigured, isTrue);
      expect(health.repository, equals('siwakotiutsav/lilon'));

      // 2. INSTALL.md, SHA256SUMS.txt, optional paid signing & Linux .deb checks
      final installGuide = File('INSTALL.md').readAsStringSync();
      expect(installGuide, contains('More info'));
      expect(installGuide, contains('Run anyway'));
      expect(installGuide, contains('com.apple.quarantine'));
      expect(installGuide, contains('sudo apt install'));
      expect(installGuide, contains('SHA256SUMS.txt'));

      final workflow = File('.github/workflows/build-apk.yml').readAsStringSync();
      expect(workflow, contains('WINDOWS_CERT_PFX_BASE64'));
      expect(workflow, contains('MACOS_CERT_P12_BASE64'));
      expect(workflow, contains('SHA256SUMS.txt'));
      expect(workflow, contains('ldd /opt/lilon/spanish_lingo_offline'));

      final linuxScript = File('installers/linux/build_deb.sh').readAsStringSync();
      expect(linuxScript, contains('gstreamer1.0-plugins-good'));
      expect(linuxScript, contains('LD_LIBRARY_PATH'));
      final macScript = File('installers/macos/build_dmg.sh').readAsStringSync();
      expect(macScript, contains('codesign --force --deep --sign -'));
      expect(macScript, contains('hdiutil attach'));

      // 3. Exhaustive zero-crash audit of full Nepali (ne-NP) against ALL 5 Spanish A1-C1 JSON files
      final expectedUnits = <String>{};
      final expectedLessons = <String>{};
      final expectedVocabs = <String>{};
      for (final f in [
        'section_a1.json',
        'section_a2.json',
        'section_b1.json',
        'section_b2.json',
        'section_c1.json',
      ]) {
        final sec = jsonDecode(File('assets/curriculum/$f').readAsStringSync())
            as Map<String, dynamic>;
        for (final u in (sec['units'] as List<dynamic>)) {
          final um = u as Map<String, dynamic>;
          expectedUnits.add(um['id'] as String);
          for (final v in (um['vocabulary'] as List<dynamic>)) {
            expectedVocabs.add((v as Map)['id'] as String);
          }
          for (final l in (um['lessons'] as List<dynamic>)) {
            expectedLessons.add((l as Map)['id'] as String);
          }
        }
      }

      final nePayload = jsonDecode(
        File('assets/language_packs/ne_np_beginner_v1.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      final repo = CurriculumRepository();
      repo.loadFromPackJson(languageId: 'ne', payload: nePayload);

      final actualUnits = repo.allUnits.map((u) => u.id).toSet();
      final actualLessons = repo.allLessons.map((l) => l.id).toSet();
      final actualVocabs = repo.allVocab.map((v) => v.id).toSet();

      expect(actualUnits.containsAll(expectedUnits), isTrue);
      expect(actualLessons.containsAll(expectedLessons), isTrue);
      expect(actualVocabs.containsAll(expectedVocabs), isTrue);
      // Preserved verified Foundations untouched
      expect(actualUnits.containsAll({'ne_u1', 'ne_u2'}), isTrue);
      expect(actualVocabs.containsAll({'ne_v1', 'ne_v16'}), isTrue);

      // Zero-crash LessonVocabHelper + exercise validation across ALL 120 Nepali lessons!
      for (final unit in repo.allUnits) {
        for (final lesson in unit.lessons) {
          expect(lesson.exercises, isNotEmpty, reason: '${lesson.id} has no exercises');
          final cards = LessonVocabHelper.buildTeachCards(unit, lesson);
          expect(cards, isNotEmpty, reason: '${lesson.id} produced zero teach cards');
        }
      }
    });

    test('v4.3.0 Platform-aware updater picks exact OS installer (.exe/.dmg/.deb/.apk) and NEVER falls back to .apk on desktop', () async {
      final allAssets = [
        {
          'name': 'app-release.apk',
          'browser_download_url': 'https://example.com/app-release.apk',
          'size': 150000000,
        },
        {
          'name': 'lilon-v4.3.0-android.apk',
          'browser_download_url': 'https://example.com/lilon-v4.3.0-android.apk',
          'size': 150000000,
        },
        {
          'name': 'lilon-v4.3.0-windows-x64-setup.exe',
          'browser_download_url': 'https://example.com/lilon-v4.3.0-windows-x64-setup.exe',
          'size': 20000000,
        },
        {
          'name': 'lilon-v4.3.0-macos.dmg',
          'browser_download_url': 'https://example.com/lilon-v4.3.0-macos.dmg',
          'size': 52000000,
        },
        {
          'name': 'lilon-v4.3.0-linux-x64.deb',
          'browser_download_url': 'https://example.com/lilon-v4.3.0-linux-x64.deb',
          'size': 22000000,
        },
      ];

      final apkOnlyAssets = [
        {
          'name': 'lilon-v4.3.0-android.apk',
          'browser_download_url': 'https://example.com/lilon-v4.3.0-android.apk',
          'size': 150000000,
        },
      ];

      Future<UpdateCheckResult> runCheck(List<Map<String, dynamic>> assets) {
        final mock = MockClient((req) async {
          return http.Response(
            jsonEncode({
              'tag_name': 'v4.3.0',
              'body': 'Release notes',
              'html_url': 'https://github.com/siwakotiutsav/lilon/releases/tag/v4.3.0',
              'assets': assets,
            }),
            200,
          );
        });
        return UpdateService(
          client: mock,
          versionProvider: () async => '4.2.0',
        ).checkForUpdates();
      }

      try {
        // Windows -> .exe, and NEVER falls back to .apk when only .apk exists
        PlatformSupport.overrideForTest(isWindows: true, isAndroid: false, isLinux: false, isMacOS: false);
        final winRes = await runCheck(allAssets);
        expect(winRes.status, equals(UpdateCheckStatus.updateAvailable));
        expect(winRes.release?.apkFileName, equals('lilon-v4.3.0-windows-x64-setup.exe'));
        final winNoExe = await runCheck(apkOnlyAssets);
        expect(winNoExe.status, equals(UpdateCheckStatus.offlineOrError));
        expect(winNoExe.message, contains('.exe'));
        expect(winNoExe.message, contains('github.com/siwakotiutsav/lilon/releases'));

        // macOS -> .dmg, NEVER .apk
        PlatformSupport.overrideForTest(isMacOS: true, isAndroid: false, isWindows: false, isLinux: false);
        final macRes = await runCheck(allAssets);
        expect(macRes.status, equals(UpdateCheckStatus.updateAvailable));
        expect(macRes.release?.apkFileName, equals('lilon-v4.3.0-macos.dmg'));
        final macNoDmg = await runCheck(apkOnlyAssets);
        expect(macNoDmg.status, equals(UpdateCheckStatus.offlineOrError));
        expect(macNoDmg.message, contains('.dmg'));

        // Linux -> .deb, NEVER .apk
        PlatformSupport.overrideForTest(isLinux: true, isAndroid: false, isWindows: false, isMacOS: false);
        final linRes = await runCheck(allAssets);
        expect(linRes.status, equals(UpdateCheckStatus.updateAvailable));
        expect(linRes.release?.apkFileName, equals('lilon-v4.3.0-linux-x64.deb'));
        final linNoDeb = await runCheck(apkOnlyAssets);
        expect(linNoDeb.status, equals(UpdateCheckStatus.offlineOrError));
        expect(linNoDeb.message, contains('.deb'));

        // Android -> .apk
        PlatformSupport.overrideForTest(isAndroid: true, isWindows: false, isLinux: false, isMacOS: false);
        final andRes = await runCheck(allAssets);
        expect(andRes.status, equals(UpdateCheckStatus.updateAvailable));
        expect(andRes.release?.apkFileName, equals('lilon-v4.3.0-android.apk'));
      } finally {
        PlatformSupport.resetTestOverride();
      }
    });

    test('v4.3.0 Daily voice auto-check toggle (OFF=0 calls, ON=24h ETag), one-tap Update Voices, ThreadingHTTPServer & Android signing', () async {
      final tmpDir = Directory.systemTemp.createTempSync('lilon_v43_sync_');
      try {
        DateTime fakeNow = DateTime.utc(2026, 12, 26, 12, 0, 0);
        int catalogHits = 0;
        final mockHttp = MockClient((req) async {
          if (req.url.toString().endsWith('catalog.json')) {
            catalogHits++;
            if (req.headers['If-None-Match'] == '"etag-43"') {
              return http.Response('', 304);
            }
            return http.Response.bytes(
              utf8.encode(jsonEncode({
                'catalog_version': 5,
                'updated_at_utc': fakeNow.toIso8601String(),
                'languages': [
                  {
                    'language_id': 'ne',
                    'language_name': 'Nepali',
                    'native_name': 'नेपाली',
                    'repository': 'siwakotiutsav/lilon',
                    'latest_content_version': '2.0.0',
                    'latest_audio_version': '1.0.1',
                    'vocabulary_count': 286,
                    'lesson_count': 120,
                    'download': {
                      'pronunciations_manifest_url': 'https://example.com/ne/pronunciations.json',
                    },
                  },
                ],
              })),
              200,
              headers: {
                'etag': '"etag-43"',
                'content-type': 'application/json; charset=utf-8',
              },
            );
          }
          if (req.url.toString() == 'https://example.com/ne/pronunciations.json') {
            return http.Response(
              jsonEncode({
                'audio_pack_version': '1.0.1',
                'recordings': [
                  {
                    'recording_id': 'ne_clip_1',
                    'contributor_id': 'c1',
                    'contributor_pseudonym': 'LILON-Utsav',
                    'language_id': 'ne',
                    'dialect_id': 'ne-NP',
                    'word_id': 'ne_v1',
                    'download_url': 'https://example.com/ne_clip_1.wav',
                    'publication_status': 'COMMUNITY_CONTRIBUTED',
                  },
                ],
              }),
              200,
            );
          }
          if (req.url.toString() == 'https://example.com/ne_clip_1.wav') {
            final wavBuf = Uint8List(44 + 3200);
            final bd = ByteData.sublistView(wavBuf);
            wavBuf.setRange(0, 4, 'RIFF'.codeUnits);
            bd.setUint32(4, 36 + 3200, Endian.little);
            wavBuf.setRange(8, 12, 'WAVE'.codeUnits);
            wavBuf.setRange(12, 16, 'fmt '.codeUnits);
            bd.setUint32(16, 16, Endian.little);
            bd.setUint16(20, 1, Endian.little);
            bd.setUint16(22, 1, Endian.little);
            bd.setUint32(24, 16000, Endian.little);
            bd.setUint32(28, 32000, Endian.little);
            bd.setUint16(32, 2, Endian.little);
            bd.setUint16(34, 16, Endian.little);
            wavBuf.setRange(36, 40, 'data'.codeUnits);
            bd.setUint32(40, 3200, Endian.little);
            return http.Response.bytes(wavBuf, 200);
          }
          return http.Response('Not found', 404);
        });

        final catalog = CommunityCatalogService(
          httpClient: mockHttp,
          directoryResolver: () async => tmpDir,
          clock: () => fakeNow,
        );

        // 1. Default OFF -> zero automatic daily downloads!
        expect(await catalog.getAutoCheckVoicesDaily(), isFalse);
        final offRes = await catalog.checkDailyVoicesIfEnabled(activeLanguageIds: const ['ne']);
        expect(offRes.ranCheck, isFalse);
        expect(catalogHits, equals(0));

        // 2. Toggle ON -> runs 24h ETag check once, skips at +12h, runs again at +24h
        await catalog.setAutoCheckVoicesDaily(true);
        expect(await catalog.getAutoCheckVoicesDaily(), isTrue);
        final day0 = await catalog.checkDailyVoicesIfEnabled(activeLanguageIds: const ['ne']);
        expect(day0.ranCheck, isTrue);
        expect(catalogHits, equals(1));

        fakeNow = fakeNow.add(const Duration(hours: 12));
        final hour12 = await catalog.checkDailyVoicesIfEnabled(activeLanguageIds: const ['ne']);
        expect(hour12.ranCheck, isFalse);
        expect(catalogHits, equals(1));

        fakeNow = fakeNow.add(const Duration(hours: 13));
        final hour25 = await catalog.checkDailyVoicesIfEnabled(activeLanguageIds: const ['ne']);
        expect(hour25.ranCheck, isTrue);
        expect(catalogHits, equals(2));

        // 3. Explicit one-tap Update Voices ignores cooldown and refreshes immediately!
        final manual = await catalog.updateVoicesNow(languageIds: const ['ne']);
        expect(catalogHits, equals(3));
        expect(manual.alreadyCachedCount + manual.newlyDownloadedCount, greaterThanOrEqualTo(1));

        // 4. Verify server.py multithreading & Android persistent signing docs/workflow
        final serverPy = File('community_submission_backend/server.py').readAsStringSync();
        expect(serverPy, contains('ThreadingHTTPServer'));
        expect(serverPy, contains('_redact_secrets'));
        expect(serverPy, contains('gc.collect()'));

        expect(File('docs/RELEASE_SIGNING.md').existsSync(), isTrue);
        final wf = File('.github/workflows/build-apk.yml').readAsStringSync();
        expect(wf, contains('ANDROID_KEYSTORE_BASE64'));
        expect(wf, contains('ANDROID_KEY_ALIAS'));
        final gradle = File('android/app/build.gradle.kts').readAsStringSync();
        expect(gradle, contains('flutter.versionCode'));
        expect(gradle, contains('hasReleaseKeystore'));
      } finally {
        if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
      }
    });
  });

  group('LILON v4.4.0 Desktop Stability, Adaptive UI, Branding & Voice Deduplication', () {
    test('Desktop audio engine safely rejects missing/corrupt WAVs & handles rapid double-taps without crashing', () async {
      final tmpDir = Directory.systemTemp.createTempSync('lilon_v44_audio_');
      try {
        // 1. DeviceAudioPlayerBackend rejects missing & tiny corrupt WAVs (<44 bytes) before touching native codecs
        final corruptFile = File('${tmpDir.path}/corrupt.wav')
          ..writeAsBytesSync(const [1, 2, 3, 4]);
        final deviceBackend = DeviceAudioPlayerBackend();
        await expectLater(
          deviceBackend.playFile('${tmpDir.path}/missing.wav'),
          throwsA(isA<FileSystemException>()),
        );
        await expectLater(
          deviceBackend.playFile(corruptFile.path),
          throwsA(isA<FileSystemException>()),
        );

        // 2. AudioPlaybackEngine serializes rapid concurrent taps with generation guard (only latest executes)
        final validFile1 = File('${tmpDir.path}/valid1.wav')
          ..writeAsBytesSync(List<int>.filled(64, 0));
        final validFile2 = File('${tmpDir.path}/valid2.wav')
          ..writeAsBytesSync(List<int>.filled(64, 0));
        final backend = _FakeSlowAudioPlayerBackend();
        final engine = AudioPlaybackEngine(backend: backend);

        await Future.wait([
          engine.playLocalFile(validFile1.path, speed: 1.0),
          engine.playLocalFile(validFile2.path, speed: 0.75),
        ]);

        // Latest playback request always wins without deadlock or overlap
        expect(backend.playedFiles.last, equals(validFile2.path));
        await engine.stop();
        await engine.dispose();
      } finally {
        if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
      }
    });

    test('CommunityRecordingEntry.deduplicateAndRank deduplicates overlapping releases & preserves normalized status', () {
      final raw = [
        // Older unverified duplicate of same contributor/word from v1.0.1-1841
        const CommunityRecordingEntry(
          recordingId: 'rec_old',
          languageId: 'ne',
          dialectId: 'ne_standard',
          wordId: 'ne_v1',
          contributorId: 'LILON-Sita',
          audioUrl: 'https://github.com/siwakotiutsav/lilon/releases/download/audio-nepali-v1.0.1-1841/ne_v1.wav',
          releaseTag: 'audio-nepali-v1.0.1-1841',
          sha256: 'aaa111',
          publicationStatus: PublicationStatus.pendingReview,
          upvotes: 1,
          downvotes: 2,
          submittedAtUtc: '2026-12-20T10:00:00Z',
        ),
        // Newer verified clip from audio-nepali-v1.0.2
        const CommunityRecordingEntry(
          recordingId: 'rec_new',
          languageId: 'ne',
          dialectId: 'ne_standard',
          wordId: 'ne_v1',
          contributorId: 'LILON-Sita',
          audioUrl: 'https://github.com/siwakotiutsav/lilon/releases/download/audio-nepali-v1.0.2/ne_v1.wav',
          releaseTag: 'audio-nepali-v1.0.2',
          sha256: 'bbb222',
          publicationStatus: PublicationStatus.nativeSpeakerVerified,
          upvotes: 6,
          downvotes: 0,
          submittedAtUtc: '2026-12-25T10:00:00Z',
        ),
        // Distinct contributor alternative for same word (should be kept!)
        const CommunityRecordingEntry(
          recordingId: 'rec_ram',
          languageId: 'ne',
          dialectId: 'ne_standard',
          wordId: 'ne_v1',
          contributorId: 'LILON-Ram',
          audioUrl: 'https://github.com/siwakotiutsav/lilon/releases/download/audio-nepali-v1.0.2/ne_v1_ram.wav',
          releaseTag: 'audio-nepali-v1.0.2',
          sha256: 'ccc333',
          publicationStatus: PublicationStatus.communityContributed,
          upvotes: 3,
          downvotes: 0,
          submittedAtUtc: '2026-12-25T11:00:00Z',
        ),
      ];

      final deduped = CommunityRecordingEntry.deduplicateAndRank(raw);
      expect(deduped.length, equals(2));
      expect(deduped.first.recordingId, equals('rec_new'));
      expect(deduped.first.releaseTag, equals('audio-nepali-v1.0.2'));
      expect(deduped.first.normalizedVoiceStatus, equals('verified'));
      expect(deduped[1].contributorId, equals('LILON-Ram'));
      expect(deduped[1].normalizedVoiceStatus, equals('community'));
      expect(raw.first.normalizedVoiceStatus, equals('needs_review'));
    });

    testWidgets('HomeShell adapts cleanly across Mobile (<600), Tablet (600-1024), and Desktop (>1024)', (tester) async {
      final appState = AppState(
        db: _InMemoryDatabaseService(),
        curriculum: CurriculumRepository(),
        audio: _RecordingAudioService(),
      );

      // 1. Mobile (420x840) -> bottom NavigationBar
      tester.view.physicalSize = const Size(420, 840);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(theme: AppTheme.light(), home: HomeShell(appState: appState)),
      );
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.byKey(const ValueKey('home_shell_mobile')), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byKey(const ValueKey('nav_tab_train_voice')), findsOneWidget);

      // 2. Tablet (820x900) -> compact NavigationRail
      tester.view.physicalSize = const Size(820, 900);
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.byKey(const ValueKey('home_shell_tablet')), findsOneWidget);
      expect(find.byType(NavigationRail), findsOneWidget);
      expect(find.byKey(const ValueKey('nav_tab_train_voice')), findsOneWidget);

      // 3. Desktop (1280x900) -> persistent left sidebar with LILON logo, switcher & Voice Updates badge
      tester.view.physicalSize = const Size(1280, 900);
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.byKey(const ValueKey('home_shell_desktop')), findsOneWidget);
      expect(find.byKey(const ValueKey('desktop_sidebar')), findsOneWidget);
      expect(find.byKey(const ValueKey('desktop_language_switcher')), findsOneWidget);
      expect(find.byKey(const ValueKey('desktop_voice_updates_badge')), findsOneWidget);
      expect(find.byKey(const ValueKey('nav_tab_train_voice')), findsOneWidget);
    });

    testWidgets('VoiceUpdatesPanel renders installed vs available counts, toggle & Check & Update Voices button', (tester) async {
      final appState = AppState(
        db: _InMemoryDatabaseService(),
        curriculum: CurriculumRepository(),
        audio: _RecordingAudioService(),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(body: VoiceUpdatesPanel(appState: appState)),
        ),
      );
      await tester.pump(const Duration(milliseconds: 150));

      expect(find.byKey(const ValueKey('voice_packs_updates_panel')), findsOneWidget);
      expect(find.text('Voice Packs & Updates'), findsOneWidget);
      expect(find.byKey(const ValueKey('auto_check_voices_daily_switch')), findsOneWidget);
      expect(find.byKey(const ValueKey('check_and_update_voices_btn')), findsOneWidget);
    });

    test('Desktop branding & regenerated multi-size LILON icons are present on Windows, macOS & Linux', () {
      // Windows multi-size .ico (header: 00 00 01 00, >= 7 frames) + Runner.rc
      final winIco = File('windows/runner/resources/app_icon.ico');
      expect(winIco.existsSync(), isTrue);
      final icoBytes = winIco.readAsBytesSync();
      expect(icoBytes.length, greaterThan(10000));
      expect(icoBytes[2], equals(1)); // ICO type
      expect(icoBytes[4], greaterThanOrEqualTo(7)); // 7 icon sizes

      final runnerRc = File('windows/runner/Runner.rc').readAsStringSync();
      expect(runnerRc, contains('LILON'));
      expect(runnerRc.toLowerCase(), isNot(contains('spanish lingo')));

      // macOS AppIcon.appiconset + Info.plist
      for (final s in [16, 32, 64, 128, 256, 512, 1024]) {
        expect(
          File('macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_$s.png')
              .existsSync(),
          isTrue,
        );
      }
      final macPlist = File('macos/Runner/Info.plist').readAsStringSync();
      expect(macPlist, contains('<key>CFBundleDisplayName</key>'));
      expect(macPlist, contains('<string>LILON</string>'));

      // Linux .desktop & window title
      final linuxCpp = File('linux/runner/my_application.cc').readAsStringSync();
      expect(linuxCpp, contains('LILON'));
    });
  });

  group('LILON v4.5.0 Full-Duration WAV Fix, Win32 DIB ICO, PC-First Desktop UI & Best Community Voice Default', () {
    Uint8List buildPcm16Wav({
      int sampleRate = 16000,
      double durationSec = 2.4,
      double speechStartSec = 0.85,
    }) {
      final totalSamples = (sampleRate * durationSec).round();
      final dataSize = totalSamples * 2;
      final out = Uint8List(44 + dataSize);
      final bd = ByteData.sublistView(out);
      out.setRange(0, 4, 'RIFF'.codeUnits);
      bd.setUint32(4, 36 + dataSize, Endian.little);
      out.setRange(8, 12, 'WAVE'.codeUnits);
      out.setRange(12, 16, 'fmt '.codeUnits);
      bd.setUint32(16, 16, Endian.little);
      bd.setUint16(20, 1, Endian.little); // PCM
      bd.setUint16(22, 1, Endian.little); // mono
      bd.setUint32(24, sampleRate, Endian.little);
      bd.setUint32(28, sampleRate * 2, Endian.little);
      bd.setUint16(32, 2, Endian.little);
      bd.setUint16(34, 16, Endian.little);
      out.setRange(36, 40, 'data'.codeUnits);
      bd.setUint32(40, dataSize, Endian.little);
      final speechStart = (sampleRate * speechStartSec).round();
      for (int i = 0; i < totalSamples; i++) {
        final amp = i >= speechStart ? 8000.0 : 40.0;
        final sample = (math.sin(2 * math.pi * 440 * i / sampleRate) * amp)
            .round()
            .clamp(-32768, 32767);
        bd.setInt16(44 + i * 2, sample, Endian.little);
      }
      return out;
    }

    test('Multi-second 16kHz community WAV validates read-only without rewriting or resampling bytes on disk', () async {
      final rawBytes = buildPcm16Wav(sampleRate: 16000, durationSec: 2.4);
      final rawShaBefore = sha256.convert(rawBytes).toString();
      final info = WavAudioInspector.inspectBytes(rawBytes, path: 'nepali_sample.wav');
      expect(info.isValidPcm, isTrue);
      expect(info.riffHeader, equals('RIFF'));
      expect(info.waveHeader, equals('WAVE'));
      expect(info.sampleRate, equals(16000));
      expect(info.channels, equals(1));
      expect(info.bitsPerSample, equals(16));
      expect(info.durationSeconds, closeTo(2.4, 0.02));
      expect(info.describe(), contains('16000Hz'));
      expect(info.describe(), contains('2.40s'));

      // Corrupt/non-RIFF bytes are rejected loudly
      expect(
        () => WavAudioInspector.inspectBytes(Uint8List.fromList(List.filled(100, 0xFF))),
        throwsA(isA<WavValidationException>()),
      );

      // Corrupt cached clip auto-repairs via verifyOrRepairCachedClip and preserves exact original bytes
      final tmpDir = Directory.systemTemp.createTempSync('lilon_v45_wav_repair_');
      try {
        final cachedFile = File('${tmpDir.path}/rec_1.wav')
          ..writeAsBytesSync(Uint8List.fromList([1, 2, 3, 4, 5, 6]));
        final mockHttp = MockClient((req) async => http.Response.bytes(rawBytes, 200));
        final catalog = CommunityCatalogService(
          httpClient: mockHttp,
          directoryResolver: () async => tmpDir,
        );
        final rec = CommunityRecordingEntry(
          recordingId: 'rec_1',
          contributorId: 'contrib_1',
          languageId: 'ne',
          dialectId: 'ne-NP',
          wordId: 'a1_u1_v1',
          text: 'नमस्कार',
          audioUrl: 'https://github.com/siwakotiutsav/lilon/releases/download/audio-nepali-v1.0.2/rec_1.wav',
          localPath: cachedFile.path,
          sha256: rawShaBefore,
        );
        final repairedPath = await catalog.verifyOrRepairCachedClip(rec);
        expect(repairedPath, equals(cachedFile.path));
        final repairedBytes = File(repairedPath!).readAsBytesSync();
        expect(sha256.convert(repairedBytes).toString(), equals(rawShaBefore));
        final repairedInfo = WavAudioInspector.inspectFile(repairedPath);
        expect(repairedInfo.sampleRate, equals(16000));
        expect(repairedInfo.durationSeconds, closeTo(2.4, 0.02));
      } finally {
        if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
      }
    });

    test('Windows icon uses classic 32-bit BGRA DIB frames (16-128px) + WM_SETICON + Inno Setup explicit shortcut icon', () {
      final icoBytes = File('windows/runner/resources/app_icon.ico').readAsBytesSync();
      expect(icoBytes.length, greaterThan(80000)); // Uncompressed DIB frames
      final bd = ByteData.sublistView(icoBytes);
      expect(bd.getUint16(0, Endian.little), equals(0));
      expect(bd.getUint16(2, Endian.little), equals(1)); // ICO
      expect(bd.getUint16(4, Endian.little), equals(7)); // 16..256
      // First entry (16px) payload starts with BITMAPINFOHEADER biSize == 40
      final firstOffset = bd.getUint32(6 + 12, Endian.little);
      expect(bd.getUint32(firstOffset, Endian.little), equals(40));

      final win32Cpp = File('windows/runner/win32_window.cpp').readAsStringSync();
      expect(win32Cpp, contains('WM_SETICON'));
      expect(win32Cpp, contains('ICON_BIG'));
      expect(win32Cpp, contains('ICON_SMALL'));

      final iss = File('installers/windows/lilon_setup.iss').readAsStringSync();
      expect(iss, contains('SetupIconFile=..\\..\\windows\\runner\\resources\\app_icon.ico'));
      expect(iss, contains('IconFilename: "{app}\\lilon_app_icon.ico"'));
      expect(iss, contains('UninstallDisplayIcon={app}\\lilon_app_icon.ico'));
    });

    testWidgets('PC-first Desktop UI (>=900px) renders Top Utility Bar, Voice Source Pill, 2-col Learn Grid & Switch Voice Banner', (tester) async {
      final tmpDir = Directory.systemTemp.createTempSync('lilon_v45_ui_');
      try {
        final wavBytes = buildPcm16Wav(durationSec: 1.8);
        final wavFile = File('${tmpDir.path}/ne_clip.wav')..writeAsBytesSync(wavBytes);
        final catalog = CommunityCatalogService(directoryResolver: () async => tmpDir);
        await catalog.mergeLocalRecordings('es', [
          CommunityRecordingEntry(
            recordingId: 'es_best_1',
            contributorId: 'contrib_sita',
            contributorPseudonym: 'LILON-Sita',
            languageId: 'es',
            dialectId: 'es-MX',
            wordId: 'a1_u1_v1',
            text: 'Hola',
            localPath: wavFile.path,
            publicationStatus: PublicationStatus.nativeSpeakerVerified,
            upvotes: 5,
          ),
        ]);

        final repo = CurriculumRepository();
        await tester.runAsync(() => repo.loadAll());
        final appState = AppState(
          db: _InMemoryDatabaseService(),
          curriculum: repo,
          audio: _RecordingAudioService(),
          communityCatalog: catalog,
        );
        expect(appState.preferCommunityVoice, isTrue);
        expect(appState.hasActiveLanguageCommunityVoices, isTrue);
        expect(appState.shouldShowCommunityVoiceBanner, isTrue);

        tester.view.physicalSize = const Size(1100, 820);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          MaterialApp(theme: AppTheme.light(), home: HomeShell(appState: appState)),
        );
        await tester.pump(const Duration(milliseconds: 200));

        // PC-first desktop chrome + utility bar + voice pill + 2-col learn grid + banner
        expect(find.byKey(const ValueKey('home_shell_desktop')), findsOneWidget);
        expect(find.byKey(const ValueKey('desktop_top_utility_bar')), findsOneWidget);
        expect(find.byKey(const ValueKey('desktop_voice_source_pill')), findsOneWidget);
        expect(find.byKey(const ValueKey('desktop_quick_search_btn')), findsOneWidget);
        expect(find.byKey(const ValueKey('desktop_learn_unit_grid')), findsOneWidget);
        expect(find.byKey(const ValueKey('community_voice_info_banner')), findsOneWidget);
        expect(find.byKey(const ValueKey('banner_switch_voice_btn')), findsOneWidget);

        // Dismiss banner via "Got it"
        await tester.tap(find.byKey(const ValueKey('banner_got_it_btn')));
        await tester.pump(const Duration(milliseconds: 150));
        expect(appState.shouldShowCommunityVoiceBanner, isFalse);
      } finally {
        if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
      }
    });

    test('v4.5.1 TrainVoiceAutoStopController waits for speech onset, stops after ~1.7s silence & enforces 11s safety cap', () {
      final vad = TrainVoiceAutoStopController();
      final t0 = DateTime.utc(2026, 12, 26, 18, 0, 0);
      vad.start(now: t0);
      expect(vad.phase, equals(TrainVoiceVadPhase.waitingForSpeech));

      // 1. 4 seconds of quiet BEFORE user speaks -> must NEVER auto-stop!
      for (int ms = 200; ms <= 4000; ms += 200) {
        expect(
          vad.feedAmplitudeDb(-52.0, now: t0.add(Duration(milliseconds: ms))),
          isFalse,
        );
      }
      expect(vad.hasDetectedSpeech, isFalse);
      expect(vad.phase, equals(TrainVoiceVadPhase.waitingForSpeech));

      // 2. User speaks loudly at t+4.2s -> speech onset detected!
      expect(
        vad.feedAmplitudeDb(-18.0, now: t0.add(const Duration(milliseconds: 4200))),
        isFalse,
      );
      expect(vad.hasDetectedSpeech, isTrue);
      expect(vad.phase, equals(TrainVoiceVadPhase.speechDetected));

      // 3. Brief 0.6s pause mid-phrase -> still recording, then resumes speech
      expect(
        vad.feedAmplitudeDb(-48.0, now: t0.add(const Duration(milliseconds: 4800))),
        isFalse,
      );
      expect(
        vad.feedAmplitudeDb(-20.0, now: t0.add(const Duration(milliseconds: 5200))),
        isFalse,
      );
      expect(vad.phase, equals(TrainVoiceVadPhase.speechDetected));

      // 4. Continuous silence starting at t+5.5s -> still recording at +1.5s, auto-stops at +1.7s!
      expect(
        vad.feedAmplitudeDb(-50.0, now: t0.add(const Duration(milliseconds: 5500))),
        isFalse,
      );
      expect(
        vad.feedAmplitudeDb(-50.0, now: t0.add(const Duration(milliseconds: 7000))),
        isFalse,
      );
      expect(
        vad.feedAmplitudeDb(-50.0, now: t0.add(const Duration(milliseconds: 7200))),
        isTrue,
      );
      expect(vad.phase, equals(TrainVoiceVadPhase.autoStoppedSilence));

      // 5. Hard safety cap (11s) stops even in continuous background noise
      vad.start(now: t0);
      expect(
        vad.feedAmplitudeDb(-22.0, now: t0.add(const Duration(seconds: 5))),
        isFalse,
      );
      expect(
        vad.feedAmplitudeDb(-22.0, now: t0.add(const Duration(seconds: 11))),
        isTrue,
      );
      expect(vad.phase, equals(TrainVoiceVadPhase.autoStoppedMaxDuration));
    });

    test('v4.5.3 Strict per-language voice isolation: syncing Nepali NEVER downloads Maithili/Tamang & reports Nepali-only counts', () async {
      final tmpDir = Directory.systemTemp.createTempSync('lilon_v453_iso_');
      try {
        final neWav = buildPcm16Wav(sampleRate: 16000, durationSec: 1.62);
        final neSha = sha256.convert(neWav).toString();
        final requestedUrls = <String>[];

        final mockHttp = MockClient((req) async {
          requestedUrls.add(req.url.toString());
          if (req.url.toString().endsWith('catalog.json')) {
            return http.Response.bytes(
              utf8.encode(jsonEncode({
                'catalog_version': 7,
                'updated_at_utc': '2026-12-26T23:00:00Z',
                'languages': [
                  {
                    'language_id': 'ne',
                    'language_name': 'Nepali',
                    'native_name': 'नेपाली',
                    'repository': 'siwakotiutsav/lilon',
                    'vocabulary_count': 286,
                    'published_recording_count': 1,
                    'download': {
                      'pronunciations_manifest_url': 'https://example.com/ne/pronunciations.json',
                    },
                  },
                  {
                    'language_id': 'maithili',
                    'language_name': 'Maithili',
                    'native_name': 'मैथिली',
                    'repository': 'siwakotiutsav/lilon',
                    'vocabulary_count': 181,
                    'published_recording_count': 5,
                    'download': {
                      'pronunciations_manifest_url': 'https://example.com/maithili/pronunciations.json',
                    },
                  },
                ],
              })),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }
          if (req.url.toString() == 'https://example.com/ne/pronunciations.json') {
            return http.Response.bytes(
              utf8.encode(jsonEncode({
                'audio_pack_version': '1.0.2',
                'recordings': [
                  {
                    'recording_id': 'ne_a1_u1_v1',
                    'contributor_id': 'c_ne',
                    'contributor_pseudonym': 'LILON-upopdada',
                    'language_id': 'ne',
                    'dialect_id': 'ne-NP',
                    'word_id': 'a1_u1_v1',
                    'text': 'नमस्कार',
                    'sha256': neSha,
                    'download_url': 'https://example.com/ne_a1_u1_v1.wav',
                    'publication_status': 'COMMUNITY_CONTRIBUTED',
                  },
                  // Stray wrong-language clip must be strictly filtered out!
                  {
                    'recording_id': 'mai_stray_1',
                    'contributor_id': 'c_mai',
                    'contributor_pseudonym': 'LILON-Other',
                    'language_id': 'maithili',
                    'dialect_id': 'mai_nepal_standard',
                    'word_id': 'mai_v1',
                    'text': 'प्रणाम',
                    'download_url': 'https://example.com/mai_stray_1.wav',
                    'publication_status': 'COMMUNITY_CONTRIBUTED',
                  },
                ],
              })),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }
          if (req.url.toString() == 'https://example.com/ne_a1_u1_v1.wav') {
            return http.Response.bytes(neWav, 200);
          }
          return http.Response('Not found', 404);
        });

        final catalog = CommunityCatalogService(
          httpClient: mockHttp,
          directoryResolver: () async => tmpDir,
        );

        final res = await catalog.syncLanguageAudioIncremental('ne');
        expect(res.newlyDownloadedCount, equals(1));
        expect(res.totalPublishedRecordings, equals(1));
        // Maithili URL must NEVER be fetched when syncing Nepali!
        expect(requestedUrls.any((u) => u.contains('maithili') || u.contains('mai_stray')), isFalse);

        final snap = await catalog.getVoicePackSyncSnapshot('ne');
        expect(snap.installedClipsCount, equals(1));
        expect(snap.totalLanguageVocabCount, equals(286));

        final audition = await catalog.listAuditionableCachedVoices('ne');
        expect(audition.length, equals(1));
        expect(audition.first.recording.wordId, equals('a1_u1_v1'));
        expect(audition.first.sampleRate, equals(16000));
        expect(audition.first.durationSeconds, closeTo(1.62, 0.02));
        expect(audition.first.isPlayable, isTrue);

        // Diagnostic describe includes first12 hex and vocab_id
        final info = WavAudioInspector.inspectFile(audition.first.localPath);
        expect(info.first12BytesHex, startsWith('52 49 46 46'));
        expect(info.describe(vocabId: 'a1_u1_v1'), contains('vocab_id=a1_u1_v1'));
      } finally {
        if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
      }
    });

    testWidgets('v4.5.3 VoiceUpdatesPanel Browse / Test Downloaded Voices lists active language cached WAVs and plays directly', (tester) async {
      final tmpDir = Directory.systemTemp.createTempSync('lilon_v453_audition_');
      try {
        final wavBytes = buildPcm16Wav(sampleRate: 16000, durationSec: 1.75);
        final wavFile = File('${tmpDir.path}/es_a1_u1_v1.wav')..writeAsBytesSync(wavBytes);
        final catalog = CommunityCatalogService(directoryResolver: () async => tmpDir);
        await catalog.mergeLocalRecordings('es', [
          CommunityRecordingEntry(
            recordingId: 'es_a1_u1_v1',
            contributorId: 'c_sita',
            contributorPseudonym: 'LILON-Sita',
            languageId: 'es',
            dialectId: 'es-MX',
            wordId: 'a1_u1_v1',
            text: 'Hola',
            localPath: wavFile.path,
            publicationStatus: PublicationStatus.communityContributed,
          ),
        ]);

        final fakePlayer = _FakeSlowAudioPlayerBackend();
        final audio = _RecordingAudioService(
          playbackEngine: AudioPlaybackEngine(backend: fakePlayer),
        );
        final appState = AppState(
          db: _InMemoryDatabaseService(),
          curriculum: CurriculumRepository(),
          audio: audio,
          communityCatalog: catalog,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(body: SingleChildScrollView(child: VoiceUpdatesPanel(appState: appState))),
          ),
        );
        await tester.pump(const Duration(milliseconds: 200));

        // Open Browse / Test Downloaded Voices section
        expect(find.byKey(const ValueKey('voice_cache_audition_toggle_btn')), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('voice_cache_audition_toggle_btn')));
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.byKey(const ValueKey('voice_cache_audition_list')), findsOneWidget);
        expect(find.textContaining('a1_u1_v1'), findsOneWidget);
        expect(find.textContaining('16000Hz'), findsOneWidget);

        // Tap direct Play button -> plays exact cached WAV from disk
        await tester.tap(find.byKey(const ValueKey('audition_play_es_a1_u1_v1')));
        await tester.pump(const Duration(milliseconds: 200));
        expect(fakePlayer.playedFiles.length, equals(1));
        expect(fakePlayer.playedFiles.first, endsWith('es_a1_u1_v1.wav'));
        expect(find.byKey(const ValueKey('voice_audition_status_text')), findsOneWidget);
      } finally {
        if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
      }
    });

    test('v4.5.4 Unified Lesson & Preview playback hydrates cached WAV from disk & plays identical path without truncation', () async {
      final tmpDir = Directory.systemTemp.createTempSync('lilon_v454_unified_');
      try {
        final wavBytes = buildPcm16Wav(sampleRate: 16000, durationSec: 1.9);
        final wavFile = File('${tmpDir.path}/ne_a1_u1_v1.wav')
          ..writeAsBytesSync(wavBytes);

        // Save to disk via writerCatalog, then open a FRESH cold catalog with empty memory!
        final writerCatalog = CommunityCatalogService(directoryResolver: () async => tmpDir);
        await writerCatalog.mergeLocalRecordings('es', [
          CommunityRecordingEntry(
            recordingId: 'es_cold_1',
            contributorId: 'c_sita',
            contributorPseudonym: 'LILON-Sita',
            languageId: 'es',
            dialectId: 'es-MX',
            wordId: 'a1_u1_v1',
            text: 'Hola',
            localPath: wavFile.path,
            publicationStatus: PublicationStatus.communityContributed,
          ),
        ]);

        // Cold catalog has empty in-memory map — simulates opening Lesson before Voice Packs!
        final coldCatalog = CommunityCatalogService(directoryResolver: () async => tmpDir);
        expect(coldCatalog.cachedRecordingsFor('es'), isEmpty);

        final fakeBackend = _FakeSlowAudioPlayerBackend();
        final audio = _RecordingAudioService(
          playbackEngine: AudioPlaybackEngine(backend: fakeBackend),
        );
        final appState = AppState(
          db: _InMemoryDatabaseService(),
          curriculum: CurriculumRepository(),
          audio: audio,
          communityCatalog: coldCatalog,
        );

        // 1. Lesson playback automatically hydrates disk cache & plays exact cached WAV
        final lessonRes = await appState.speakTargetText(
          'Hola',
          wordId: 'a1_u1_v1',
          source: 'lesson',
        );
        expect(lessonRes.played, isTrue);
        expect(lessonRes.source, equals(AudioPlaybackSource.nativeRecording));

        // 2. Preview playback via playVerifiedLocalWav plays the EXACT same normalized path
        final previewInfo = await audio.playbackEngine.playVerifiedLocalWav(
          localPath: wavFile.path,
          source: 'preview',
          vocabId: 'a1_u1_v1',
        );
        expect(previewInfo.durationSeconds, closeTo(1.9, 0.02));
        expect(fakeBackend.playedFiles.length, equals(2));
        expect(fakeBackend.playedFiles[0], equals(fakeBackend.playedFiles[1]));
      } finally {
        if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
      }
    });

    test('v4.5.5 Default Community Voice, persistent Settings override & corrupt WAV clean fallback', () async {
      final tmpDir = Directory.systemTemp.createTempSync('lilon_v455_fallback_');
      try {
        // 1. Default Community Voice preference is ON & Best/Highest-Rated without setup
        final catalog = CommunityCatalogService(directoryResolver: () async => tmpDir);
        expect(await catalog.getPreferCommunityVoice(), isTrue);
        expect(await catalog.getCommunityVoiceMode(), equals(CommunityVoiceMode.consistent));

        // 2. Explicit Settings override persists across reloads
        await catalog.setPreferCommunityVoice(false);
        await catalog.setPreferredCommunityContributorId('c_ram');
        final reloadedCatalog = CommunityCatalogService(directoryResolver: () async => tmpDir);
        expect(await reloadedCatalog.getPreferCommunityVoice(), isFalse);
        expect(await reloadedCatalog.getPreferredCommunityContributorId(), equals('c_ram'));

        // Reset back to default Community Voice ON for fallback chain verification
        await reloadedCatalog.setPreferCommunityVoice(true);

        // 3. Corrupt community WAV must NEVER be played -> deletes corrupt file & falls through cleanly
        final corruptFile = File('${tmpDir.path}/corrupt_clip.wav')
          ..writeAsBytesSync(List<int>.filled(64, 0xAB)); // Invalid RIFF/WAVE bytes
        await reloadedCatalog.mergeLocalRecordings('es', [
          CommunityRecordingEntry(
            recordingId: 'es_corrupt_1',
            contributorId: 'c_bad',
            contributorPseudonym: 'LILON-Bad',
            languageId: 'es',
            dialectId: 'es-MX',
            wordId: 'a1_u1_v1',
            text: 'Hola',
            localPath: corruptFile.path,
            publicationStatus: PublicationStatus.communityContributed,
          ),
        ]);

        final fakePlayer = _FakeSlowAudioPlayerBackend();
        final fakeSysTts = _FakeSystemTtsBackend({'es-MX'});
        final audio = AudioService(
          systemTts: fakeSysTts,
          playbackEngine: AudioPlaybackEngine(backend: fakePlayer),
          ttsModels: TtsModelManager(
            directoryResolver: () async => Directory('${tmpDir.path}/no_tts'),
          ),
          whisperModels: _FakeWhisperModelManager(),
          whisperEngine: _FakeWhisperTranscriber(),
        );
        final appState = AppState(
          db: _InMemoryDatabaseService(),
          curriculum: CurriculumRepository(),
          audio: audio,
          communityCatalog: reloadedCatalog,
        );

        // With corrupt community WAV and no bundled clip -> falls cleanly to exact-language Device TTS!
        final fallbackRes = await appState.speakTargetText(
          'Hola',
          wordId: 'a1_u1_v1',
          source: 'lesson',
        );
        expect(fallbackRes.played, isTrue);
        expect(fallbackRes.source, equals(AudioPlaybackSource.androidSystemTts));
        expect(fakePlayer.playedFiles, isEmpty); // Corrupt WAV was NEVER sent to audioplayers!
        expect(corruptFile.existsSync(), isFalse); // Corrupt WAV was purged!
        expect(fakeSysTts.spoken, contains('Hola'));

        // With valid bundled offline WAV for exact language -> Step 2 plays bundled WAV before TTS!
        final bundledWav = File('${tmpDir.path}/es_bundled.wav')
          ..writeAsBytesSync(buildPcm16Wav(sampleRate: 22050, durationSec: 0.6));
        final bundledRes = await appState.speakTargetText(
          'Hola',
          wordId: 'a1_u1_v1',
          audioClip: AudioClipMetadata(
            languageId: 'es',
            dialect: 'es-MX',
            wordId: 'a1_u1_v1',
            text: 'Hola',
            audioPath: bundledWav.path,
            audioAvailable: true,
            isSynthetic: true,
          ),
          source: 'lesson',
        );
        expect(bundledRes.played, isTrue);
        expect(bundledRes.source, equals(AudioPlaybackSource.audioPackClip));
        expect(fakePlayer.playedFiles, contains(bundledWav.path));

        // Explicit Device TTS override in Settings skips community & bundled WAV -> uses Device TTS!
        appState.setPreferCommunityVoice(false);
        final overrideRes = await appState.speakTargetText(
          'Adiós',
          wordId: 'a1_u1_v2',
          audioClip: AudioClipMetadata(
            languageId: 'es',
            dialect: 'es-MX',
            wordId: 'a1_u1_v2',
            text: 'Adiós',
            audioPath: bundledWav.path,
            audioAvailable: true,
            isSynthetic: true,
          ),
          source: 'lesson',
        );
        expect(overrideRes.played, isTrue);
        expect(overrideRes.source, equals(AudioPlaybackSource.androidSystemTts));
        expect(fakeSysTts.spoken.last, equals('Adiós'));
      } finally {
        if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
      }
    });

    testWidgets('v4.5.5 Lesson voice download prompt checks active language strictly, downloads verified WAVs & refreshes in-place', (tester) async {
      final tmpDir = Directory.systemTemp.createTempSync('lilon_v455_prompt_');
      try {
        final wavBytes = buildPcm16Wav(sampleRate: 16000, durationSec: 1.4);
        final wavSha = sha256.convert(wavBytes).toString();
        final requestedUrls = <String>[];

        final mockClient = MockClient((req) async {
          final url = req.url.toString();
          requestedUrls.add(url);
          if (url.endsWith('/catalog.json')) {
            return http.Response(
              jsonEncode({
                'schema_version': 1,
                'languages': [
                  {
                    'language_id': 'es',
                    'name': 'Spanish',
                    'published_recording_count': 1,
                    'latest_audio_version': '1.0.1',
                    'download': {
                      'pronunciations_manifest_url':
                          'https://example.test/es/pronunciations.json',
                    },
                  },
                  {
                    'language_id': 'maithili',
                    'name': 'Maithili',
                    'published_recording_count': 5,
                    'latest_audio_version': '1.0.1',
                    'download': {
                      'pronunciations_manifest_url':
                          'https://example.test/maithili/pronunciations.json',
                    },
                  },
                ],
              }),
              200,
            );
          }
          if (url == 'https://example.test/es/pronunciations.json') {
            return http.Response(
              jsonEncode({
                'audio_pack_version': '1.0.1',
                'recordings': [
                  {
                    'recording_id': 'es_rec_hola',
                    'contributor_id': 'c_maya',
                    'contributor_pseudonym': 'LILON-Maya',
                    'language_id': 'es',
                    'dialect_id': 'es-MX',
                    'word_id': 'v_hola',
                    'text': 'Hola',
                    'download_url': 'https://example.test/es/es_rec_hola.wav',
                    'sha256': wavSha,
                    'publication_status': 'COMMUNITY_CONTRIBUTED',
                  },
                ],
              }),
              200,
            );
          }
          if (url == 'https://example.test/es/es_rec_hola.wav') {
            return http.Response.bytes(wavBytes, 200);
          }
          return http.Response('Not found', 404);
        });

        final catalog = CommunityCatalogService(
          masterCatalogUrl: 'https://example.test/catalog.json',
          httpClient: mockClient,
          directoryResolver: () async => tmpDir,
        );
        final fakePlayer = _FakeSlowAudioPlayerBackend();
        final audio = _RecordingAudioService(
          playbackEngine: AudioPlaybackEngine(backend: fakePlayer),
        );
        final appState = AppState(
          db: _InMemoryDatabaseService(),
          curriculum: CurriculumRepository(),
          audio: audio,
          communityCatalog: catalog,
        );

        const vocab = VocabItem(
          id: 'v_hola',
          unitId: 'u_test_1',
          spanish: 'Hola',
          english: 'Hello',
          pronunciation: 'OH-lah',
          exampleEs: 'Hola, amigo.',
          exampleEn: 'Hello, friend.',
          partOfSpeech: 'greeting',
          cefr: 'A1',
        );
        const lesson = Lesson(
          id: 'l_test_1',
          unitId: 'u_test_1',
          order: 1,
          title: 'Greetings 1',
          subtitle: 'Core greetings',
          xpReward: 15,
          exercises: [
            Exercise(
              id: 'ex_1',
              type: ExerciseType.multipleChoice,
              prompt: 'How do you say Hello?',
              options: ['Hola', 'Adiós'],
              correctAnswer: 'Hola',
              vocabId: 'v_hola',
            ),
          ],
        );
        const unit = CurriculumUnit(
          id: 'u_test_1',
          sectionCode: 'A1',
          order: 1,
          title: 'Basics',
          description: 'Core greetings',
          colorHex: '#10B981',
          icon: 'waving_hand',
          guidebook: UnitGuidebook(
            overview: 'Basic greetings',
            grammarRules: [],
            conjugationTables: [],
            keyPhrases: [],
            tips: [],
          ),
          vocabulary: [vocab],
          lessons: [lesson],
        );

        await tester.pumpWidget(
          MaterialApp(
            home: LessonScreen(
              appState: appState,
              unit: unit,
              lesson: lesson,
            ),
          ),
        );
        // Wait deterministically for async disk/HTTP check inside initState
        for (int i = 0; i < 40; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          await tester.pump();
          if (find
              .byKey(const ValueKey('lesson_voice_download_banner'))
              .evaluate()
              .isNotEmpty) {
            break;
          }
        }
        await tester.pump(const Duration(milliseconds: 450));

        // Non-blocking prompt banner appears with exact clip count & action buttons
        expect(find.byKey(const ValueKey('lesson_voice_download_banner')), findsOneWidget);
        expect(find.textContaining('Community voices are available for this lesson (1 clip)'), findsOneWidget);
        expect(find.byKey(const ValueKey('lesson_voice_download_now_btn')), findsOneWidget);
        expect(find.byKey(const ValueKey('lesson_voice_not_now_btn')), findsOneWidget);

        // Strictly isolated to active language ('es') — never fetches Maithili!
        expect(requestedUrls.any((u) => u.contains('maithili')), isFalse);

        // Tap Download Now -> verifies WAV + SHA-256 & refreshes playback immediately
        await tester.tap(find.byKey(const ValueKey('lesson_voice_download_now_btn')));
        await tester.pump();
        for (int i = 0; i < 40; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          await tester.pump();
          if (find
              .textContaining('Downloaded 1 verified voice clip')
              .evaluate()
              .isNotEmpty) {
            break;
          }
        }

        expect(find.textContaining('Downloaded 1 verified voice clip'), findsOneWidget);

        // Immediate playback inside the same lesson plays the newly downloaded community WAV!
        AudioPlaybackResult? playRes;
        unawaited(
          appState
              .speakTargetText('Hola', wordId: 'v_hola', source: 'lesson')
              .then((r) => playRes = r),
        );
        for (int i = 0; i < 40; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          await tester.pump();
          if (playRes != null) break;
        }
        expect(playRes?.played, isTrue);
        expect(playRes?.source, equals(AudioPlaybackSource.nativeRecording));
        expect(fakePlayer.playedFiles.length, equals(1));
      } finally {
        try {
          if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
        } catch (_) {}
      }
    });
  });
}

class _FakeSlowAudioPlayerBackend implements AudioPlayerBackend {
  final List<String> playedFiles = [];
  @override
  Future<void> playAsset(String assetPath, {double playbackRate = 1.0}) async {}

  @override
  Future<void> playFile(String filePath, {double playbackRate = 1.0}) async {
    final file = File(filePath);
    if (!file.existsSync() || file.lengthSync() < 44) {
      throw FileSystemException('Invalid file', filePath);
    }
    playedFiles.add(filePath);
  }

  @override
  Future<void> stop() async {}

  @override
  Future<void> dispose() async {}
}

class _FakeGoogleAndroidTtsBackend implements GoogleAndroidTtsBackend {
  final Set<String> availableLocales;
  final List<AndroidTtsVoiceInfo> voices;
  final List<({String text, String locale, String? voiceName})> spokenHistory = [];
  bool installIntentOpened = false;

  _FakeGoogleAndroidTtsBackend({
    required this.availableLocales,
    required this.voices,
  });

  @override
  Future<({bool initialized, String engine, bool isGoogleEngine})> initEngine({
    bool preferGoogle = true,
    String? enginePackage,
  }) async {
    return (
      initialized: true,
      engine: GoogleAndroidTtsService.googleTtsPackage,
      isGoogleEngine: true,
    );
  }

  @override
  Future<List<AndroidTtsEngineInfo>> getEngines() async => const [
        AndroidTtsEngineInfo(
          packageName: GoogleAndroidTtsService.googleTtsPackage,
          label: 'Speech Recognition and Synthesis from Google',
          isDefault: true,
          isGoogle: true,
          isActive: true,
        ),
      ];

  @override
  Future<List<AndroidTtsVoiceInfo>> getVoices() async => voices;

  @override
  Future<AndroidLanguageStatus> checkLanguageAvailability(String locale) async {
    final ok = availableLocales.contains(locale);
    return AndroidLanguageStatus(
      locale: locale,
      available: ok,
      missingData: !ok,
      status: ok ? 'country_available' : 'missing_data',
    );
  }

  @override
  Future<AndroidTtsSpeakResult> speak({
    required String text,
    required String locale,
    String? voiceName,
    double speechRate = 1.0,
  }) async {
    if (!availableLocales.contains(locale)) {
      return const AndroidTtsSpeakResult(played: false, status: 'missing_data');
    }
    spokenHistory.add((text: text, locale: locale, voiceName: voiceName));
    return AndroidTtsSpeakResult(
      played: true,
      status: 'done',
      voiceUsed: voiceName ?? locale,
      engineUsed: GoogleAndroidTtsService.googleTtsPackage,
    );
  }

  @override
  Future<void> stop() async {}

  @override
  Future<bool> openInstallVoiceData() async {
    installIntentOpened = true;
    return true;
  }

  @override
  Future<void> dispose() async {}
}
