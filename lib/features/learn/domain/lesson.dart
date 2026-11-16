// Lección del curso (PWA: `LESSONS`, derivado en `src/main.js:565-567`).
//
// Fuente: assets/content/course.json, generado por tools/export_content.mjs
// desde la PWA (main 6c96a03c). IDs (slugs) byte-idénticos a la PWA.
//
// Tipos de lección (PLAN-001 §D.1):
// - sin `type` = fonética (28): `ex`, `sents`, `quiz` y/o `pairs`.
// - `type: 'dialog'` (12): `scene` + `lines` `[A|B, en, es]`; el usuario
//   siempre es B. Sin `expl`, sin `ex`/`sents`/`quiz`.
// - `type: 'vocab'` (10): `items` `[en, es, ejEn, ejEs, distractor?]`;
//   `ex` y `sents` se precalculan en la exportación (`src/main.js:553`:
//   `l.ex = items.map([i0,i1])`, `l.sents = items.map([i2,i3])`).

import 'package:json_annotation/json_annotation.dart';

part 'lesson.g.dart';

/// Pregunta de oído de una lección fonética (`quiz` en la PWA).
///
/// Nota: en la PWA real 10 de las 76 preguntas tienen solo 2 opciones
/// (word-stress 1, weak-forms 1, intonation 5, linking 3); `opts` tiene
/// por tanto 2 o 3 elementos y `a` es el índice de la correcta dentro de
/// `opts`. No se «corrige» a 3: el dato se preserva tal cual.
@JsonSerializable()
class QuizQuestion {
  /// Pregunta (español).
  final String q;

  /// Palabra o frase que se escucha.
  final String say;

  /// Opciones (2 o 3; ver nota de la clase).
  final List<String> opts;

  /// Índice de la respuesta correcta en `opts`.
  final int a;

  const QuizQuestion({
    required this.q,
    required this.say,
    required this.opts,
    required this.a,
  });

  factory QuizQuestion.fromJson(Map<String, dynamic> json) =>
      _$QuizQuestionFromJson(json);

  Map<String, dynamic> toJson() => _$QuizQuestionToJson(this);
}

/// Una lección del curso.
@JsonSerializable(explicitToJson: true)
class Lesson {
  /// Slug estable (p. ej. `novice-greetings`).
  final String id;

  /// ID de la unidad que la contiene (derivado de la posición en el JSON).
  final String unitId;

  /// Índice global 0..49 en el orden del curso (`src/main.js:565-567`).
  final int idx;

  /// Índice dentro de su unidad (0..n).
  final int li;

  /// `null` = fonética; `'dialog'` o `'vocab'`.
  final String? type;

  /// Sonido o tema (p. ej. `saludos`, `ɪ / iː`, `conversación`).
  final String sound;

  final String title;

  /// Emoji de la lección.
  final String icon;

  /// Explicación. Ausente en las 12 lecciones de diálogo.
  final String? expl;

  /// Texto de posición de boca/lengua (solo fonética; 28 lecciones).
  final String? mouth;

  /// Etiquetas de los dos lados de los pares mínimos (siempre 2).
  final List<String>? pairLabels;

  /// Palabras ejemplo `[en, es]` (fonética: 6; vocabulario: derivado
  /// de `items`, ver cabecera).
  final List<List<String>>? ex;

  /// Pares mínimos `[palabraA, palabraB]` (12 lecciones).
  final List<List<String>>? pairs;

  /// Preguntas de oído (fonética; 76 en total en el curso).
  final List<QuizQuestion>? quiz;

  /// Frases ejemplo `[en, es]` (fonética: 3; vocabulario: derivado
  /// de `items`, ver cabecera).
  final List<List<String>>? sents;

  /// Escenario del diálogo (solo `dialog`).
  final String? scene;

  /// Líneas del diálogo `[A|B, en, es]` (solo `dialog`).
  final List<List<String>>? lines;

  /// Ítems de vocabulario `[en, es, ejEn, ejEs, distractor?]` (solo
  /// `vocab`; siempre 6 ítems; el 5.º elemento solo en falsos amigos).
  final List<List<String>>? items;

  const Lesson({
    required this.id,
    required this.unitId,
    required this.idx,
    required this.li,
    this.type,
    required this.sound,
    required this.title,
    required this.icon,
    this.expl,
    this.mouth,
    this.pairLabels,
    this.ex,
    this.pairs,
    this.quiz,
    this.sents,
    this.scene,
    this.lines,
    this.items,
  });

  factory Lesson.fromJson(Map<String, dynamic> json) => _$LessonFromJson(json);

  Map<String, dynamic> toJson() => _$LessonToJson(this);
}
