// Racha, XP diario, cofre diario, retos y protectores: port puro de la PWA.
//
// DOMINIO PURO: sin imports de Flutter, sin E/S. Recibe el progreso
// actual y devuelve el progreso nuevo (nunca muta el que recibe).
// La persistencia la hace `ProgressCubit` (un solo `update()` por
// mutación, con `checkBadges` encima).
//
// Fuentes (tuki-speak, main 6c96a03c):
// - `addXP` ENVUELTO (`src/main.js:1744-1760`, reasigna al `addXP`
//   base de `main.js:571-577`): racha, `bestStreak`, protectores
//   (consumo `d-1` al saltar días, +1 cada 7 días seguidos, máx. 2)
//   y `days[hoy].xp`. El `addXP` de `finish_lesson.dart` es el base
//   SIN protectores (divergencia declarada, ver abajo).
// - `streakNow` ENVUELTO (`src/main.js:1742`): racha visible; si el
//   último día quedó a más de 1 día, los protectores la sostienen
//   en pantalla SIN consumirlos (el consumo ocurre en `addXP`).
// - Canje de protector (`src/main.js:1838-1839`): −100 XP → +1
//   protector, máx. 2 (el botón se deshabilita si `freezes >= 2`
//   o `xp < 100`).
// - Cofre diario (`src/main.js:2830-2843` + `src/ui.js:4435-4440`):
//   reclamable si `today.xp >= goal` (defecto 20), 1 vez/día
//   (`chests.dailyClaimed = dayKey`): +15 XP (vía `addXP`) / +45 🪙.
// - Retos diarios (`src/main.js:2845-2861` + `src/ui.js:4441-4478`):
//   q1 3 intentos de voz, q2 meta diaria, q3 ≥60 s o ≥15 XP;
//   +10 XP c/u (vía `addXP`); monedas q1 +20, q2 +30, q3 +20.
//   La clave guardada es `dayKey_q1|q2|q3` (`S.quests`).
//
// Nota (I-F2-06, Q1, resuelta por el coordinador): `finishLesson`
// (`lib/features/lesson/domain/finish_lesson.dart`) ya usa este
// `applyAddXp` (antes aplicaba una copia local del `addXP` base sin
// protectores ni +1 cada 7 días). Todas las vías de XP pasan por
// este helper.

import 'dart:math' as math;

import 'package:tukispeak/features/progress/domain/date_utils.dart';
import 'package:tukispeak/features/progress/domain/user_progress.dart';

/// Máximo de protectores de racha (`main.js:1751,1838`).
const int maxStreakFreezes = 2;

/// Cada cuántos días seguidos se gana un protector (`main.js:1751`).
const int freezeStreakDays = 7;

/// Coste del canje de un protector (`main.js:1838`).
const int freezeCostXp = 100;

/// Meta diaria por defecto (`DEFAULT_SETTINGS.goal`, `src/state.js:15`).
const int dailyGoalDefault = 20;

/// Recompensa del cofre diario (`main.js:2836-2837`).
const int dailyChestXp = 15;

/// Monedas del cofre diario (`main.js:2836`).
const int dailyChestCoins = 45;

/// XP por reto diario cumplido (`main.js:2857`).
const int questXp = 10;

/// Monedas por reto (`main.js:2855`: q2 +30, q1/q3 +20).
const Map<String, int> questCoins = <String, int>{'q1': 20, 'q2': 30, 'q3': 20};

/// Ids de retos diarios (`src/ui.js:4441-4478`).
const List<String> questIds = <String>['q1', 'q2', 'q3'];

int _asInt(dynamic value, [int fallback = 0]) {
  return (value as num?)?.toInt() ?? fallback;
}

/// Resultado de `applyAddXp`.
class AddXpOutcome {
  const AddXpOutcome({
    required this.progress,
    required this.streakUp,
    required this.freezesUsed,
    required this.freezeEarned,
  });

  /// Progreso actualizado.
  final UserProgress progress;

  /// La racha cambió de día (`lastDay != hoy` antes de sumar,
  /// `main.js:571-577`): la PWA lo usa para el aviso «RACHA
  /// AUMENTADA» en la victoria (`main.js:798`).
  final bool streakUp;

  /// Protectores consumidos al cubrir el salto de días
  /// (`main.js:1748-1749`).
  final int freezesUsed;

  /// Se ganó un protector por 7 días seguidos (`main.js:1751`).
  final bool freezeEarned;
}

