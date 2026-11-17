// Repetición espaciada (SM-2) de la PWA.
//
// Port EXACTO de `sm2(card, q)` en `src/state.js:73-86` (tuki-speak,
// main 6c96a03c). Es una VARIANTE PROPIA, no SM-2 estándar: el intervalo
// de `reps == 0` y `reps == 1` es 1/3 días (no 1/6), y el fallo reprograma
// a +60 s. La fórmula de `ef` sí es la de SM-2 estándar.
//
// Diferencias con el original (por diseño, modelo puro):
// - La PWA muta la tarjeta y llama a `save()`; aquí la función es pura:
//   recibe la tarjeta y `nowMs` (ms desde epoch, lo que la PWA obtiene
//   con `Date.now()`) y devuelve una tarjeta nueva, sin E/S.
// - `q` fuera de 0-5 lanza [ArgumentError]; la PWA no valida (los botones
//   de repaso solo ofrecen valores válidos, sin verificar en código).
// - El campo JSON se llama `int`; en Dart se llama `interval` porque
//   `int` es palabra reservada. `toJson`/`fromJson` usan `'int'`.

import 'dart:math' as math;

/// Un día en milisegundos (`DAY = 864e5`, `src/state.js:13`).
const int sm2DayMs = 86400000;

/// Reprogramación tras un fallo: +60 s (`60e3`, `src/state.js:75`).
const int sm2FailDueMs = 60000;

/// Factor de facilidad mínimo (`Math.max(1.3, …)`, `src/state.js:80`).
const double sm2MinEf = 1.3;

/// Factor de facilidad inicial de una tarjeta nueva (`addToDeck`,
/// `src/state.js:78-79`).
const double sm2InitialEf = 2.5;

/// Una tarjeta del mazo (`S.deck[key]`, `src/state.js:78-79`).
///
/// Solo se modelan los campos que `sm2` lee o escribe; `en`, `es`, `kind`,
/// `lesson` y `added` viajan intactos en [extra] cuando existen.
class SrsCard {
  /// Repeticiones consecutivas correctas.
  final int reps;

  /// Intervalo actual en días (`int` en el JSON).
  final int interval;

  /// Próxima revisión, ms desde epoch (`due`).
  final int due;

  /// Factor de facilidad (`ef`, 2.5 al crearla).
  final double ef;

  /// Fallos acumulados (`lapses`).
  final int lapses;

  /// Campos de la tarjeta que `sm2` no toca (`en`, `es`, `kind`,
  /// `lesson`, `added`, `ex`, …): se conservan tal cual.
  final Map<String, dynamic> extra;

  const SrsCard({
    this.reps = 0,
    this.interval = 0,
    this.due = 0,
    this.ef = sm2InitialEf,
    this.lapses = 0,
    this.extra = const <String, dynamic>{},
  });

