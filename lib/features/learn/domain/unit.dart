// Unidad del curso (PWA: `COURSE`, `src/main.js:19`).
//
// Fuente: assets/content/course.json, generado por tools/export_content.mjs
// desde la PWA (main 6c96a03c). IDs estables u0–u16, byte-idénticos a la PWA.

import 'package:json_annotation/json_annotation.dart';

import 'lesson.dart';

part 'unit.g.dart';

/// Guía gramatical de la unidad (`guide` en la PWA).
///
/// `b` es el cuerpo completo: el render de la PWA lo trunca por el primer
/// `.` al mostrarlo, pero el dato se preserva íntegro (PLAN-001 §D.1).
@JsonSerializable()
class Guide {
  /// Título de la guía (p. ej. «El verbo «to be»: am / is / are»).
  final String t;

  /// Cuerpo de la guía, sin recortar.
  final String b;

  /// Ejemplos `[inglés, español]`.
  final List<List<String>> ex;

  const Guide({required this.t, required this.b, required this.ex});

  factory Guide.fromJson(Map<String, dynamic> json) => _$GuideFromJson(json);

  Map<String, dynamic> toJson() => _$GuideToJson(this);
}

/// Una unidad del curso: 17 en total (u0–u16), con sus lecciones anidadas.
@JsonSerializable(explicitToJson: true)
class Unit {
  /// ID estable (`u0`–`u16`).
  final String id;

  final String title;

  /// Emoji de la unidad.
  final String icon;

  /// Color hexadecimal (p. ej. `#047857`).
  final String color;

  final String desc;

  final Guide guide;

  /// Lecciones de la unidad, en orden (cada una lleva `unitId`, `idx`, `li`).
  final List<Lesson> lessons;

  const Unit({
    required this.id,
    required this.title,
    required this.icon,
    required this.color,
    required this.desc,
    required this.guide,
    required this.lessons,
  });

  factory Unit.fromJson(Map<String, dynamic> json) => _$UnitFromJson(json);

  Map<String, dynamic> toJson() => _$UnitToJson(this);
}