/// Port del `addXP` envuelto (`src/main.js:1744-1760`).
///
/// - Si `lastDay` no es hoy: hueco `d = dayDiff(lastDay, hoy)` (99 si
///   nunca hubo actividad). `d == 1` → racha +1; `d > 1` y `d - 1`
///   protectores disponibles → se consumen `d - 1` y racha +1; en
///   otro caso racha = 1. `lastDay = hoy`, `streakUp = true`.
/// - Si la racha nueva es múltiplo de 7 y hay menos de 2
///   protectores: +1 protector.
/// - `bestStreak = max(bestStreak, streak)`; `xp += n`;
///   `days[hoy].xp += n` (el registro del día se crea con
///   `{xp: 0, n: 0, sum: 0}` si no existe, `src/state.js:66`).
AddXpOutcome applyAddXp(
  UserProgress progress,
  int amount, {
  required int nowMs,
}) {
  final today = dayKeyFromMs(nowMs);
  var streak = progress.streak;
  var freezes = progress.freezes;
  var lastDay = progress.lastDay;
  var streakUp = false;
  var freezesUsed = 0;
  var freezeEarned = false;

  if (lastDay != today) {
    final gap = lastDay == null ? 99 : dayDiffDays(lastDay, today);
    if (gap == 1) {
      streak += 1;
    } else if (gap > 1 && gap < 99 && gap - 1 <= freezes) {
      freezesUsed = gap - 1;
      freezes -= freezesUsed;
      streak += 1;
    } else {
      streak = 1;
    }
    lastDay = today;
    streakUp = true;
    if (streak > 0 &&
        streak % freezeStreakDays == 0 &&
        freezes < maxStreakFreezes) {
      freezes += 1;
      freezeEarned = true;
    }
  }

  final bestStreak = math.max(progress.bestStreak, streak);

  final days = Map<String, dynamic>.from(progress.days);
  final dayRec = days[today] is Map
      ? Map<String, dynamic>.from(days[today] as Map)
      : <String, dynamic>{'xp': 0, 'n': 0, 'sum': 0};
  dayRec['xp'] = _asInt(dayRec['xp']) + amount;
  days[today] = dayRec;

  return AddXpOutcome(
    progress: progress.copyWith(
      xp: progress.xp + amount,
      streak: streak,
      bestStreak: bestStreak,
      freezes: freezes,
      lastDay: lastDay,
      days: days,
    ),
    streakUp: streakUp,
    freezesUsed: freezesUsed,
    freezeEarned: freezeEarned,
  );
}

/// Racha visible (`streakNow` envuelto, `src/main.js:1742`).
///
/// 0 si nunca hubo actividad. Si el último día con actividad quedó
/// a 1 día o menos, la racha guardada; si quedó más lejos, la racha
/// guardada SOLO si los protectores cubren el hueco (`d - 1 <=
/// freezes`); si no, 0. No consume protectores ni toca el estado:
/// el consumo ocurre en [applyAddXp].
int currentStreak(UserProgress progress, {required int nowMs}) {
  final lastDay = progress.lastDay;
  if (lastDay == null) return 0;
  final gap = dayDiffDays(lastDay, dayKeyFromMs(nowMs));
  if (gap <= 1) return progress.streak;
  return gap - 1 <= progress.freezes ? progress.streak : 0;
}

/// Meta diaria de XP (`S.settings.goal`, defecto 20;
/// `src/ui.js:4430`, `src/state.js:15`).
int dailyGoalOf(UserProgress progress) {
  return _asInt(progress.settings['goal'], dailyGoalDefault);
}

/// Registro del día [dayKey] (`{xp, n, sum, sec?}`) o ceros si no
/// existe (`src/state.js:66`).
Map<String, dynamic> dayRecord(UserProgress progress, String dayKey) {
  final rec = progress.days[dayKey];
  if (rec is Map) return Map<String, dynamic>.from(rec);
  return <String, dynamic>{'xp': 0, 'n': 0, 'sum': 0};
}

/// ¿Se puede reclamar el cofre hoy? (`src/ui.js:4432-4433`):
/// `today.xp >= goal` y `chests.dailyClaimed != hoy`.
bool canClaimDailyChest(UserProgress progress, {required int nowMs}) {
  final today = dayKeyFromMs(nowMs);
  final claimed = progress.chests['dailyClaimed'];
  if (claimed == today) return false;
  return _asInt(dayRecord(progress, today)['xp']) >= dailyGoalOf(progress);
}

/// Resultado de reclamar una recompensa (cofre o reto).
class RewardOutcome {
  const RewardOutcome({
    required this.progress,
    required this.xp,
    required this.coins,
  });