  factory SrsCard.fromJson(Map<String, dynamic> json) {
    final known = <String>{'reps', 'int', 'due', 'ef', 'lapses'};
    return SrsCard(
      reps: (json['reps'] as num?)?.toInt() ?? 0,
      interval: (json['int'] as num?)?.toInt() ?? 0,
      due: (json['due'] as num?)?.toInt() ?? 0,
      ef: (json['ef'] as num?)?.toDouble() ?? sm2InitialEf,
      lapses: (json['lapses'] as num?)?.toInt() ?? 0,
      extra: <String, dynamic>{
        for (final entry in json.entries)
          if (!known.contains(entry.key)) entry.key: entry.value,
      },
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'reps': reps,
    'int': interval,
    'due': due,
    'ef': ef,
    'lapses': lapses,
    ...extra,
  };

  SrsCard copyWith({
    int? reps,
    int? interval,
    int? due,
    double? ef,
    int? lapses,
    Map<String, dynamic>? extra,
  }) {
    return SrsCard(
      reps: reps ?? this.reps,
      interval: interval ?? this.interval,
      due: due ?? this.due,
      ef: ef ?? this.ef,
      lapses: lapses ?? this.lapses,
      extra: extra ?? this.extra,
    );
  }
}

/// Port de `sm2(card, q)` (`src/state.js:73-86`).
///
/// Reglas, con su línea fuente:
/// - `q < 3` (línea 75): `reps = 0`, `int = 0`, `lapses++`,
///   `due = ahora + 60 s`. La tarjeta vuelve al final de la cola de
///   repaso (`src/main.js:1654`).
/// - `q >= 3`, `reps == 0` (línea 76): `int = 1` si `q == 3`, `3` si
///   `q == 5`, `1` en cualquier otro caso (es decir, `q == 4` → 1).
///   Variante propia: el SM-2 estándar daría 1 día siempre.
/// - `q >= 3`, `reps == 1` (línea 76): `int = 3` si `q == 3`, `6` en
///   cualquier otro caso. Variante propia: el estándar daría 6 días
///   siempre.
/// - `q >= 3`, `reps >= 2` (línea 76): `int = round(int * ef * factor)`,
///   con `factor = 0.8` si `q == 3`, `1.3` si `q == 5`, `1` si `q == 4`.
///   El `ef` usado es el ANTERIOR a la actualización de la línea 80.
/// - Éxito (línea 76): `reps++`, `due = ahora + int * DAY`.
/// - Siempre (línea 80, también cuando `q < 3`):
///   `ef = max(1.3, ef + (0.1 - (5 - q) * (0.08 + (5 - q) * 0.02)))`.
///
/// `quality` es la calidad de la respuesta, 0-5. `nowMs` es el instante
/// actual en ms desde epoch (la PWA usa `Date.now()`).
SrsCard sm2(SrsCard card, int quality, {required int nowMs}) {
  if (quality < 0 || quality > 5) {
    throw ArgumentError.value(quality, 'quality', 'Debe estar entre 0 y 5.');
  }
  final int newInterval;
  final int newReps;
  int newLapses = card.lapses;
  final int newDue;
  if (quality < 3) {
    // src/state.js:75
    newReps = 0;
    newInterval = 0;
    newLapses = card.lapses + 1;
    newDue = nowMs + sm2FailDueMs;
  } else {
    // src/state.js:76
    if (card.reps == 0) {
      newInterval = quality == 3
          ? 1
          : quality == 5
          ? 3
          : 1;
    } else if (card.reps == 1) {
      newInterval = quality == 3 ? 3 : 6;
    } else {
      final factor = quality == 3
          ? 0.8
          : quality == 5
          ? 1.3
          : 1.0;
      newInterval = (card.interval * card.ef * factor).round();
    }
    newReps = card.reps + 1;
    newDue = nowMs + newInterval * sm2DayMs;
  }
  // src/state.js:80 — se aplica siempre, también con q < 3.
  final newEf = math.max(
    sm2MinEf,
    card.ef + (0.1 - (5 - quality) * (0.08 + (5 - quality) * 0.02)),
  );
  return card.copyWith(
    reps: newReps,
    interval: newInterval,
    due: newDue,
    ef: newEf,
    lapses: newLapses,
  );
}

/// Etiqueta de intervalo para la vista previa del repaso: port de
/// `sm2Preview` + `intervalLabel` (`src/state.js:89-90`).
///
/// No muta nada: calcula el intervalo que resultaría de [quality] sin
/// tocar `reps`, `due` ni `ef`. Devuelve `'1 min'` si el resultado es
/// 0 días, `'1 día'` si es 1, o `'$n días'`.
String sm2IntervalLabel(SrsCard card, int quality) {
  if (quality < 3) {
    return '1 min';
  }
  final int interval;
  if (card.reps == 0) {
    interval = quality == 3
        ? 1
        : quality == 5
        ? 3
        : 1;
  } else if (card.reps == 1) {
    interval = quality == 3 ? 3 : 6;
  } else {
    final factor = quality == 3
        ? 0.8
        : quality == 5
        ? 1.3
        : 1.0;
    interval = (card.interval * card.ef * factor).round();
  }
  if (interval == 0) {
    return '1 min';
  }
  return interval == 1 ? '1 día' : '$interval días';
}
