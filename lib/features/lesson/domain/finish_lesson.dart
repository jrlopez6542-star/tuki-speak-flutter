// Finalización de lección: port puro de `finishLesson` (I-F1-07).
//
// DOMINIO PURO: sin imports de Flutter, sin micrófono, sin plataforma,
// sin persistencia, sin E/S. Recibe el progreso actual y el resultado
// de la sesión y devuelve el progreso nuevo + el resumen de lo ganado.
// La persistencia la hace `ProgressCubit.completeLesson` (un solo
// `update()`); el `LessonBloc` la llama al emitir `LessonComplete`.
//
// Port de `finishLesson` (`src/main.js:737-772`, tuki-speak, main
// 6c96a03c), con los registros que en la PWA ocurren DURANTE la lección
// (`recordSpeech` en `src/lessons.js:660`, `recordEar` en
// `src/lessons.js:253`) aplicados aquí al final, sobre los datos que la
// sesión acumuló: el estado final es el mismo, solo cambia el momento
// (en la PWA se escriben al completar cada ejercicio; aquí, al
// terminar la lección, porque la sesión `L` no persiste parcial).
//
// Efectos (campo → efecto), con su línea fuente:
// - `done[id]`: `{times: +1, best: max(best, pron||0), last: ahora}`
//   (`main.js:746-748`). Se preservan otras claves del registro (p. ej.
//   `placed` de la prueba de nivel).
// - `deck`: `addToDeck` (`src/state.js:78-79`, `src/ui.js:236-244`):
//   solo se crean las tarjetas que NO existen; las existentes no se
//   tocan. Tarjeta nueva: `{en, es, kind, lesson, ef: 2.5, int: 0,
//   reps: 0, due: ahora, lapses: 0, added: ahora}` (en/es recortados a
//   400 caracteres; claves `__proto__`/`prototype`/`constructor`
//   rechazadas, como en la PWA).
// - `sessions`: `+1` (`main.js:749`).
// - `days[hoy]`: `sec += segundos` (`main.js:749`); `xp` del día y
//   racha vía `addXP` (`main.js:571-577`); `n`/`sum` por voz vía
//   `recordSpeech` (`src/state.js:62-67`).
// - `xp` / `coins`: `scoring.dart` (F0): lección `10 + 5 perfecta +
//   5 si pron >= 85`; monedas `15 + 10 perfecta` (`main.js:743, 756`).
// - `streak` / `lastDay` / `bestStreak`: vía `addXP`: si `lastDay` no
//   es hoy, racha `+1` si ayer hubo actividad, si no a `1`
//   (`main.js:571-577`).
// - `spoken`: `+1` por cada ejercicio de voz intentado (uno por
//   `recordSpeech`, `src/state.js:62-67`).
// - `snd` / `wd`: `recordSpeech`: por sonido `{t, s: pct}` (cap 40,
//   se quedan los últimos 40); por palabra `{n, sum, last, t, disp}`
//   (`src/state.js:62-67`). La clave de palabra es `normText(tok)`
//   (port ya existente en `score_speech.dart`); se saltan claves
//   vacías o de menos de 2 caracteres, como en la PWA.
// - `ear`: `recordEar` (`src/state.js:68`): `{r, w}` acumulados por
//   sonido (aquí, por lección: la PWA registra con `ex.l.id`).
// - `unitsDone`: trofeo `+25 XP` / `+50 monedas` solo la primera vez
//   que se completan TODAS las lecciones de la unidad
//   (`main.js:764-772`). En F1 sigue vacío: u0 tiene 3 lecciones y
//   solo `novice-greetings` es jugable, así que la condición nunca se
//   cumple (verificado en tests). El trofeo se implementa genérico
//   (con `unitId` + `unitLessonIds`) para no bifurcar F1/F2.
// - `hearts` / `heartTs`: se preservan como vienen. Las reglas de
//   vidas ya las aplicó el motor DURANTE la lección (fallo de oído
//   `-1`, regeneración al entrar); `finishLesson` NO las re-aplica
//   (`main.js:737-772` no toca vidas en modo lección; la recuperación
//   por práctica es de modo práctica, que no existe en F1).
// - `isGoldPron` (`pron >= 88`, `main.js:741`): SOLO insignia visual,
//   no suma XP ni monedas. Se expone en el resultado para la pantalla
//   de victoria (los textos los pone I-F1-06, no este archivo).
//
// Lo que NO hace (PLAN-001 §E.2, §E.5):
// - NO ejecuta ninguna fusión nube↔local: el port de `mergeStates`
//   queda intacto y sin llamar (su ejecución real es F2).
// - NO aplica repetición espaciada: en una lección normal la PWA
//   nunca actualiza tarjetas (`src/lessons.js:660`: `sm2` solo corre
//   si `ex.cardKey` existe, y `buildLesson` jamás lo asigna). El mazo
//   solo crece con `addToDeck`.
// - NO toca campos fuera del MVP (`tc`, `pd`, `summaries`, …): se
//   preservan opacos vía `unknownFields` (el `copyWith` de
//   `UserProgress` los arrastra intactos).
// - Modo `'practice'`: NO portado en F1 (no hay modo práctica;
//   PLAN-001 §A.2). Un `mode` distinto de `'lesson'` lanza
//   [ArgumentError] en vez de devolver un resultado silenciosamente
//   incorrecto.

