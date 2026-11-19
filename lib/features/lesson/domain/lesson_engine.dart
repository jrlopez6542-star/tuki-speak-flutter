// Motor puro de lección (I-F1-05, PLAN-001 §B.3/B.4, §E.3/E.4).
//
// DOMINIO PURO: sin imports de Flutter, sin micrófono, sin plataforma,
// sin persistencia. El estado de sesión `L` vive solo aquí y en el
// `LessonBloc`; NUNCA se persiste ni se serializa (PLAN-001 §E.3): solo
// el resultado (`LessonResult`) llega a `UserProgress` (eso es I-F1-07).
//
// Reglas portadas de la PWA (tuki-speak, main 6c96a03c):
// - Oído (`quiz`, `pick`, `order`, `ltype`): acierto → `done++`; fallo →
//   `mistakes++`, el ejercicio se reencola al final y se pierde 1 vida
//   (solo modo `lesson`); la lección solo termina cuando todos los de
//   oído se aciertan al menos una vez (`earResult`, `lessons.js:236-241`).
// - Voz (`speak`, `shadow`, `saypair`): se guarda el mejor intento;
//   `pass = pct >= 75`; reintentos ilimitados; «Continuar» avanza con el
//   mejor intento; «Saltar» avanza sin puntuar y sin contar en la media;
//   el fallo NUNCA quita vidas, NUNCA suma `mistakes`, NUNCA reencola
//   (`onSpeechResult`, `lessons.js:619-660`).
// - `learn`: «¡Entendido!» → `done++`, sin puntaje (`lessons.js:329`).
// - Vidas: 5 máx., regeneración 1 cada 30 min (`refreshHearts` /
//   `loseHeart`, `src/state.js:52-58`).
// - Barajado: la PWA baraja el CONTENIDO (`quiz`/`ex`/`sents`) y las
//   opciones de cada quiz con remap de la correcta (`buildLesson`,
//   `lessons.js:22-52`; `RENDER.quiz`, `lessons.js:346`); la estructura
//   de la cola (10 posiciones) es fija. El barajado usa `Random` sin
//   semilla en la app; en tests, semilla fija para reproducibilidad.
//
// La sesión es inmutable: cada regla devuelve una sesión nueva. Las
// vidas NO viven en la sesión: viven en `UserProgress` (`hearts` /
// `heartTs`) y las funciones puras de aquí operan sobre esos dos valores;
// el Bloc es quien lee/escribe el `ProgressCubit`.

import 'dart:math';

import 'package:tukispeak/core/audio/score_speech.dart';
import 'package:tukispeak/features/learn/domain/queue_builder.dart';
import 'package:tukispeak/features/lesson/domain/exercise.dart';
import 'package:tukispeak/features/lesson/domain/lesson_result.dart';
import 'package:tukispeak/features/lesson/domain/scoring.dart';

/// Vidas máximas (`MAX_HEARTS`, `src/state.js:13`).
const int maxHearts = 5;

/// Regeneración: 1 vida cada 30 min (`HEART_MS`, `src/state.js:13`).
const int heartRegenMs = 30 * 60 * 1000;

/// Modo lección normal (el único de F1; no hay modo `practice`).
const String lessonMode = 'lesson';

// ---------------------------------------------------------------------------
// Vidas (reglas puras sobre `hearts` / `heartTs` de `UserProgress`).
// Port exacto de `src/state.js:52-58`; `nowMs` se inyecta para testear.
// ---------------------------------------------------------------------------

/// Regenera vidas según el tiempo transcurrido (`refreshHearts`).
///
/// - Con 5 vidas: fija `heartTs = ahora` (sin regenerar nada).
/// - Si no: `n = floor((ahora - heartTs) / 30 min)`; `hearts` sube `n`
///   (tope 5) y `heartTs` avanza `n * 30 min`; al llegar al máximo,
///   `heartTs = ahora`.
({int hearts, int heartTs}) refreshHearts({
  required int hearts,
  required int heartTs,
  required int nowMs,
}) {
  if (hearts >= maxHearts) {
    return (hearts: maxHearts, heartTs: nowMs);
  }
  final n = (nowMs - heartTs) ~/ heartRegenMs;
  if (n <= 0) {
    return (hearts: hearts, heartTs: heartTs);
  }
  final next = hearts + n;
  if (next >= maxHearts) {
    return (hearts: maxHearts, heartTs: nowMs);
  }
  return (hearts: next, heartTs: heartTs + n * heartRegenMs);
}

