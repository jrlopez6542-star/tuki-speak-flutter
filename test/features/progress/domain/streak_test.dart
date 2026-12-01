// F2-T16 (racha y protectores) y F2-T18 (cofre diario y retos).
//
// Fuentes (tuki-speak, main 6c96a03c):
// - `addXP` envuelto (`src/main.js:1744-1760`), `streakNow` envuelto
//   (`main.js:1742`), canje (`main.js:1838-1839`), meta diaria 20 XP
//   (`src/state.js:15-16`).
// - Cofre (`main.js:2830-2843`, `src/ui.js:4435-4440`) y retos
//   (`main.js:2845-2861`, `src/ui.js:4441-4478`).

import 'package:flutter_test/flutter_test.dart';
import 'package:tukispeak/features/progress/domain/date_utils.dart';
import 'package:tukispeak/features/progress/domain/streak.dart';
import 'package:tukispeak/features/progress/domain/user_progress.dart';

/// Mediodía local (evita bordes de medianoche/DST en `dayDiff`).
int dayMs(int year, int month, int day) =>
    DateTime(year, month, day, 12).millisecondsSinceEpoch;

String keyOf(int year, int month, int day) =>
    dayKeyFromMs(dayMs(year, month, day));

UserProgress base({
  int xp = 0,
  int coins = 50,
  int streak = 0,
  int bestStreak = 0,
  int freezes = 0,
  String? lastDay,
  Map<String, dynamic> days = const <String, dynamic>{},
  Map<String, dynamic> chests = const <String, dynamic>{'dailyClaimed': null},
  Map<String, dynamic> quests = const <String, dynamic>{},
  Map<String, dynamic> settings = defaultProgressSettings,
}) {
  return UserProgress(
    xp: xp,
    coins: coins,
    streak: streak,
    bestStreak: bestStreak,
    freezes: freezes,
    lastDay: lastDay,
    days: days,
    chests: chests,
    quests: quests,
    settings: settings,
  );
}