import 'dart:math' as math;

import 'package:tukispeak/core/audio/score_speech.dart';
import 'package:tukispeak/features/lesson/domain/scoring.dart';
import 'package:tukispeak/features/progress/domain/user_progress.dart';

/// Claves prohibidas como claves de objeto (`BAD_KEYS`,
/// `src/state.js:14`): `addToDeck` las rechaza.
const Set<String> _badDeckKeys = <String>{
  '__proto__',
  'prototype',
  'constructor',
};

/// `dayKey` (`src/utils.js`, `dayKey(d)`): `YYYY-MM-DD` en hora local.
String dayKeyFor(DateTime date) {
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '${date.year}-$month-$day';
}

/// `dayKey` del instante [nowMs] (ms desde epoch).
String dayKeyFromMs(int nowMs) {
  return dayKeyFor(DateTime.fromMillisecondsSinceEpoch(nowMs));
}

/// `dayDiff(a, b)` (`src/utils.js`): días entre dos claves `YYYY-MM-DD`,
/// con el truco del mediodía local de la PWA
/// (`new Date(x + 'T12:00')`, redondeado).
int dayDiffDays(String a, String b) {
  DateTime noon(String key) {
    final parts = key.split('-');
    return DateTime(
      int.parse(parts[0]),
      int.parse(parts[1]),
      int.parse(parts[2]),
      12,
    );
  }

  final diffMinutes = noon(b).difference(noon(a)).inMinutes;
  return (diffMinutes / 1440).round();
}

/// Media de pronunciación (`pron`, `src/main.js:738`): promedio de los
/// ejercicios de voz intentados (redondeado); `null` si ninguno (todos
/// saltados o sin voz). Los saltados NO entran: no están en [scores].
int? pronAverage(List<int> scores) {
  if (scores.isEmpty) return null;
  final sum = scores.reduce((a, b) => a + b);
  return (sum / scores.length).round();
}

/// Un ítem para el mazo (`lessonItems`, `src/ui.js:236-244`).
///
/// `key` es `w:<palabra>` o `s:<frase>`; `kind` es `'palabra'` o
/// `'frase'`; `lesson` es el slug de la lección que lo aportó.
class DeckItem {
  const DeckItem({
    required this.key,
    required this.en,
    required this.es,
    required this.kind,
    required this.lesson,
  });

  final String key;
  final String en;
  final String es;
  final String kind;
  final String lesson;
}

/// Ítems de tarjetas de una lección (`lessonItems`, `src/ui.js:236-244`).
///
/// - Diálogo (`type == 'dialog'`): solo las líneas de B (`s:<frase>`).
/// - Fonética/vocabulario: `ex` → `w:<palabra>` ×n, `sents` →
///   `s:<frase>` ×n (en `novice-greetings`: 6 + 3 = 9).
/// `lessonJson` es el mapa de la lección (como lo devuelve
/// `Lesson.toJson()`); [lessonId] es su slug.
List<DeckItem> lessonDeckItems(
  Map<String, dynamic> lessonJson,
  String lessonId,
) {
  final out = <DeckItem>[];
  if (lessonJson['type'] == 'dialog') {
    final lines = lessonJson['lines'];
    if (lines is List) {
      for (final line in lines) {
        if (line is List && line.length >= 3 && line[0] == 'B') {
          final en = line[1].toString();
          out.add(
            DeckItem(
              key: 's:$en',
              en: en,
              es: line[2].toString(),
              kind: 'frase',
              lesson: lessonId,
            ),
          );
        }
      }
    }
    return out;
  }
  final ex = lessonJson['ex'];
  if (ex is List) {
    for (final pair in ex) {
      if (pair is List && pair.isNotEmpty) {
        final en = pair[0].toString();
        out.add(
          DeckItem(
            key: 'w:$en',
            en: en,
            es: pair.length > 1 ? pair[1].toString() : '',
            kind: 'palabra',
            lesson: lessonId,
          ),
        );
      }
    }
  }
  final sents = lessonJson['sents'];
  if (sents is List) {
    for (final pair in sents) {
      if (pair is List && pair.isNotEmpty) {
        final en = pair[0].toString();
        out.add(
          DeckItem(
            key: 's:$en',
            en: en,
            es: pair.length > 1 ? pair[1].toString() : '',
            kind: 'frase',
            lesson: lessonId,
          ),
        );
      }
    }
  }
  return out;
}

