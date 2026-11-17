// Puntuación de lecciones: XP y monedas.
//
// Port EXACTO de `finishLesson` (`src/main.js:737-760`, tuki-speak,
// main 6c96a03c), limitado a las fórmulas puras de XP/monedas. Todas las
// funciones son puras: reciben los valores ya calculados y devuelven el
// puntaje, sin tocar ningún estado.
//
// Fórmulas (con su línea fuente):
// - Lección (`main.js:743`): `10 + 5 si perfecta + 5 si pron >= 85`.
// - Lección, monedas (`main.js:756`): `15 + 10 si perfecta`.
// - Práctica (`main.js:743`): `5 + min(5, nº de ejercicios de voz)`.
// - Práctica, monedas (`main.js:756`): `10`.
// - Unidad completada (`main.js:764-772`): `+25 XP` y `+50 monedas`
//   (trofeo, solo la primera vez que se completa la unidad).
//
// Exclusiones documentadas (efectos de `finishLesson` que NO son
// puntuación y que por tanto no se portan aquí):
// - `isGoldPron` (`pron >= 88`, línea 741): solo dispara una insignia
//   visual; no suma XP ni monedas.
// - Marcar `done[lessonId]` (`{times, best, last}`), alimentar el mazo
//   con `addToDeck`, `S.sessions++`, `todayRec().sec += secs` y la
//   actualización de racha vía `addXP` (líneas 746-755): mutaciones de
//   estado, responsabilidad del `ProgressCubit` (F1).
// - Práctica: recuperar 1 vida si `hearts < MAX_HEARTS` (líneas 752-753):
//   mutación de estado, no puntuación.
// - Envoltorios de modo: `_finish25` (`main.js:2417-2418`) desvía el modo
//   `'tc'` a `tcFinish()` y `_finish27` (`main.js:2504`) desvía el modo
//   `'pd'` a `pdFinish()`; `_finish26` (`main.js:2430`) solo detiene la
//   voz. Este port es del `finishLesson` BASE (modos `'lesson'` y
//   práctica); TC y PD tienen su propia puntuación (`TC_XP = 10`, `5` con
//   pista, `src/ui.js:1635,1933`) y no se incluyen.
//
// El umbral de voz 75 (`S.settings.threshold`, `src/state.js:16`) NO
// interviene en estas fórmulas: solo decide si un ejercicio de voz se
// considera superado (`src/lessons.js:629`).

import 'dart:math' as math;

import 'lesson_result.dart';

/// XP base por terminar una lección (`main.js:743`).
const int lessonBaseXp = 10;

/// XP extra por lección perfecta (`main.js:743`).
const int lessonPerfectXpBonus = 5;

/// XP extra por pronunciación >= [pronXpThreshold] (`main.js:743`).
const int lessonPronXpBonus = 5;

/// Umbral de pronunciación para el +5 XP (`main.js:743`).
const int pronXpThreshold = 85;

/// Umbral de «pronunciación de oro» (`main.js:741`): SOLO insignia
/// visual, no suma puntos. Se expone para no confundirlo con [pronXpThreshold].
const int goldPronThreshold = 88;

/// Monedas base por terminar una lección (`main.js:756`).
const int lessonBaseCoins = 15;

/// Monedas extra por lección perfecta (`main.js:756`).
const int lessonPerfectCoinsBonus = 10;

/// XP base por terminar una práctica (`main.js:743`).
const int practiceBaseXp = 5;

/// Tope del extra de voz en práctica (`main.js:743`).
const int practiceVoiceXpCap = 5;

/// Monedas por terminar una práctica (`main.js:756`).
const int practiceCoins = 10;

/// XP extra por completar una unidad (`main.js:764-772`).
const int unitCompletionXpBonus = 25;

/// Monedas extra por completar una unidad — trofeo (`main.js:764-772`).
const int unitCompletionCoinsBonus = 50;

/// ¿Lección perfecta? `isPerfect = L.mode === 'lesson' && L.mistakes === 0`
/// (`src/main.js:740`). `mode` es `'lesson'` o `'practice'`; `mistakes`
/// son los errores de oído. La voz nunca afecta a la perfección
/// (`src/lessons.js:629`: la voz nunca quita vidas ni suma errores).
bool isPerfectLesson({required String mode, required int mistakes}) {
  return mode == 'lesson' && mistakes == 0;
}

/// Puntaje de una lección (`mode == 'lesson'`).
///
/// - `xp = 10 + (perfecta ? 5 : 0) + (pronScore >= 85 ? 5 : 0)`
///   (`main.js:743`).
/// - `coins = 15 + (perfecta ? 10 : 0)` (`main.js:756`).
/// - Si [unitCompleted] (primera vez que se completan todas las lecciones
///   de la unidad), `+25 XP` y `+50 monedas` (`main.js:764-772`).
/// - `pronScore == null` (sin ejercicios de voz) no da el bonus de
///   pronunciación (`pron !== null && pron >= 85`, línea 743).
({int xp, int coins}) scoreLesson({
  required bool perfect,
  int? pronScore,
  bool unitCompleted = false,
}) {
  var xp = lessonBaseXp + (perfect ? lessonPerfectXpBonus : 0);
  if (pronScore != null && pronScore >= pronXpThreshold) {
    xp += lessonPronXpBonus;
  }
  var coins = lessonBaseCoins + (perfect ? lessonPerfectCoinsBonus : 0);
  if (unitCompleted) {
    xp += unitCompletionXpBonus;
    coins += unitCompletionCoinsBonus;
  }
  return (xp: xp, coins: coins);
}

/// Puntaje de una práctica.
///
/// - `xp = 5 + min(5, voiceExerciseCount)` (`main.js:743`), donde
///   `voiceExerciseCount` es `L.speak.length`: el NÚMERO de ejercicios de
///   voz de la sesión, no un puntaje.
/// - `coins = 10` (`main.js:756`).
({int xp, int coins}) scorePractice({required int voiceExerciseCount}) {
  return (
    xp: practiceBaseXp + math.min(practiceVoiceXpCap, voiceExerciseCount),
    coins: practiceCoins,
  );
}

/// Construye el [LessonResult] de una lección terminada a partir de los
/// valores de la sesión. `mode` es `'lesson'` o `'practice'`.
LessonResult buildLessonResult({
  required String lessonId,
  required String mode,
  required int mistakes,
  int? pronScore,
  int voiceExerciseCount = 0,
  bool unitCompleted = false,
}) {
  final perfect = isPerfectLesson(mode: mode, mistakes: mistakes);
  final score = mode == 'lesson'
      ? scoreLesson(
          perfect: perfect,
          pronScore: pronScore,
          unitCompleted: unitCompleted,
        )
      : scorePractice(voiceExerciseCount: voiceExerciseCount);
  return LessonResult(
    lessonId: lessonId,
    xp: score.xp,
    coins: score.coins,
    perfect: perfect,
    pronScore: pronScore,
    errors: mistakes,
  );
}