/// Pierde 1 vida (`loseHeart`).
///
/// Si estaba al máximo, fija `heartTs = ahora` antes de bajar (ahí
/// empieza a contar la regeneración). Nunca baja de 0.
({int hearts, int heartTs}) loseHeart({
  required int hearts,
  required int heartTs,
  required int nowMs,
}) {
  final ts = hearts >= maxHearts ? nowMs : heartTs;
  return (hearts: hearts <= 0 ? 0 : hearts - 1, heartTs: ts);
}

// ---------------------------------------------------------------------------
// Clasificación de ejercicios.
// ---------------------------------------------------------------------------

/// Kinds de oído: se aciertan o se fallan (`earResult`).
bool isEarKind(ExerciseKind kind) {
  return kind == ExerciseKind.pick ||
      kind == ExerciseKind.quiz ||
      kind == ExerciseKind.order ||
      kind == ExerciseKind.ltype;
}

/// Kinds de voz: se puntúan con el mejor intento (`onSpeechResult`).
bool isVoiceKind(ExerciseKind kind) {
  return kind == ExerciseKind.speak ||
      kind == ExerciseKind.shadow ||
      kind == ExerciseKind.saypair;
}

/// ¿El ejercicio es de oído?
bool isEarExercise(Exercise exercise) => isEarKind(exercise.kind);

/// ¿El ejercicio es de voz?
bool isVoiceExercise(Exercise exercise) => isVoiceKind(exercise.kind);

// ---------------------------------------------------------------------------
// Respuesta de oído (`checkEar` de la PWA, sin UI).
// ---------------------------------------------------------------------------

List<String> _tokens(String text) {
  return text
      .toLowerCase()
      .replaceAll(RegExp('[¿¡?!.,;:"()\\[\\]]'), ' ')
      .split(RegExp(r'\s+'))
      .where((t) => t.isNotEmpty)
      .toList();
}

/// ¿La respuesta [answer] acierta el ejercicio de oído [exercise]?
///
/// - `quiz` fonético: `answer` es el índice elegido; acierta si es
///   `question['a']` (tras el barajado con remap, `lessons.js:346`).
/// - `quiz` vocabulario: `answer` es el índice; acierta si es
///   `data['answer']`.
/// - `pick`: `answer` es el índice elegido; acierta si es `data['side']`
///   (el lado que se escuchó).
/// - `order`: `answer` es la lista de fichas elegidas o la frase
///   completa; acierta si sus tokens son exactamente los de
///   `data['text']`, en orden.
/// - `ltype`: `answer` es el texto tecleado; acierta si sus tokens son
///   los de `data['text']` (insensible a mayúsculas y puntuación).
bool checkEarAnswer(Exercise exercise, Object? answer) {
  switch (exercise.kind) {
    case ExerciseKind.quiz:
      final question = exercise.data['question'];
      if (question is Map) {
        final a = (question['a'] as num?)?.toInt();
        return answer is int && a != null && answer == a;
      }
      final a = (exercise.data['answer'] as num?)?.toInt();
      return answer is int && a != null && answer == a;
    case ExerciseKind.pick:
      final side = (exercise.data['side'] as num?)?.toInt();
      return answer is int && side != null && answer == side;
    case ExerciseKind.order:
    case ExerciseKind.ltype:
      final text = exercise.data['text']?.toString() ?? '';
      final target = _tokens(text);
      final heard = answer is List
          ? answer.map((e) => e.toString()).expand(_tokens).toList()
          : _tokens(answer?.toString() ?? '');
      if (heard.length != target.length) return false;
      for (var i = 0; i < target.length; i++) {
        if (heard[i] != target[i]) return false;
      }
      return true;
    case ExerciseKind.learn:
    case ExerciseKind.speak:
    case ExerciseKind.saypair:
    case ExerciseKind.shadow:
    case ExerciseKind.dialog:
      return false;
  }
}

