// Cableado de gamificación en ProgressCubit + repaso vía addXP.
//
// - F2-T16/T18: cofre, retos y canje en el Cubit (una sola escritura
//   por acción, con `checkBadges` encima).
// - F2-T17/T19: completar lección desbloquea insignias (`first`,
//   `unit` por trofeo) en la misma escritura.
// - F2-T47: el +5 XP del repaso pasa por `addXP` (`days[hoy]` +
//   racha), no solo por `xp`.
//
// Fuentes (tuki-speak, main 6c96a03c): `checkBadges`
// (`src/main.js:1736-1740`), `finishLesson` (`main.js:737-772`),
// fin de repaso (`main.js:1634`).

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:tukispeak/features/lesson/domain/finish_lesson.dart';
import 'package:tukispeak/features/progress/domain/date_utils.dart';
import 'package:tukispeak/features/progress/domain/user_progress.dart';
import 'package:tukispeak/features/progress/presentation/progress_cubit.dart';
import 'package:tukispeak/features/progress/presentation/review_cubit.dart';

int dayMs(int year, int month, int day) =>
    DateTime(year, month, day, 12).millisecondsSinceEpoch;

String keyOf(int year, int month, int day) =>
    dayKeyFromMs(dayMs(year, month, day));

Map<String, dynamic> card({
  int due = 0,
  String en = 'hello',
  String es = 'hola',
}) {
  return <String, dynamic>{
    'en': en,
    'es': es,
    'kind': 'palabra',
    'lesson': 'novice-greetings',
    'ef': 2.5,
    'int': 0,
    'reps': 0,
    'due': due,
    'lapses': 0,
    'added': 0,
  };
}