/// Un ejercicio de voz completado (con su mejor intento).
///
/// `pct` es el mejor puntaje 0–100 del ejercicio; `words` son los
/// puntajes por palabra de ESE mejor intento (como los devuelve
/// `scoreSpeech`: `WordScore.token` + `score` 0..1). Un intento sin
/// palabras (`words` vacío) actualiza `snd`/`spoken`/`days` pero no
/// `wd`: la PWA solo alimenta `wd` con `result.words`.
class VoiceAttempt {
  const VoiceAttempt({required this.pct, this.words = const <WordScore>[]});

  /// Mejor puntaje 0–100 del ejercicio.
  final int pct;

  /// Puntaje por palabra del mejor intento (puede ser vacío).
  final List<WordScore> words;
}

/// Todo lo que `finishLesson` necesita de la sesión terminada.
///
/// Es el «`L` + `S`» mínimo del port: lo que el `LessonBloc` acumuló
/// durante la lección (sesión) + el instante de finalización. La
/// página de victoria NO construye esto: lo construye el Bloc al
/// emitir `LessonComplete` (es el único sitio con la sesión completa).
class LessonCompletion {
  const LessonCompletion({
    required this.lessonId,
    this.mode = 'lesson',
    this.mistakes = 0,
    this.seconds = 0,
    this.voiceAttempts = const <VoiceAttempt>[],
    this.earOk = 0,
    this.earN = 0,
    this.deckItems = const <DeckItem>[],
    this.unitId,
    this.unitLessonIds = const <String>[],
    required this.nowMs,
  });

  /// Slug de la lección (`L.l.id`).
  final String lessonId;

  /// `'lesson'` (único modo de F1).
  final String mode;

  /// Errores de oído (`L.mistakes`; la voz nunca suma aquí).
  final int mistakes;

  /// Segundos de la lección (`Math.round((ahora - L.start) / 1000)`).
  final int seconds;

  /// Ejercicios de voz intentados, con su mejor intento cada uno
  /// (`L.speak` + palabras). Los saltados NO están (no cuentan en la
  /// media, no suman `spoken`, no tocan `snd`/`wd`).
  final List<VoiceAttempt> voiceAttempts;

  /// Aciertos / intentos de oído (`L.earOk` / `L.earN`, con reintentos).
  final int earOk;
  final int earN;

  /// Ítems para el mazo (`lessonItems(L.l)`).
  final List<DeckItem> deckItems;

  /// Unidad de la lección (`L.l.unit.id`), o `null` si no se conoce.
  /// Sin unidad no hay trofeo (en F1 siempre hay unidad, pero la
  /// condición de «todas hechas» nunca se cumple).
  final String? unitId;

  /// Slugs de TODAS las lecciones de la unidad, en orden.
  final List<String> unitLessonIds;

  /// Instante de finalización (ms desde epoch; `Date.now()`).
  final int nowMs;
}

/// Resultado de aplicar `finishLesson`: el progreso nuevo + lo ganado
/// (para la pantalla de victoria; los textos los pone I-F1-06).
class LessonFinishOutcome {
  const LessonFinishOutcome({
    required this.progress,
    required this.xp,
    required this.coins,
    required this.pronScore,
    required this.perfect,
    required this.isGoldPron,
    required this.streakUp,
    required this.unitCompleted,
    required this.firstTime,
  });

  /// Progreso actualizado (lo que se persiste).
  final UserProgress progress;

  /// XP ganado en total (lección + trofeo de unidad, si lo hay).
  final int xp;

  /// Monedas ganadas en total (lección + trofeo, si lo hay).
  final int coins;

  /// Pronunciación media 0–100, o `null` si no hubo voz intentada.
  final int? pronScore;