// ---------------------------------------------------------------------------
// Estado de sesión `L` (PLAN-001 §E.3). Inmutable, nunca serializado.
// ---------------------------------------------------------------------------

/// Sesión de una lección en curso (`L`, `src/lessons.js:80-90`).
///
/// `queue` son los ejercicios PENDIENTES (el actual es el primero); al
/// fallar un ejercicio de oído se mueve al final, así que la cola puede
/// crecer en ejecuciones pero `total` es siempre la longitud inicial
/// (la barra `done/total` de la PWA usa el total inicial).
class LessonSession {
  const LessonSession({
    required this.lessonId,
    required this.mode,
    required this.queue,
    required this.total,
    required this.done,
    required this.mistakes,
    required this.speak,
    required this.earOk,
    required this.earN,
    required this.startMs,
    this.voiceBest,
    this.voiceTries = 0,
  });

  /// Slug de la lección (p. ej. `novice-greetings`).
  final String lessonId;

  /// `'lesson'` (único modo de F1).
  final String mode;

  /// Ejercicios pendientes; el actual es [current].
  final List<Exercise> queue;

  /// Longitud inicial de la cola (no crece con los reencolados).
  final int total;

  /// Ejercicios completados (aciertos de oído + `learn` + voz).
  final int done;

  /// Errores de oído (la voz nunca suma aquí).
  final int mistakes;

  /// Mejores puntajes de voz por ejercicio completado (0–100).
  /// Los saltados NO entran (no cuentan en la media).
  final List<int> speak;

  /// Aciertos / intentos de oído.
  final int earOk;
  final int earN;

  /// Inicio de la lección (ms desde epoch).
  final int startMs;

  /// Mejor intento del ejercicio de voz actual, o `null` si aún no
  /// hay intento.
  final int? voiceBest;

  /// Intentos del ejercicio de voz actual.
  final int voiceTries;

  /// Sesión nueva con la cola [queue].
  factory LessonSession.initial({
    required String lessonId,
    required List<Exercise> queue,
    String mode = lessonMode,
    int? startMs,
  }) {
    return LessonSession(
      lessonId: lessonId,
      mode: mode,
      queue: List<Exercise>.unmodifiable(queue),
      total: queue.length,
      done: 0,
      mistakes: 0,
      speak: const <int>[],
      earOk: 0,
      earN: 0,
      startMs: startMs ?? DateTime.now().millisecondsSinceEpoch,
    );
  }

  /// Ejercicio actual, o `null` si la cola está vacía.
  Exercise? get current => queue.isEmpty ? null : queue.first;

  /// La lección termina solo cuando la cola se vacía: todos los de
  /// oído se acertaron al menos una vez (los fallados se reencolan).
  bool get isComplete => queue.isEmpty;

  /// ¿El mejor intento actual aprueba (`pct >= 75`)?
  bool get voicePass => voiceBest != null && voiceBest! >= speechPassThreshold;

  /// Media de pronunciación (`pron`, `src/main.js:738`): promedio de
  /// los ejercicios de voz intentados; `null` si ninguno (todos
  /// saltados o sin voz).
  int? get pronAverage {
    if (speak.isEmpty) return null;
    final sum = speak.reduce((a, b) => a + b);
    return (sum / speak.length).round();
  }