void main() {
  group('F2-T16 — racha y protectores (addXP envuelto)', () {
    test('primera actividad: racha 1, bestStreak 1, days[hoy].xp += n', () {
      final now = dayMs(2026, 11, 20);
      final outcome = applyAddXp(base(), 10, nowMs: now);
      expect(outcome.streakUp, isTrue);
      expect(outcome.progress.streak, 1);
      expect(outcome.progress.bestStreak, 1);
      expect(outcome.progress.lastDay, keyOf(2026, 11, 20));
      expect(outcome.progress.xp, 10);
      expect(outcome.progress.days[keyOf(2026, 11, 20)]['xp'], 10);
      expect(outcome.freezesUsed, 0);
      expect(outcome.freezeEarned, isFalse);
    });

    test('misma fecha: la racha no sube, streakUp false', () {
      final now = dayMs(2026, 11, 20);
      final progress = base(
        streak: 3,
        bestStreak: 3,
        lastDay: keyOf(2026, 11, 20),
        days: {
          keyOf(2026, 11, 20): {'xp': 10, 'n': 0, 'sum': 0},
        },
      );
      final outcome = applyAddXp(progress, 5, nowMs: now);
      expect(outcome.streakUp, isFalse);
      expect(outcome.progress.streak, 3);
      expect(outcome.progress.days[keyOf(2026, 11, 20)]['xp'], 15);
    });

    test('día consecutivo: racha +1', () {
      final now = dayMs(2026, 11, 21);
      final outcome = applyAddXp(
        base(streak: 2, bestStreak: 2, lastDay: keyOf(2026, 11, 20)),
        5,
        nowMs: now,
      );
      expect(outcome.progress.streak, 3);
      expect(outcome.progress.bestStreak, 3);
    });

    test(
      'hueco de 1 día (d=2) con 1 protector: consume 1 y la racha sigue',
      () {
        final now = dayMs(2026, 11, 22);
        final outcome = applyAddXp(
          base(
            streak: 4,
            bestStreak: 4,
            freezes: 1,
            lastDay: keyOf(2026, 11, 20),
          ),
          5,
          nowMs: now,
        );
        expect(outcome.progress.streak, 5);
        expect(outcome.progress.freezes, 0);
        expect(outcome.freezesUsed, 1);
      },
    );

    test('hueco de 1 día (d=2) sin protectores: racha a 1', () {
      final now = dayMs(2026, 11, 22);
      final outcome = applyAddXp(
        base(streak: 4, lastDay: keyOf(2026, 11, 20)),
        5,
        nowMs: now,
      );
      expect(outcome.progress.streak, 1);
      expect(outcome.progress.freezes, 0);
    });

    test('hueco de 2 días (d=3) con 1 protector: no alcanza, racha a 1', () {
      final now = dayMs(2026, 11, 23);
      final outcome = applyAddXp(
        base(streak: 4, freezes: 1, lastDay: keyOf(2026, 11, 20)),
        5,
        nowMs: now,
      );
      expect(outcome.progress.streak, 1);
      expect(outcome.progress.freezes, 1);
      expect(outcome.freezesUsed, 0);
    });

    test(
      'hueco de 2 días (d=3) con 2 protectores: consume 2 y la racha sigue',
      () {
        final now = dayMs(2026, 11, 23);
        final outcome = applyAddXp(
          base(streak: 4, freezes: 2, lastDay: keyOf(2026, 11, 20)),
          5,
          nowMs: now,
        );
        expect(outcome.progress.streak, 5);
        expect(outcome.progress.freezes, 0);
        expect(outcome.freezesUsed, 2);
      },
    );

    test('racha 7: +1 protector (máx. 2)', () {
      final now = dayMs(2026, 11, 21);
      final outcome = applyAddXp(
        base(streak: 6, bestStreak: 6, lastDay: keyOf(2026, 11, 20)),
        5,
        nowMs: now,
      );
      expect(outcome.progress.streak, 7);
      expect(outcome.progress.freezes, 1);
      expect(outcome.freezeEarned, isTrue);
    });

    test('racha 7 con 2 protectores: no se gana otro', () {
      final now = dayMs(2026, 11, 21);
      final outcome = applyAddXp(
        base(streak: 6, freezes: 2, lastDay: keyOf(2026, 11, 20)),
        5,
        nowMs: now,
      );
      expect(outcome.progress.freezes, 2);
      expect(outcome.freezeEarned, isFalse);
    });

    test('currentStreak: sin lastDay → 0; ayer → racha guardada', () {
      expect(currentStreak(base(), nowMs: dayMs(2026, 11, 20)), 0);
      expect(
        currentStreak(
          base(streak: 3, lastDay: keyOf(2026, 11, 19)),
          nowMs: dayMs(2026, 11, 20),
        ),
        3,
      );
    });

    test('currentStreak: hueco cubierto por protectores se muestra, '
        'sin consumirlos', () {
      final progress = base(
        streak: 5,
        freezes: 2,
        lastDay: keyOf(2026, 11, 18),
      );
      expect(currentStreak(progress, nowMs: dayMs(2026, 11, 20)), 5);
      expect(progress.freezes, 2);
      final uncovered = base(
        streak: 5,
        freezes: 1,
        lastDay: keyOf(2026, 11, 17),
      );
      expect(currentStreak(uncovered, nowMs: dayMs(2026, 11, 20)), 0);
    });

    test('canje: −100 XP → +1 protector; sin 100 XP o con 2, no', () {
      final redeemed = redeemFreeze(base(xp: 150, freezes: 0));
      expect(redeemed, isNotNull);
      expect(redeemed!.xp, 50);
      expect(redeemed.freezes, 1);
      expect(canRedeemFreeze(base(xp: 150, freezes: 0)), isTrue);
      expect(redeemFreeze(base(xp: 99, freezes: 0)), isNull);
      expect(canRedeemFreeze(base(xp: 99, freezes: 0)), isFalse);
      expect(redeemFreeze(base(xp: 500, freezes: 2)), isNull);
      expect(canRedeemFreeze(base(xp: 500, freezes: 2)), isFalse);
    });

    test('meta diaria: 20 por defecto; respeta settings.goal', () {
      expect(dailyGoalOf(base()), 20);
      expect(
        dailyGoalOf(
          base(
            settings: <String, dynamic>{...defaultProgressSettings, 'goal': 30},
          ),
        ),
        30,
      );
    });
  });

  group('F2-T18 — cofre diario', () {
    test('sin meta (19 XP) no se puede reclamar; con 20 sí', () {
      final now = dayMs(2026, 11, 20);
      final today = keyOf(2026, 11, 20);
      final under = base(
        days: {
          today: {'xp': 19, 'n': 0, 'sum': 0},
        },
      );
      expect(canClaimDailyChest(under, nowMs: now), isFalse);
      expect(claimDailyChest(under, nowMs: now), isNull);
      final ready = base(
        days: {
          today: {'xp': 20, 'n': 0, 'sum': 0},
        },
      );
      expect(canClaimDailyChest(ready, nowMs: now), isTrue);
    });

    test('reclamar: +15 XP / +45 🪙, dailyClaimed = hoy, 1 vez/día', () {
      final now = dayMs(2026, 11, 20);
      final today = keyOf(2026, 11, 20);
      final ready = base(
        xp: 20,
        coins: 50,
        days: {
          today: {'xp': 20, 'n': 0, 'sum': 0},
        },
      );
      final outcome = claimDailyChest(ready, nowMs: now);
      expect(outcome, isNotNull);
      expect(outcome!.xp, 15);
      expect(outcome.coins, 45);
      expect(outcome.progress.xp, 35);
      expect(outcome.progress.coins, 95);
      expect(outcome.progress.chests['dailyClaimed'], today);
      expect(outcome.progress.days[today]['xp'], 35);
      expect(canClaimDailyChest(outcome.progress, nowMs: now), isFalse);
      expect(claimDailyChest(outcome.progress, nowMs: now), isNull);
    });

    test('reclamar con lastDay nulo arranca la racha (vía addXP)', () {
      final now = dayMs(2026, 11, 20);
      final today = keyOf(2026, 11, 20);
      final ready = base(
        days: {
          today: {'xp': 20, 'n': 0, 'sum': 0},
        },
      );
      final outcome = claimDailyChest(ready, nowMs: now)!;
      expect(outcome.progress.streak, 1);
      expect(outcome.progress.lastDay, today);
    });
  });

  group('F2-T18 — retos diarios', () {
    test('q1: 3 intentos de voz; q2: meta diaria; q3: ≥60 s o ≥15 XP', () {
      final now = dayMs(2026, 11, 20);
      final today = keyOf(2026, 11, 20);
      final two = base(
        days: {
          today: {'xp': 0, 'n': 2, 'sum': 0, 'sec': 0},
        },
      );
      expect(isQuestComplete(two, 'q1', nowMs: now), isFalse);
      final three = base(
        days: {
          today: {'xp': 0, 'n': 3, 'sum': 0, 'sec': 0},
        },
      );
      expect(isQuestComplete(three, 'q1', nowMs: now), isTrue);
      expect(isQuestComplete(three, 'q2', nowMs: now), isFalse);
      expect(isQuestComplete(three, 'q3', nowMs: now), isFalse);
      final goal = base(
        days: {
          today: {'xp': 20, 'n': 0, 'sum': 0, 'sec': 0},
        },
      );
      expect(isQuestComplete(goal, 'q2', nowMs: now), isTrue);
      expect(isQuestComplete(goal, 'q3', nowMs: now), isTrue);
      final minute = base(
        days: {
          today: {'xp': 0, 'n': 0, 'sum': 0, 'sec': 60},
        },
      );
      expect(isQuestComplete(minute, 'q3', nowMs: now), isTrue);
      final fifteen = base(
        days: {
          today: {'xp': 15, 'n': 0, 'sum': 0, 'sec': 0},
        },
      );
      expect(isQuestComplete(fifteen, 'q3', nowMs: now), isTrue);
    });

    test('reclamar q1: +10 XP / +20 🪙, marca dayKey_q1, 1 vez/día', () {
      final now = dayMs(2026, 11, 20);
      final today = keyOf(2026, 11, 20);
      final ready = base(
        xp: 5,
        coins: 50,
        days: {
          today: {'xp': 5, 'n': 3, 'sum': 0, 'sec': 0},
        },
      );
      final outcome = claimQuest(ready, 'q1', nowMs: now);
      expect(outcome, isNotNull);
      expect(outcome!.xp, 10);
      expect(outcome.coins, 20);
      expect(outcome.progress.xp, 15);
      expect(outcome.progress.coins, 70);
      expect(outcome.progress.quests['${today}_q1'], 1);
      expect(isQuestClaimed(outcome.progress, 'q1', nowMs: now), isTrue);
      expect(claimQuest(outcome.progress, 'q1', nowMs: now), isNull);
    });

    test('reclamar q2 da +30 🪙 (q1/q3 dan +20)', () {
      final now = dayMs(2026, 11, 20);
      final today = keyOf(2026, 11, 20);
      final ready = base(
        coins: 50,
        days: {
          today: {'xp': 20, 'n': 0, 'sum': 0, 'sec': 0},
        },
      );
      expect(claimQuest(ready, 'q2', nowMs: now)!.coins, 30);
    });

    test('reto sin cumplir no se reclama; id inválido lanza', () {
      final now = dayMs(2026, 11, 20);
      final today = keyOf(2026, 11, 20);
      final progress = base(
        days: {
          today: {'xp': 0, 'n': 0, 'sum': 0, 'sec': 0},
        },
      );
      expect(claimQuest(progress, 'q1', nowMs: now), isNull);
      expect(
        () => isQuestComplete(progress, 'q9', nowMs: now),
        throwsArgumentError,
      );
    });
  });
}