  /// Lección perfecta (modo lección y 0 errores de oído).
  final bool perfect;

  /// `pron >= 88`: SOLO insignia visual, no suma puntos.
  final bool isGoldPron;

  /// La racha subió en esta finalización (`addXP`).
  final bool streakUp;

  /// Se completó la unidad (trofeo aplicado).
  final bool unitCompleted;

  /// Primera vez que se completa esta lección (mazo alimentado).
  final bool firstTime;
}

String _truncate(String value) {
  return value.length > 400 ? value.substring(0, 400) : value;
}

int _asInt(dynamic value, [int fallback = 0]) {
  return (value as num?)?.toInt() ?? fallback;
}

num _asNum(dynamic value, [num fallback = 0]) {
  return (value as num?) ?? fallback;
}

/// Port de `finishLesson` (`src/main.js:737-772`) + `addXP`
/// (`src/main.js:571-577`) + `recordSpeech` / `recordEar`
/// (`src/state.js:62-68`) + `addToDeck` (`src/state.js:78-79`).
///
/// Puro: no muta [progress] (copia cada mapa que toca) ni toca E/S.
/// Devuelve el progreso nuevo y el resumen de lo ganado.
///
/// Solo modo `'lesson'` (F1): cualquier otro `mode` lanza
/// [ArgumentError].
LessonFinishOutcome finishLesson(
  UserProgress progress,
  LessonCompletion completion,
) {
  if (completion.mode != 'lesson') {
    throw ArgumentError.value(
      completion.mode,
      'completion.mode',
      "Solo modo 'lesson' en F1 (no hay modo práctica).",
    );
  }

  final now = completion.nowMs;
  final today = dayKeyFromMs(now);

  final pron = pronAverage(completion.voiceAttempts.map((a) => a.pct).toList());
  final perfect = isPerfectLesson(
    mode: completion.mode,
    mistakes: completion.mistakes,
  );
  final isGoldPron = pron != null && pron >= goldPronThreshold;
  final firstTime = !progress.done.containsKey(completion.lessonId);

  // Trofeo de unidad (`main.js:764-772`): todas las lecciones de la
  // unidad hechas (la actual cuenta como hecha) y unidad aún sin
  // trofeo. Se evalúa sobre el `done` ANTERIOR, como en la PWA.
  final unitId = completion.unitId;
  final unitCompleted =
      unitId != null &&
      completion.unitLessonIds.isNotEmpty &&
      !progress.unitsDone.containsKey(unitId) &&
      completion.unitLessonIds.every(
        (id) => id == completion.lessonId || progress.done.containsKey(id),
      );

  // XP/monedas de la lección (sin trofeo: el trofeo se aplica aparte,
  // como en la PWA: `addXP(xp)` + `addCoins(...)` y luego, si hay
  // unidad, `addCoins(50)` + `addXP(25)`).
  final lessonScore = scoreLesson(perfect: perfect, pronScore: pron);
  final earnedXp = lessonScore.xp + (unitCompleted ? unitCompletionXpBonus : 0);
  final earnedCoins =
      lessonScore.coins + (unitCompleted ? unitCompletionCoinsBonus : 0);

  // `done[id] = {times, best, last}` (`main.js:746-748`).
  final done = Map<String, dynamic>.from(progress.done);
  final prevDone = done[completion.lessonId];
  final doneRec = prevDone is Map
      ? Map<String, dynamic>.from(prevDone)
      : <String, dynamic>{};
  doneRec['times'] = _asInt(doneRec['times']) + 1;
  doneRec['best'] = math.max(_asInt(doneRec['best']), pron ?? 0);
  doneRec['last'] = now;
  done[completion.lessonId] = doneRec;

  // `addToDeck` (`src/state.js:78-79`): solo tarjetas nuevas.
  final deck = Map<String, dynamic>.from(progress.deck);
  for (final item in completion.deckItems) {
    if (item.key.isEmpty || _badDeckKeys.contains(item.key)) continue;
    if (deck.containsKey(item.key)) continue;
    deck[item.key] = <String, dynamic>{
      'en': _truncate(item.en),
      'es': _truncate(item.es),
      'kind': item.kind,
      'lesson': item.lesson,
      'ef': 2.5,
      'int': 0,
      'reps': 0,
      'due': now,
      'lapses': 0,
      'added': now,
    };
  }

  // Registro del día (`todayRec`, `src/state.js:66`): se crea con
  // `{xp: 0, n: 0, sum: 0}` si no existe; `sec` se suma aparte.
  final days = Map<String, dynamic>.from(progress.days);
  final dayRec = days[today] is Map
      ? Map<String, dynamic>.from(days[today] as Map)
      : <String, dynamic>{'xp': 0, 'n': 0, 'sum': 0};
  dayRec['sec'] = _asInt(dayRec['sec']) + completion.seconds;
  days[today] = dayRec;

  // `addXP` (`src/main.js:571-577`): racha + XP (lección + trofeo).
  var streak = progress.streak;
  var bestStreak = progress.bestStreak;
  var lastDay = progress.lastDay;
  var streakUp = false;
  if (lastDay != today) {
    final gap = lastDay == null ? 99 : dayDiffDays(lastDay, today);
    streak = gap == 1 ? streak + 1 : 1;
    lastDay = today;
    streakUp = true;
  }
  bestStreak = math.max(bestStreak, streak);
  final xp = progress.xp + earnedXp;
  dayRec['xp'] = _asInt(dayRec['xp']) + earnedXp;
  days[today] = dayRec;

  // Monedas (`addCoins`, `src/ui.js:247`: nunca bajo 0).
  final coins = math.max(0, progress.coins + earnedCoins);

  // `recordSpeech` por ejercicio de voz intentado
  // (`src/state.js:62-67`, llamado en `src/lessons.js:660`).
  var spoken = progress.spoken;
  final snd = Map<String, dynamic>.from(progress.snd);
  final wd = Map<String, dynamic>.from(progress.wd);
  for (final attempt in completion.voiceAttempts) {
    final attempts = List<dynamic>.from(
      (snd[completion.lessonId] as List?) ?? <dynamic>[],
    );
    attempts.add(<String, dynamic>{'t': now, 's': attempt.pct});
    snd[completion.lessonId] = attempts.length > 40
        ? attempts.sublist(attempts.length - 40)
        : attempts;
    for (final word in attempt.words) {
      final key = normText(word.token).join(' ');
      if (key.isEmpty || key.length < 2) continue;
      final prevWord = wd[key];
      final wordRec = prevWord is Map
          ? Map<String, dynamic>.from(prevWord)
          : <String, dynamic>{'n': 0, 'sum': 0, 'last': 0, 't': 0, 'disp': ''};
      wordRec['n'] = _asInt(wordRec['n']) + 1;
      wordRec['sum'] = _asNum(wordRec['sum']) + word.score * 100;
      wordRec['last'] = (word.score * 100).round();
      wordRec['t'] = now;
      wordRec['disp'] = word.token.replaceAll(RegExp('[.,!?;:"]'), '');
      wd[key] = wordRec;
    }
    dayRec['n'] = _asInt(dayRec['n']) + 1;
    dayRec['sum'] = _asNum(dayRec['sum']) + attempt.pct;
    spoken += 1;
  }
  days[today] = dayRec;

  // `recordEar` (`src/state.js:68`): aciertos/fallos por sonido.
  final ear = Map<String, dynamic>.from(progress.ear);
  if (completion.earN > 0) {
    final prevEar = ear[completion.lessonId];
    final earRec = prevEar is Map
        ? Map<String, dynamic>.from(prevEar)
        : <String, dynamic>{'r': 0, 'w': 0};
    earRec['r'] = _asInt(earRec['r']) + completion.earOk;
    earRec['w'] = _asInt(earRec['w']) + (completion.earN - completion.earOk);
    ear[completion.lessonId] = earRec;
  }

  // Trofeo de unidad: marca + fecha (`main.js:769`). Si
  // `unitCompleted` es true, `unitId` no es null (la condición lo
  // exige): el analizador lo promueve sin `!`.
  final unitsDone = Map<String, dynamic>.from(progress.unitsDone);
  if (unitCompleted) {
    unitsDone[unitId] = now;
  }

  final next = progress.copyWith(
    xp: xp,
    coins: coins,
    streak: streak,
    bestStreak: bestStreak,
    sessions: progress.sessions + 1,
    spoken: spoken,
    lastDay: lastDay,
    done: done,
    unitsDone: unitsDone,
    deck: deck,
    snd: snd,
    ear: ear,
    wd: wd,
    days: days,
  );

  return LessonFinishOutcome(
    progress: next,
    xp: earnedXp,
    coins: earnedCoins,
    pronScore: pron,
    perfect: perfect,
    isGoldPron: isGoldPron,
    streakUp: streakUp,
    unitCompleted: unitCompleted,
    firstTime: firstTime,
  );
}
