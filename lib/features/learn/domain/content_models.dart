// Modelos de contenido complementario (PWA: `src/content-new.js` y
// `src/ui.js:1211,3733`).
//
// Fuente: assets/content/course.json, generado por tools/export_content.mjs
// desde la PWA (main 6c96a03c). IDs byte-idénticos a la PWA.

import 'package:json_annotation/json_annotation.dart';

part 'content_models.g.dart';

/// Pregunta de comprensión de una historia o episodio de radio
/// (`qs` en la PWA: `{q, qes, opts[3], a}`).
@JsonSerializable()
class ComprehensionQuestion {
  /// Pregunta (inglés).
  final String q;

  /// Pregunta (español).
  final String qes;

  /// Tres opciones.
  final List<String> opts;

  /// Índice de la respuesta correcta (0..2).
  final int a;

  const ComprehensionQuestion({
    required this.q,
    required this.qes,
    required this.opts,
    required this.a,
  });

  factory ComprehensionQuestion.fromJson(Map<String, dynamic> json) =>
      _$ComprehensionQuestionFromJson(json);

  Map<String, dynamic> toJson() => _$ComprehensionQuestionToJson(this);
}

/// Historia interactiva (`STORIES`, `src/content-new.js:12`).
/// 12 historias, 3 por nivel A1–B2.
@JsonSerializable(explicitToJson: true)
class Story {
  /// ID estable (`s1`–`s12`).
  final String id;

  /// Nivel CEFR (`A1`, `A2`, `B1`, `B2`).
  final String level;

  final String title;

  /// Emoji de la historia.
  final String icon;

  final String desc;

  /// Líneas `[personaje, inglés, español]`; personaje `A` o `B`.
  final List<List<String>> lines;

  /// 3 preguntas de comprensión.
  final List<ComprehensionQuestion> qs;

  const Story({
    required this.id,
    required this.level,
    required this.title,
    required this.icon,
    required this.desc,
    required this.lines,
    required this.qs,
  });

  factory Story.fromJson(Map<String, dynamic> json) => _$StoryFromJson(json);

  Map<String, dynamic> toJson() => _$StoryToJson(this);
}

/// Episodio de Radio Tuki (`RADIO_EPISODES`, `src/content-new.js:336`).
/// 8 episodios; el audio lo genera el TTS (F3), aquí solo está el guion.
@JsonSerializable(explicitToJson: true)
class RadioEpisode {
  /// ID estable (`r1`–`r8`).
  final String id;

  final String title;

  /// Emoji del episodio.
  final String icon;

  /// Duración aproximada en minutos (2 o 3).
  final int mins;

  final String desc;

  /// Líneas `[personaje, inglés, español]`; personaje `A` o `B`.
  final List<List<String>> lines;

  /// 3 preguntas de comprensión.
  final List<ComprehensionQuestion> qs;

  const RadioEpisode({
    required this.id,
    required this.title,
    required this.icon,
    required this.mins,
    required this.desc,
    required this.lines,
    required this.qs,
  });

  factory RadioEpisode.fromJson(Map<String, dynamic> json) =>
      _$RadioEpisodeFromJson(json);

  Map<String, dynamic> toJson() => _$RadioEpisodeToJson(this);
}

/// Modismo o slang (`IDIOMS`, `src/content-new.js:220`).
///
/// El modismo se identifica por `index` (0–100); el orden del banco es
/// EXACTO y significativo (el «modismo del día» depende de él): no reordenar.
@JsonSerializable()
class Idiom {
  /// Posición en el banco (0–100), en el orden exacto de la PWA.
  final int index;

  /// Modismo en inglés.
  final String en;

  /// Significado en español.
  final String es;

  /// Ejemplo en inglés.
  final String exEn;

  /// Ejemplo en español.
  final String exEs;

  /// Registro: `'idiom'` o `'slang'`.
  final String reg;

  const Idiom({
    required this.index,
    required this.en,
    required this.es,
    required this.exEn,
    required this.exEs,
    required this.reg,
  });

  factory Idiom.fromJson(Map<String, dynamic> json) => _$IdiomFromJson(json);

  Map<String, dynamic> toJson() => _$IdiomToJson(this);
}

/// Un diagrama de boca (`MOUTHS`, `src/ui.js:1211`).
///
/// `cap` se preserva tal cual: la PWA lo parsea por regex para extraer el
/// IPA (`src/lessons.js:112-129`), así que cualquier cambio rompería ese
/// parseo en F1+.
@JsonSerializable()
class MouthDiagram {
  /// Posición de la lengua (p. ej. `mid-front`, `dental`, `alveolar`).
  final String t;

  /// Posición de los labios (`neutral`, `spread`, `closed`, `lipteeth`,
  /// `round`).
  final String lips;

  /// Apertura de la boca (0–0.9).
  final double o;

  /// Vibración: 1 vibra, 0 no vibra.
  final int v;

  /// Leyenda (`/ɪ/ corta: relajada`); incluye el IPA.
  final String cap;

  /// Aire continuo (1) o ausente.
  final int? air;

  const MouthDiagram({
    required this.t,
    required this.lips,
    required this.o,
    required this.v,
    required this.cap,
    this.air,
  });

  factory MouthDiagram.fromJson(Map<String, dynamic> json) =>
      _$MouthDiagramFromJson(json);

  Map<String, dynamic> toJson() => _$MouthDiagramToJson(this);
}

/// Configuración SVG de una guía de boca (`MOUTH_GUIDES[].config`).
@JsonSerializable()
class MouthConfig {
  final String t;
  final String lips;
  final double o;
  final int v;
  final int? air;

  const MouthConfig({
    required this.t,
    required this.lips,
    required this.o,
    required this.v,
    this.air,
  });

  factory MouthConfig.fromJson(Map<String, dynamic> json) =>
      _$MouthConfigFromJson(json);

  Map<String, dynamic> toJson() => _$MouthConfigToJson(this);
}

/// Guía visual y tips anatómicos de un sonido (`MOUTH_GUIDES`,
/// `src/ui.js:3733`). Claves: `th`, `v`, `r`, `l`, `sh`.
@JsonSerializable(explicitToJson: true)
class MouthGuide {
  final String title;
  final String expl;

  /// Palabras de ejemplo (siempre 5).
  final List<String> words;

  final MouthConfig config;

  const MouthGuide({
    required this.title,
    required this.expl,
    required this.words,
    required this.config,
  });

  factory MouthGuide.fromJson(Map<String, dynamic> json) =>
      _$MouthGuideFromJson(json);

  Map<String, dynamic> toJson() => _$MouthGuideToJson(this);
}