  LessonSession copyWith({
    String? lessonId,
    String? mode,
    List<Exercise>? queue,
    int? total,
    int? done,
    int? mistakes,
    List<int>? speak,
    int? earOk,
    int? earN,
    int? startMs,
    int? voiceBest,
    bool clearVoiceBest = false,
    int? voiceTries,
  }) {
    return LessonSession(
      lessonId: lessonId ?? this.lessonId,
      mode: mode ?? this.mode,
      queue: queue ?? this.queue,
      total: total ?? this.total,
      done: done ?? this.done,
      mistakes: mistakes ?? this.mistakes,
      speak: speak ?? this.speak,
      earOk: earOk ?? this.earOk,
      earN: earN ?? this.earN,
      startMs: startMs ?? this.startMs,
      voiceBest: clearVoiceBest ? null : (voiceBest ?? this.voiceBest),
      voiceTries: voiceTries ?? this.voiceTries,
    );
  }

  List<Exercise> _popped() {
    return queue.length <= 1
        ? const <Exercise>[]
        : List<Exercise>.unmodifiable(queue.sublist(1));
  }

  /// `learn`: «¡Entendido!» → `done++`, sin puntaje (`lessons.js:329`).
  LessonSession applyLearn() {
    if (queue.isEmpty) return this;
    return copyWith(queue: _popped(), done: done + 1);
  }

  /// Resultado de oído (`earResult`, `lessons.js:236-241`).
  ///
  /// Acierto: `done++`, `earOk++`, el ejercicio sale de la cola.
  /// Fallo: `mistakes++`, el ejercicio se reencola AL FINAL (la cola
  /// mantiene su longitud; `total` no cambia). La pérdida de vida NO
  /// está aquí: la aplica el Bloc con [loseHeart] solo en modo
  /// `lesson` (la voz nunca llama a esto).
  LessonSession applyEar({required bool correct}) {
    if (queue.isEmpty) return this;
    final next = List<Exercise>.from(queue);
    final failed = next.removeAt(0);
    if (!correct) next.add(failed);
    return copyWith(
      queue: List<Exercise>.unmodifiable(next),
      done: correct ? done + 1 : done,
      mistakes: correct ? mistakes : mistakes + 1,
      earOk: correct ? earOk + 1 : earOk,
      earN: earN + 1,
    );
  }

  /// Un intento de voz: guarda el MEJOR (`onSpeechResult`,
  /// `lessons.js:629`: `if (!ex.attempt || r.pct >= ex.attempt.pct)`).
  /// Reintentos ilimitados; no toca `done`, `mistakes` ni vidas.
  LessonSession recordVoiceAttempt(int pct) {
    final best = voiceBest;
    return copyWith(
      voiceBest: best == null || pct >= best ? pct : best,
      voiceTries: voiceTries + 1,
    );
  }

  /// «Continuar» en voz: avanza con el mejor intento (si lo hay, entra
  /// en `speak[]` y cuenta en la media) y `done++`.
  LessonSession completeVoice() {
    if (queue.isEmpty) return this;
    final nextSpeak = voiceBest == null
        ? speak
        : List<int>.unmodifiable(<int>[...speak, voiceBest!]);
    return copyWith(
      queue: _popped(),
      done: done + 1,
      speak: nextSpeak,
      clearVoiceBest: true,
      voiceTries: 0,
    );
  }

  /// «Saltar» en voz: avanza SIN puntuar y SIN contar en la media
  /// (`speak[]` no crece); `done++` igualmente.
  LessonSession skipVoice() {
    if (queue.isEmpty) return this;
    return copyWith(
      queue: _popped(),
      done: done + 1,
      clearVoiceBest: true,
      voiceTries: 0,
    );
  }

  /// Resultado de la lección terminada (fórmulas en `scoring.dart`).
  LessonResult buildResult() {
    return buildLessonResult(
      lessonId: lessonId,
      mode: mode,
      mistakes: mistakes,
      pronScore: pronAverage,
    );
  }
}

// ---------------------------------------------------------------------------
// Barajado (PLAN-001 §B.4). La PWA baraja el contenido, no la cola.
// ---------------------------------------------------------------------------

