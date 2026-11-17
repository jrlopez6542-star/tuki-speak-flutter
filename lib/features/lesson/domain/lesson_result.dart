// Resultado de una lección terminada.
//
// Los campos reflejan lo que `finishLesson` (`src/main.js:737-760`,
// tuki-speak, main 6c96a03c) calcula y persiste: XP y monedas ganados,
// si fue perfecta, el puntaje de pronunciación y los errores. El resto
// de efectos de `finishLesson` (marcar `done`, alimentar el mazo,
// racha, vidas, trofeo de unidad) son mutaciones de estado, no parte
// del resultado, y viven en `ProgressCubit`/F1.

/// Resultado de una lección o práctica terminada.
class LessonResult {
  /// Slug de la lección (`lessonId`); `'practice'` para la práctica.
  final String lessonId;

  /// XP ganado (ver `scoring.dart`).
  final int xp;

  /// Monedas ganadas (ver `scoring.dart`).
  final int coins;

  /// Perfecta: modo lección y 0 errores de oído (`isPerfect`,
  /// `src/main.js:740`).
  final bool perfect;

  /// Pronunciación media 0-100 (`pron`, `src/main.js:738`), o `null` si
  /// la lección no tuvo ejercicios de voz.
  final int? pronScore;

  /// Errores de oído (`L.mistakes`, `src/lessons.js:236-245`).
  final int errors;

  const LessonResult({
    required this.lessonId,
    required this.xp,
    required this.coins,
    required this.perfect,
    this.pronScore,
    this.errors = 0,
  });

  factory LessonResult.fromJson(Map<String, dynamic> json) {
    return LessonResult(
      lessonId: json['lessonId'] as String? ?? '',
      xp: (json['xp'] as num?)?.toInt() ?? 0,
      coins: (json['coins'] as num?)?.toInt() ?? 0,
      perfect: json['perfect'] as bool? ?? false,
      pronScore: (json['pronScore'] as num?)?.toInt(),
      errors: (json['errors'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'lessonId': lessonId,
    'xp': xp,
    'coins': coins,
    'perfect': perfect,
    if (pronScore != null) 'pronScore': pronScore,
    'errors': errors,
  };

  LessonResult copyWith({
    String? lessonId,
    int? xp,
    int? coins,
    bool? perfect,
    int? pronScore,
    int? errors,
  }) {
    return LessonResult(
      lessonId: lessonId ?? this.lessonId,
      xp: xp ?? this.xp,
      coins: coins ?? this.coins,
      perfect: perfect ?? this.perfect,
      pronScore: pronScore ?? this.pronScore,
      errors: errors ?? this.errors,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is LessonResult &&
        other.lessonId == lessonId &&
        other.xp == xp &&
        other.coins == coins &&
        other.perfect == perfect &&
        other.pronScore == pronScore &&
        other.errors == errors;
  }

  @override
  int get hashCode =>
      Object.hash(lessonId, xp, coins, perfect, pronScore, errors);
}
