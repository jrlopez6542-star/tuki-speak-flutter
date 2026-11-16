// Tipos de ejercicio y modelo mínimo de ejercicio (F0: solo tipos).
//
// Los 9 kinds canónicos están en `EX_TYPE_LABEL` (`src/lessons.js:107`,
// tuki-speak, main 6c96a03c): `learn, pick, quiz, order, ltype, speak,
// saypair, shadow, dialog`. `speak` admite la variante `'word'|'sentence'`
// (en `data`, clave `'variant'`).
//
// F0 NO incluye lógica de ejercicios jugables (PLAN-001 §A.2): este
// archivo solo define los tipos que F1 usará para construir la cola
// (`buildLesson`/`buildPractice`, `src/lessons.js:22-80`).

/// Kinds canónicos de ejercicio (`EX_TYPE_LABEL`, `src/lessons.js:107`).
enum ExerciseKind {
  /// Tarjeta de aprendizaje (presenta el contenido).
  learn,

  /// Oído: elegir entre dos sonidos (`pairs`).
  pick,

  /// Quiz de opción múltiple (3 opciones, `a` = índice 0-2).
  quiz,

  /// Ordenar palabras/frases.
  order,

  /// Escuchar y teclear (`ltype`).
  ltype,

  /// Hablar: `variant` `'word'` o `'sentence'`.
  speak,

  /// Decir el par mínimo (`saypair`).
  saypair,

  /// Sombra: repetir tras el audio (`shadow`).
  shadow,

  /// Línea de diálogo (el usuario siempre es B).
  dialog,
}

/// Un ejercicio de la cola de una lección. En F0, solo tipo + datos
/// opacos; la construcción de la cola y su ejecución son F1.
class Exercise {
  final ExerciseKind kind;

  /// Datos del ejercicio, tal como los construye el builder de F1
  /// (p. ej. `{'variant': 'word', 'text': '…', 'cardKey': 'w:…'}`).
  final Map<String, dynamic> data;

  const Exercise({required this.kind, this.data = const <String, dynamic>{}});

  factory Exercise.fromJson(Map<String, dynamic> json) {
    return Exercise(
      kind: ExerciseKind.values.byName(json['kind'] as String),
      data: json['data'] is Map
          ? Map<String, dynamic>.from(json['data'] as Map)
          : const <String, dynamic>{},
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'kind': kind.name,
    'data': data,
  };
}