void main() {
  group('F2-T17/T19 — completar lección desbloquea insignias', () {
    test('3ª lección de u0: trofeo + insignias first y unit en un solo '
        'update', () async {
      final now = dayMs(2026, 11, 20);
      final cubit = ProgressCubit(
        initial: UserProgress(
          done: <String, dynamic>{
            'novice-greetings': {'times': 1, 'best': 0, 'last': 0},
            'novice-courtesy': {'times': 1, 'best': 0, 'last': 0},
          },
        ),
      );
      final outcome = await cubit.completeLesson(
        LessonCompletion(
          lessonId: 'novice-survival',
          unitId: 'u0',
          unitLessonIds: const [
            'novice-greetings',
            'novice-courtesy',
            'novice-survival',
          ],
          nowMs: now,
        ),
      );
      expect(outcome.unitCompleted, isTrue);
      expect(cubit.state.unitsDone['u0'], now);
      expect(cubit.state.badges['first'], now);
      expect(cubit.state.badges['unit'], now);
    });

    test('updateWithBadges devuelve los ids nuevos y no repite', () async {
      final now = dayMs(2026, 11, 20);
      final cubit = ProgressCubit(initial: UserProgress(reviewed: 50));
      final fresh = await cubit.updateWithBadges(cubit.state, nowMs: now);
      expect(fresh, ['cards50']);
      expect(cubit.state.badges['cards50'], now);
      final again = await cubit.updateWithBadges(cubit.state, nowMs: now);
      expect(again, isEmpty);
    });
  });

  group('F2-T16/T18 — cofre, retos y canje en el Cubit', () {
    test(
      'claimDailyChest: +15 XP / +45 🪙 y dailyClaimed; 2ª vez null',
      () async {
        final now = dayMs(2026, 11, 20);
        final today = keyOf(2026, 11, 20);
        final cubit = ProgressCubit(
          initial: UserProgress(
            xp: 20,
            coins: 50,
            days: {
              today: {'xp': 20, 'n': 0, 'sum': 0},
            },
          ),
        );
        final outcome = await cubit.claimDailyChest(nowMs: now);
        expect(outcome, isNotNull);
        expect(cubit.state.xp, 35);
        expect(cubit.state.coins, 95);
        expect(cubit.state.chests['dailyClaimed'], today);
        expect(await cubit.claimDailyChest(nowMs: now), isNull);
        expect(cubit.state.xp, 35);
      },
    );

    test('claimDailyChest sin meta no reclama ni desbloquea goal', () async {
      final now = dayMs(2026, 11, 20);
      final today = keyOf(2026, 11, 20);
      final cubit = ProgressCubit(
        initial: UserProgress(
          days: {
            today: {'xp': 19, 'n': 0, 'sum': 0},
          },
        ),
      );
      expect(await cubit.claimDailyChest(nowMs: now), isNull);
      expect(cubit.state.badges, isEmpty);
    });

    test('claimQuest q1: +10 XP / +20 🪙; q2 desbloquea goal', () async {
      final now = dayMs(2026, 11, 20);
      final today = keyOf(2026, 11, 20);
      final cubit = ProgressCubit(
        initial: UserProgress(
          days: {
            today: {'xp': 20, 'n': 3, 'sum': 0, 'sec': 0},
          },
        ),
      );
      final q1 = await cubit.claimQuest('q1', nowMs: now);
      expect(q1, isNotNull);
      expect(cubit.state.xp, 10);
      expect(cubit.state.coins, 70);
      expect(cubit.state.quests['${today}_q1'], 1);
      final q2 = await cubit.claimQuest('q2', nowMs: now);
      expect(q2, isNotNull);
      expect(q2!.coins, 30);
      // La meta diaria (20 XP) ya estaba cumplida: insignia goal.
      expect(cubit.state.badges['goal'], now);
      expect(await cubit.claimQuest('q1', nowMs: now), isNull);
    });

    test('redeemFreeze: −100 XP → +1; sin 100 XP no canjea', () async {
      final poor = ProgressCubit(initial: UserProgress(xp: 99));
      expect(await poor.redeemFreeze(), isFalse);
      expect(poor.state.xp, 99);
      final rich = ProgressCubit(initial: UserProgress(xp: 150));
      expect(await rich.redeemFreeze(), isTrue);
      expect(rich.state.xp, 50);
      expect(rich.state.freezes, 1);
    });

    test('addXp: racha + days[hoy] en un solo update', () async {
      final now = dayMs(2026, 11, 21);
      final cubit = ProgressCubit(
        initial: UserProgress(
          streak: 2,
          bestStreak: 2,
          lastDay: keyOf(2026, 11, 20),
        ),
      );
      final outcome = await cubit.addXp(10, nowMs: now);
      expect(outcome.streakUp, isTrue);
      expect(cubit.state.streak, 3);
      expect(cubit.state.xp, 10);
      expect(cubit.state.days[keyOf(2026, 11, 21)]['xp'], 10);
    });
  });

  group('F2-T47 — repaso: +5 XP vía addXP (días + racha)', () {
    test('al terminar la sesión: xp +5, days[hoy].xp 5, racha 1', () async {
      final now = dayMs(2026, 11, 20);
      final progress = ProgressCubit(
        initial: UserProgress(
          deck: <String, dynamic>{'w:a': card(due: 0, en: 'a')},
          xp: 10,
        ),
      );
      final review = ReviewCubit(
        progressCubit: progress,
        nowMs: () => now,
        random: Random(7),
      );
      await review.answer(5);
      expect(review.state.status, ReviewStatus.finished);
      expect(review.state.xpEarned, 5);
      expect(progress.state.xp, 15);
      expect(progress.state.reviewed, 1);
      expect(progress.state.days[keyOf(2026, 11, 20)]['xp'], 5);
      expect(progress.state.streak, 1);
      expect(progress.state.lastDay, keyOf(2026, 11, 20));
    });

    test('responder 50 tarjetas desbloquea cards50 por el camino', () async {
      final now = dayMs(2026, 11, 20);
      final progress = ProgressCubit(
        initial: UserProgress(
          deck: <String, dynamic>{'w:a': card(due: 0, en: 'a')},
          reviewed: 49,
        ),
      );
      final review = ReviewCubit(
        progressCubit: progress,
        nowMs: () => now,
        random: Random(7),
      );
      await review.answer(5);
      expect(progress.state.reviewed, 50);
      expect(progress.state.badges['cards50'], now);
    });
  });
}