  /// Progreso actualizado (XP vía `addXP`, monedas vía `addCoins`).
  final UserProgress progress;

  /// XP ganado.
  final int xp;

  /// Monedas ganadas.
  final int coins;
}

/// Reclama el cofre diario (`src/main.js:2830-2843`).
///
/// `chests.dailyClaimed = hoy`, +45 🪙 (`addCoins`,
/// `src/ui.js:248`: nunca bajo 0) y +15 XP vía [applyAddXp].
/// Devuelve `null` si hoy no se puede reclamar (meta sin cumplir
/// o ya reclamado).
RewardOutcome? claimDailyChest(UserProgress progress, {required int nowMs}) {
  if (!canClaimDailyChest(progress, nowMs: nowMs)) return null;
  final today = dayKeyFromMs(nowMs);
  final outcome = applyAddXp(progress, dailyChestXp, nowMs: nowMs);
  final chests = Map<String, dynamic>.from(outcome.progress.chests);
  chests['dailyClaimed'] = today;
  return RewardOutcome(
    progress: outcome.progress.copyWith(
      coins: math.max(0, outcome.progress.coins + dailyChestCoins),
      chests: chests,
    ),
    xp: dailyChestXp,
    coins: dailyChestCoins,
  );
}

/// ¿Está cumplido el reto [questId] hoy, sin reclamar?
/// (`src/ui.js:4435-4437`):
/// - q1: 3 intentos de voz hoy (`today.n >= 3`).
/// - q2: meta diaria cumplida (`today.xp >= goal`).
/// - q3: ≥60 s de práctica hoy o ≥15 XP hoy
///   (`today.sec >= 60 || today.xp >= 15`).
bool isQuestComplete(
  UserProgress progress,
  String questId, {
  required int nowMs,
}) {
  if (!questIds.contains(questId)) {
    throw ArgumentError.value(questId, 'questId', 'Debe ser q1, q2 o q3.');
  }
  final today = dayRecord(progress, dayKeyFromMs(nowMs));
  return switch (questId) {
    'q1' => _asInt(today['n']) >= 3,
    'q2' => _asInt(today['xp']) >= dailyGoalOf(progress),
    'q3' => _asInt(today['sec']) >= 60 || _asInt(today['xp']) >= 15,
    _ => false,
  };
}

/// ¿Ya se reclamó el reto [questId] hoy? (`S.quests[dayKey_q]`,
/// `src/main.js:2851`).
bool isQuestClaimed(
  UserProgress progress,
  String questId, {
  required int nowMs,
}) {
  final key = '${dayKeyFromMs(nowMs)}_$questId';
  return progress.quests[key] != null;
}

/// Reclama el reto [questId] (`src/main.js:2845-2861`).
///
/// Marca `quests[dayKey_q] = 1`, +10 XP vía [applyAddXp] y monedas
/// (+20 q1/q3, +30 q2). Devuelve `null` si el reto no está cumplido
/// o ya se reclamó hoy; lanza [ArgumentError] si el id no es
/// q1/q2/q3.
RewardOutcome? claimQuest(
  UserProgress progress,
  String questId, {
  required int nowMs,
}) {
  if (!isQuestComplete(progress, questId, nowMs: nowMs)) return null;
  if (isQuestClaimed(progress, questId, nowMs: nowMs)) return null;
  final coins = questCoins[questId]!;
  final outcome = applyAddXp(progress, questXp, nowMs: nowMs);
  final quests = Map<String, dynamic>.from(outcome.progress.quests);
  quests['${dayKeyFromMs(nowMs)}_$questId'] = 1;
  return RewardOutcome(
    progress: outcome.progress.copyWith(
      coins: math.max(0, outcome.progress.coins + coins),
      quests: quests,
    ),
    xp: questXp,
    coins: coins,
  );
}

/// ¿Se puede canjear un protector? (`src/main.js:1838-1839`): menos
/// de 2 protectores y al menos 100 XP (el botón de la PWA se
/// deshabilita en caso contrario).
bool canRedeemFreeze(UserProgress progress) {
  return progress.freezes < maxStreakFreezes && progress.xp >= freezeCostXp;
}

/// Canjea un protector de racha (`src/main.js:1838-1839`): −100 XP
/// y +1 protector. NO pasa por `addXP` (no toca racha ni días).
/// Devuelve `null` si no se puede canjear ([canRedeemFreeze]).
UserProgress? redeemFreeze(UserProgress progress) {
  if (!canRedeemFreeze(progress)) return null;
  return progress.copyWith(
    xp: progress.xp - freezeCostXp,
    freezes: progress.freezes + 1,
  );
}
