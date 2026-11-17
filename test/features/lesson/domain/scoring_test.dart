// F0-T12: cálculo XP/monedas (port de `finishLesson`, `src/main.js:743,
// 756, 764-772`).
//
// - Lección: 10 XP (+5 perfecta, +5 pron >= 85), 15 monedas (+10 perfecta).
// - Práctica: 5 XP + min(5, nº ejercicios de voz), 10 monedas.
// - Unidad completada (primera vez): +25 XP, +50 monedas.

import 'package:flutter_test/flutter_test.dart';
import 'package:tukispeak/features/lesson/domain/scoring.dart';

void main() {
  group('scoreLesson', () {
    test('lección perfecta sin voz: 15 XP, 25 monedas', () {
      final score = scoreLesson(perfect: true);
      expect(score.xp, 15);
      expect(score.coins, 25);
    });

    test('lección perfecta con pron 90: 20 XP, 25 monedas', () {
      final score = scoreLesson(perfect: true, pronScore: 90);
      expect(score.xp, 20);
      expect(score.coins, 25);
    });

    test('lección con errores y pron 80: 10 XP, 15 monedas', () {
      final score = scoreLesson(perfect: false, pronScore: 80);
      expect(score.xp, 10);
      expect(score.coins, 15);
    });

    test('pron exactamente 85 da el bonus; 84 no', () {
      expect(scoreLesson(perfect: false, pronScore: 85).xp, 15);
      expect(scoreLesson(perfect: false, pronScore: 84).xp, 10);
    });

    test('sin ejercicios de voz (pron null) no hay bonus de pron', () {
      expect(scoreLesson(perfect: false).xp, 10);
    });

    test('pron 88 (oro) no suma más que pron 85: el oro es solo insignia', () {
      expect(scoreLesson(perfect: false, pronScore: 88).xp, 15);
      expect(scoreLesson(perfect: false, pronScore: 100).xp, 15);
    });

    test('unidad completada: +25 XP y +50 monedas', () {
      final score = scoreLesson(
        perfect: true,
        pronScore: 90,
        unitCompleted: true,
      );
      expect(score.xp, 45);
      expect(score.coins, 75);
    });
  });

  group('scorePractice', () {
    test('práctica con 3 ejercicios de voz: 8 XP, 10 monedas', () {
      final score = scorePractice(voiceExerciseCount: 3);
      expect(score.xp, 8);
      expect(score.coins, 10);
    });

    test('práctica sin voz: 5 XP', () {
      expect(scorePractice(voiceExerciseCount: 0).xp, 5);
    });

    test('práctica con 9 ejercicios de voz: tope en 10 XP', () {
      expect(scorePractice(voiceExerciseCount: 9).xp, 10);
      expect(scorePractice(voiceExerciseCount: 5).xp, 10);
    });
  });

  group('isPerfectLesson', () {
    test('modo lección y 0 errores → perfecta', () {
      expect(isPerfectLesson(mode: 'lesson', mistakes: 0), isTrue);
    });

    test('modo práctica y 0 errores → NO perfecta', () {
      expect(isPerfectLesson(mode: 'practice', mistakes: 0), isFalse);
    });

    test('modo lección con 1 error → NO perfecta', () {
      expect(isPerfectLesson(mode: 'lesson', mistakes: 1), isFalse);
    });
  });

  test('buildLessonResult integra modo, errores y pron', () {
    final result = buildLessonResult(
      lessonId: 'novice-greetings',
      mode: 'lesson',
      mistakes: 0,
      pronScore: 90,
    );
    expect(result.lessonId, 'novice-greetings');
    expect(result.xp, 20);
    expect(result.coins, 25);
    expect(result.perfect, isTrue);
    expect(result.pronScore, 90);
    expect(result.errors, 0);

    final practice = buildLessonResult(
      lessonId: 'practice',
      mode: 'practice',
      mistakes: 0,
      voiceExerciseCount: 2,
    );
    expect(practice.xp, 7);
    expect(practice.coins, 10);
    expect(practice.perfect, isFalse);
  });
}
