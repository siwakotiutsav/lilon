import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spanish_lingo_offline/models/curriculum_models.dart';
import 'package:spanish_lingo_offline/models/user_progress_models.dart';
import 'package:spanish_lingo_offline/theme/app_theme.dart';
import 'package:spanish_lingo_offline/utils/answer_checker.dart';
import 'package:spanish_lingo_offline/widgets/mascot_widget.dart';
import 'package:spanish_lingo_offline/widgets/tactile_button.dart';

void main() {
  group('Offline A1–C1 Curriculum Validation', () {
    test('all 5 CEFR JSON files parse with 25+ units and all 7 exercise types', () {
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

  group('Core Widgets', () {
    testWidgets('TactileButton and MascotWidget render in light & dark themes',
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
                const MascotWidget(mood: MascotMood.celebrating),
                TactileButton(
                  onPressed: () => tapped = true,
                  child: const Text('START'),
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.text('START'), findsOneWidget);
      await tester.tap(find.text('START'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(tapped, isTrue);
    });
  });
}
