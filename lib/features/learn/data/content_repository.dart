// Repositorio de contenido (PLAN-001 §B.2, §D).
//
// Lee `assets/content/course.json` (exportado por tools/export_content.mjs
// desde la PWA, main 6c96a03c), lo valida con `content_validator` y lo
// expone como modelos de dominio. Solo capa de datos: no conoce Bloc,
// widgets ni Flutter más allá de `rootBundle` para leer el asset.
//
// El contenido se carga una sola vez y se cachea en memoria; en F0 no
// hay recarga desde red ni persistencia (eso es F1/F2).

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:tukispeak/features/content/domain/content_validator.dart';
import 'package:tukispeak/features/learn/domain/content_models.dart';
import 'package:tukispeak/features/learn/domain/lesson.dart';
import 'package:tukispeak/features/learn/domain/unit.dart';

/// Contenido completo del curso, ya validado y parseado.
class CourseContent {
  const CourseContent({
    required this.contentVersion,
    required this.appVersion,
    required this.units,
    required this.stories,
    required this.radio,
    required this.idioms,
    required this.mouths,
    required this.mouthGuides,
  });

  /// Versión del contenido (`contentVersion` del JSON, 1 en F0).
  final int contentVersion;

  /// Versión de la PWA de la que se exportó el contenido.
  final String appVersion;

  /// 17 unidades (u0–u16), con sus lecciones anidadas.
  final List<Unit> units;

  /// 12 historias (s1–s12).
  final List<Story> stories;

  /// 8 episodios de Radio (r1–r8).
  final List<RadioEpisode> radio;

  /// 101 modismos (index 0–100, en orden exacto).
  final List<Idiom> idioms;

  /// Diagramas de boca por lección (`MOUTHS`).
  final Map<String, List<MouthDiagram>> mouths;

  /// Guías de boca por sonido (`MOUTH_GUIDES`: th, v, r, l, sh).
  final Map<String, MouthGuide> mouthGuides;

  /// Las 50 lecciones del curso, en orden global (idx 0–49).
  List<Lesson> get lessons => units.expand((unit) => unit.lessons).toList();

  /// Unidad por ID estable (`u0`–`u16`), o `null` si no existe.
  Unit? unitById(String id) {
    for (final unit in units) {
      if (unit.id == id) return unit;
    }
    return null;
  }

  /// Lección por slug estable, o `null` si no existe.
  Lesson? lessonById(String id) {
    for (final lesson in lessons) {
      if (lesson.id == id) return lesson;
    }
    return null;
  }
}

/// Carga y valida el contenido del curso desde assets.
class ContentRepository {
  /// [bundle] permite inyectar un `AssetBundle` falso en tests; por
  /// defecto lee los assets reales de la app (`rootBundle`).
  ContentRepository({AssetBundle? bundle}) : _bundle = bundle ?? rootBundle;

  final AssetBundle _bundle;
  CourseContent? _cached;

  /// Carga el contenido (una sola vez; luego devuelve el cache).
  ///
  /// Lanza [FormatException] si el JSON no parsea y
  /// [ContentValidationException] si el contenido no pasa la validación
  /// (versión no soportada, conteos incorrectos, IDs duplicados…).
  Future<CourseContent> load() async {
    final cached = _cached;
    if (cached != null) return cached;

    final raw = await _bundle.loadString('assets/content/course.json');
    final Map<String, dynamic> json = jsonDecode(raw) as Map<String, dynamic>;
    final errors = validateContent(json);
    if (errors.isNotEmpty) {
      throw ContentValidationException(errors);
    }

    final content = CourseContent(
      contentVersion: json['contentVersion'] as int,
      appVersion: json['appVersion'] as String,
      units: (json['units'] as List)
          .map((e) => Unit.fromJson(e as Map<String, dynamic>))
          .toList(),
      stories: (json['stories'] as List)
          .map((e) => Story.fromJson(e as Map<String, dynamic>))
          .toList(),
      radio: (json['radio'] as List)
          .map((e) => RadioEpisode.fromJson(e as Map<String, dynamic>))
          .toList(),
      idioms: (json['idioms'] as List)
          .map((e) => Idiom.fromJson(e as Map<String, dynamic>))
          .toList(),
      mouths: (json['mouths'] as Map).map(
        (key, value) => MapEntry(
          key as String,
          (value as List)
              .map((e) => MouthDiagram.fromJson(e as Map<String, dynamic>))
              .toList(),
        ),
      ),
      mouthGuides: (json['mouthGuides'] as Map).map(
        (key, value) => MapEntry(
          key as String,
          MouthGuide.fromJson(value as Map<String, dynamic>),
        ),
      ),
    );
    _cached = content;
    return content;
  }
}
