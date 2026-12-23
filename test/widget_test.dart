import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:spanish_lingo_offline/models/curriculum_models.dart';
import 'package:spanish_lingo_offline/models/user_progress_models.dart';
import 'package:spanish_lingo_offline/screens/lesson_screen.dart';
import 'package:spanish_lingo_offline/services/audio_service.dart';
import 'package:spanish_lingo_offline/services/curriculum_repository.dart';
import 'package:spanish_lingo_offline/services/database_service.dart';
import 'package:spanish_lingo_offline/state/app_state.dart';
import 'package:spanish_lingo_offline/theme/app_theme.dart';
import 'package:spanish_lingo_offline/utils/answer_checker.dart';
import 'package:spanish_lingo_offline/utils/lesson_vocab_helper.dart';
import 'package:spanish_lingo_offline/widgets/mascot_avatar.dart';
import 'package:spanish_lingo_offline/widgets/tactile_button.dart';

class _SilentAudioService extends AudioService {
  @override
  Future<void> speak(String text, {bool slow = false}) async {}

  @override
  Future<void> stopSpeaking() async {}
}

void main() {
  group('Offline A1–C1 Curriculum & Learn-First Vocab Validation', () {
    test('all 5 CEFR JSON files parse with 25+ units, 7 types, and teach cards', () {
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
        final decoded = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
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
            for (final card in teachCards) {
              expect(card.vocab.spanish, isNotEmpty);
              expect(card.vocab.english, isNotEmpty);
            }

            expect(lesson.exercises.length, greaterThanOrEqualTo(6));
            for (final ex in lesson.exercises) {
              seenTypes.add(ex.type);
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
  });

  group('AnswerChecker & SRS Algorithm', () {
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
    });
  });

  group('MascotAvatar & 2-Phase Learn-First Lesson Flow', () {
    testWidgets('MascotAvatar renders all 4 emotional states and TactileButton works',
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

    testWidgets('LessonScreen teaches words first, supports Skip to Quiz and Vocab Peek',
        (tester) async {
      final raw = File('assets/curriculum/section_a1.json').readAsStringSync();
      final section = CefrSection.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      final unit = section.units.first;
      final lesson = unit.lessons.first;

      final appState = AppState(
        db: DatabaseService(),
        curriculum: CurriculumRepository(),
        audio: _SilentAudioService(),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: LessonScreen(
            appState: appState,
            unit: unit,
            lesson: lesson,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));

      // Phase 1: Learn New Words cards appear BEFORE quiz!
      expect(find.textContaining('LEARN NEW WORDS'), findsOneWidget);
      expect(find.text('Listen 1.0x'), findsOneWidget);
      expect(find.text('Slow 0.65x'), findsOneWidget);
      expect(find.text('GOT IT → NEXT'), findsOneWidget);
      expect(find.text('Skip to Quiz'), findsOneWidget);

      // Advance one teaching card
      await tester.tap(find.text('GOT IT → NEXT'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.textContaining('2/5'), findsOneWidget);

      // Skip straight to Phase 2: Quiz
      await tester.tap(find.text('Skip to Quiz'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // Now in Phase 2 Quiz with Vocab Cards book icon in top bar
      expect(find.text('CHECK'), findsOneWidget);
      expect(find.byIcon(Icons.menu_book_rounded), findsOneWidget);

      // Peek back at Vocab Cards without losing quiz progress
      await tester.tap(find.byIcon(Icons.menu_book_rounded));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Lesson Vocab Cards'), findsOneWidget);
    });
  });
}