/// Baraja una copia de [items] (Fisher-Yates vía [Random]).
/// Con semilla fija es reproducible (tests); sin semilla, azar.
List<T> shuffled<T>(List<T> items, {Random? random}) {
  final rng = random ?? Random();
  final out = List<T>.from(items);
  out.shuffle(rng);
  return out;
}

/// Baraja las listas de contenido de una lección (`quiz`, `ex`, `sents`)
/// ANTES de `buildQueue`. Devuelve un mapa nuevo; el original no se toca.
Map<String, dynamic> shuffledLessonContent(
  Map<String, dynamic> lessonJson, {
  Random? random,
}) {
  final rng = random ?? Random();
  final out = Map<String, dynamic>.from(lessonJson);
  for (final key in const ['quiz', 'ex', 'sents']) {
    final raw = lessonJson[key];
    if (raw is List) {
      out[key] = shuffled(List<dynamic>.from(raw), random: rng);
    }
  }
  return out;
}

/// Baraja las opciones de un `quiz` y remapea `a` a la posición nueva
/// (`RENDER.quiz`, `lessons.js:346`).
///
/// Sin este paso la correcta es siempre la primera opción (`a: 0` en el
/// 100 % de los quizzes del curso) y el alumno aprende la posición.
/// Cubre las dos formas de quiz del `buildQueue` de F0: fonético
/// (`data['question']` con `opts`/`a`) y vocabulario (`data['options']`
/// con `data['answer']`). Los demás kinds se devuelven tal cual.
Exercise shuffleExerciseOptions(Exercise exercise, {Random? random}) {
  if (exercise.kind != ExerciseKind.quiz) return exercise;
  final rng = random ?? Random();
  final data = exercise.data;

  List<String>? optsOf(Map<String, dynamic> map, String key) {
    final raw = map[key];
    if (raw is! List || raw.length < 2) return null;
    return raw.map((e) => e.toString()).toList();
  }

  (List<String>, int)? remap(List<String> opts, int answer) {
    if (answer < 0 || answer >= opts.length) return null;
    final order = List<int>.generate(opts.length, (i) => i)..shuffle(rng);
    final newOpts = order.map((i) => opts[i]).toList();
    return (newOpts, order.indexOf(answer));
  }

  final question = data['question'];
  if (question is Map) {
    final q = Map<String, dynamic>.from(question);
    final opts = optsOf(q, 'opts');
    final a = (q['a'] as num?)?.toInt();
    if (opts == null || a == null) return exercise;
    final remapped = remap(opts, a);
    if (remapped == null) return exercise;
    q['opts'] = remapped.$1;
    q['a'] = remapped.$2;
    return Exercise(
      kind: exercise.kind,
      data: <String, dynamic>{...data, 'question': q},
    );
  }

  final options = optsOf(data, 'options');
  final answer = (data['answer'] as num?)?.toInt();
  if (options == null || answer == null) return exercise;
  final remapped = remap(options, answer);
  if (remapped == null) return exercise;
  return Exercise(
    kind: exercise.kind,
    data: <String, dynamic>{
      ...data,
      'options': remapped.$1,
      'answer': remapped.$2,
    },
  );
}

/// Construye la cola de una lección con el barajado de la PWA:
///
/// 1. baraja el contenido (`quiz`/`ex`/`sents`),
/// 2. construye la cola con `buildQueue` (F0, determinista, sin tocar),
/// 3. baraja las `opts` de cada quiz con remap de `a`.
///
/// La cola resultante tiene la misma estructura (kinds y longitud) que
/// `buildQueue` sobre el contenido sin barajar.
List<Exercise> prepareLessonQueue(
  Map<String, dynamic> lessonJson, {
  String mode = lessonMode,
  Random? random,
}) {
  final rng = random ?? Random();
  final content = shuffledLessonContent(lessonJson, random: rng);
  final items = buildQueue(content, mode: mode);
  return items
      .map(
        (item) => shuffleExerciseOptions(
          Exercise(
            kind: ExerciseKind.values.byName(item.kind),
            data: item.data,
          ),
          random: rng,
        ),
      )
      .toList();
}
