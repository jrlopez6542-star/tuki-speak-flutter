// Validación de `assets/content/course.json` al arrancar (PLAN-001 §D.2).
//
// Contrato (PWA main 6c96a03c): `contentVersion` 1; 17 unidades (u0–u16),
// 50 lecciones, 12 historias (s1–s12), 8 episodios de radio (r1–r8),
// 101 modismos (index 0–100 en orden); 76 preguntas quiz de lección.
// IDs únicos y estables, byte-idénticos a la PWA.
//
// Discrepancia real con el plan (NO maquillada): PLAN-001 §D.2 pedía
// «opts con 3 elementos» para todo quiz, pero la PWA tiene 10 preguntas de
// lección con solo 2 opciones (word-stress 1, weak-forms 1, intonation 5,
// linking 3). Rechazarlas rechazaría el contenido verdadero. Por eso el
// validador acepta 2–3 opciones en quiz de lección (con `a` dentro del
// rango) y exige exactamente 3 en historias y radio, donde la PWA sí
// tiene siempre 3. Lo mismo con `a`: en lección siempre es 0 en la PWA,
// pero se valida el rango, no el valor.
//
// `validateContent` nunca lanza por contenido malformado: devuelve la
// lista de errores (vacía = válido). Ante contenido inválido la app
// muestra la pantalla de error de arranque, nunca contenido parcial.

/// Versión de contenido soportada por esta build.
const int supportedContentVersion = 1;

/// Error de validación de contenido, con todos los problemas encontrados.
class ContentValidationException implements Exception {
  final List<String> errors;

  const ContentValidationException(this.errors);

  @override
  String toString() => 'ContentValidationException: ${errors.join('; ')}';
}

// --- Lectura defensiva: registra el error y devuelve null --------------

Map<String, dynamic>? _asMap(dynamic value, String where, List<String> errors) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) return Map<String, dynamic>.from(value);
  errors.add('$where: se esperaba un objeto');
  return null;
}

List<dynamic>? _asList(dynamic value, String where, List<String> errors) {
  if (value is List) return value;
  errors.add('$where: se esperaba una lista');
  return null;
}

String? _asString(dynamic value, String where, List<String> errors) {
  if (value is String && value.isNotEmpty) return value;
  errors.add('$where: se esperaba un texto no vacío');
  return null;
}

int? _asInt(dynamic value, String where, List<String> errors) {
  if (value is int) return value;
  errors.add('$where: se esperaba un entero');
  return null;
}

bool _isNum(dynamic value) => value is num;

/// Valida el JSON de contenido decodificado. Devuelve la lista de errores;
/// vacía significa contenido válido.
List<String> validateContent(Map<String, dynamic> json) {
  final errors = <String>[];

  // --- Versión ------------------------------------------------------------
  final version = json['contentVersion'];
  if (version == null) {
    errors.add('contentVersion: falta (se esperaba 1)');
  } else if (version is! int) {
    errors.add('contentVersion: se esperaba un entero');
  } else if (version != supportedContentVersion) {
    errors.add('contentVersion: versión $version no soportada (se esperaba 1)');
  }
  _asString(json['appVersion'], 'appVersion', errors);

  // --- Unidades y lecciones ------------------------------------------------
  final units = _asList(json['units'], 'units', errors);
  final lessonIds = <String>{};
  var lessonCount = 0;
  var lessonQuizCount = 0;
  var globalIdx = 0;

  if (units != null) {
    if (units.length != 17) {
      errors.add('units: se esperaban 17, hay ${units.length}');
    }
    for (var ui = 0; ui < units.length; ui++) {
      final where = 'units[$ui]';
      final unit = _asMap(units[ui], where, errors);
      if (unit == null) continue;
      final unitId = unit['id'];
      if (unitId is! String || unitId.isEmpty) {
        errors.add('$where.id: falta o vacío');
        continue;
      }
      if (unitId != 'u$ui') {
        errors.add('$where.id: se esperaba u$ui, es $unitId');
      }
      _asString(unit['title'], '$where.title', errors);
      _asString(unit['icon'], '$where.icon', errors);
      _asString(unit['color'], '$where.color', errors);
      _asString(unit['desc'], '$where.desc', errors);
      final guide = _asMap(unit['guide'], '$where.guide', errors);
      if (guide != null) {
        _asString(guide['t'], '$where.guide.t', errors);
        _asString(guide['b'], '$where.guide.b', errors);
        final guideEx = _asList(guide['ex'], '$where.guide.ex', errors);
        if (guideEx != null && guideEx.length != 2) {
          errors.add('$where.guide.ex: se esperaban 2 ejemplos');
        }
      }
      final lessons = _asList(unit['lessons'], '$where.lessons', errors);
      if (lessons == null) continue;
      for (var li = 0; li < lessons.length; li++) {
        final lwhere = '$where.lessons[$li]';
        final lesson = _asMap(lessons[li], lwhere, errors);
        if (lesson == null) continue;
        lessonCount++;
        final lid = lesson['id'];
        if (lid is! String || lid.isEmpty) {
          errors.add('$lwhere.id: falta o vacío');
          continue;
        }
        if (!lessonIds.add(lid)) {
          errors.add('lección duplicada: $lid');
        }
        if (lesson['unitId'] != unitId) {
          errors.add('$lid.unitId: se esperaba $unitId');
        }
        if (lesson['idx'] != globalIdx) {
          errors.add('$lid.idx: se esperaba $globalIdx');
        }
        globalIdx++;
        if (lesson['li'] != li) {
          errors.add('$lid.li: se esperaba $li');
        }
        final type = lesson['type'];
        if (type != null && type != 'dialog' && type != 'vocab') {
          errors.add('$lid.type: valor no válido ($type)');
        }
        _asString(lesson['sound'], '$lid.sound', errors);
        _asString(lesson['title'], '$lid.title', errors);
        _asString(lesson['icon'], '$lid.icon', errors);
        final quiz = lesson['quiz'];
        if (quiz != null) {
          final questions = _asList(quiz, '$lid.quiz', errors);
          if (questions != null) {
            lessonQuizCount += questions.length;
            for (var qi = 0; qi < questions.length; qi++) {
              final qwhere = '$lid.quiz[$qi]';
              final q = _asMap(questions[qi], qwhere, errors);
              if (q == null) continue;
              _asString(q['q'], '$qwhere.q', errors);
              _asString(q['say'], '$qwhere.say', errors);
              final opts = _asList(q['opts'], '$qwhere.opts', errors);
              final a = _asInt(q['a'], '$qwhere.a', errors);
              if (opts != null) {
                // Ver cabecera: 10 preguntas reales tienen 2 opciones.
                if (opts.length < 2 || opts.length > 3) {
                  errors.add(
                    '$qwhere.opts: se esperaban 2 o 3 opciones, hay ${opts.length}',
                  );
                }
                if (a != null && (a < 0 || a >= opts.length)) {
                  errors.add(
                    '$qwhere.a: $a fuera de rango (0..${opts.length - 1})',
                  );
                }
              }
            }
          }
        }
      }
    }
  }
  if (lessonCount != 50) {
    errors.add('lecciones: se esperaban 50, hay $lessonCount');
  }
  if (lessonQuizCount != 76) {
    errors.add(
      'preguntas quiz de lección: se esperaban 76, hay $lessonQuizCount',
    );
  }

  // --- Historias y radio ----------------------------------------------------
  _validateDialogues(
    _asList(json['stories'], 'stories', errors),
    'stories',
    's',
    12,
    errors,
  );
  _validateDialogues(
    _asList(json['radio'], 'radio', errors),
    'radio',
    'r',
    8,
    errors,
  );

  // --- Modismos ---------------------------------------------------------------
  final idioms = _asList(json['idioms'], 'idioms', errors);
  if (idioms != null) {
    if (idioms.length != 101) {
      errors.add('idioms: se esperaban 101, hay ${idioms.length}');
    }
    for (var i = 0; i < idioms.length; i++) {
      final where = 'idioms[$i]';
      final idiom = _asMap(idioms[i], where, errors);
      if (idiom == null) continue;
      if (idiom['index'] != i) {
        errors.add('$where.index: se esperaba $i, es ${idiom['index']}');
      }
      _asString(idiom['en'], '$where.en', errors);
      _asString(idiom['es'], '$where.es', errors);
      _asString(idiom['exEn'], '$where.exEn', errors);
      _asString(idiom['exEs'], '$where.exEs', errors);
      final reg = idiom['reg'];
      if (reg != 'idiom' && reg != 'slang') {
        errors.add('$where.reg: valor no válido ($reg)');
      }
    }
  }

  // --- Diagramas y guías de boca ---------------------------------------------
  final mouths = _asMap(json['mouths'], 'mouths', errors);
  if (mouths != null) {
    if (mouths.length != 18) {
      errors.add('mouths: se esperaban 18 lecciones, hay ${mouths.length}');
    }
    for (final entry in mouths.entries) {
      if (!lessonIds.contains(entry.key)) {
        errors.add('mouths: clave ${entry.key} no es una lección');
      }
      final diagrams = _asList(entry.value, 'mouths.${entry.key}', errors);
      if (diagrams == null) continue;
      for (var di = 0; di < diagrams.length; di++) {
        final where = 'mouths.${entry.key}[$di]';
        final d = _asMap(diagrams[di], where, errors);
        if (d == null) continue;
        _asString(d['t'], '$where.t', errors);
        _asString(d['lips'], '$where.lips', errors);
        if (!_isNum(d['o'])) errors.add('$where.o: se esperaba un número');
        final v = d['v'];
        if (v is! int || (v != 0 && v != 1)) {
          errors.add('$where.v: se esperaba 0 o 1');
        }
        _asString(d['cap'], '$where.cap', errors);
        final air = d['air'];
        if (air != null && air is! int) {
          errors.add('$where.air: se esperaba un entero');
        }
      }
    }
  }
  final guides = _asMap(json['mouthGuides'], 'mouthGuides', errors);
  if (guides != null) {
    const expectedKeys = {'th', 'v', 'r', 'l', 'sh'};
    if (guides.length != expectedKeys.length ||
        !expectedKeys.every(guides.containsKey)) {
      errors.add('mouthGuides: se esperaban las claves th, v, r, l, sh');
    }
    for (final entry in guides.entries) {
      final where = 'mouthGuides.${entry.key}';
      final g = _asMap(entry.value, where, errors);
      if (g == null) continue;
      _asString(g['title'], '$where.title', errors);
      _asString(g['expl'], '$where.expl', errors);
      final words = _asList(g['words'], '$where.words', errors);
      if (words != null && words.length != 5) {
        errors.add('$where.words: se esperaban 5 palabras');
      }
      final config = _asMap(g['config'], '$where.config', errors);
      if (config != null) {
        _asString(config['t'], '$where.config.t', errors);
        _asString(config['lips'], '$where.config.lips', errors);
        if (!_isNum(config['o'])) {
          errors.add('$where.config.o: se esperaba un número');
        }
        final v = config['v'];
        if (v is! int || (v != 0 && v != 1)) {
          errors.add('$where.config.v: se esperaba 0 o 1');
        }
        final air = config['air'];
        if (air != null && air is! int) {
          errors.add('$where.config.air: se esperaba un entero');
        }
      }
    }
  }

  return errors;
}

void _validateDialogues(
  List<dynamic>? items,
  String field,
  String prefix,
  int expected,
  List<String> errors,
) {
  if (items == null) return;
  if (items.length != expected) {
    errors.add('$field: se esperaban $expected, hay ${items.length}');
  }
  for (var i = 0; i < items.length; i++) {
    final where = '$field[$i]';
    final item = _asMap(items[i], where, errors);
    if (item == null) continue;
    final id = item['id'];
    if (id is! String || id.isEmpty) {
      errors.add('$where.id: falta o vacío');
      continue;
    }
    if (id != '$prefix${i + 1}') {
      errors.add('$where.id: se esperaba $prefix${i + 1}, es $id');
    }
    if (field == 'stories') {
      final level = item['level'];
      if (level != 'A1' && level != 'A2' && level != 'B1' && level != 'B2') {
        errors.add('$where.level: valor no válido ($level)');
      }
    }
    if (field == 'radio') {
      final mins = _asInt(item['mins'], '$where.mins', errors);
      if (mins != null && mins <= 0) {
        errors.add('$where.mins: se esperaba un entero positivo');
      }
    }
    _asString(item['title'], '$where.title', errors);
    _asString(item['icon'], '$where.icon', errors);
    _asString(item['desc'], '$where.desc', errors);
    final lines = _asList(item['lines'], '$where.lines', errors);
    if (lines != null) {
      for (var li = 0; li < lines.length; li++) {
        final line = lines[li];
        if (line is! List || line.length != 3) {
          errors.add('$where.lines[$li]: se esperaban 3 elementos');
        } else if (line[0] != 'A' && line[0] != 'B') {
          errors.add('$where.lines[$li]: personaje no válido (${line[0]})');
        }
      }
    }
    final qs = _asList(item['qs'], '$where.qs', errors);
    if (qs != null) {
      if (qs.length != 3) {
        errors.add('$where.qs: se esperaban 3 preguntas, hay ${qs.length}');
      }
      for (var qi = 0; qi < qs.length; qi++) {
        final qwhere = '$where.qs[$qi]';
        final q = _asMap(qs[qi], qwhere, errors);
        if (q == null) continue;
        _asString(q['q'], '$qwhere.q', errors);
        _asString(q['qes'], '$qwhere.qes', errors);
        final opts = _asList(q['opts'], '$qwhere.opts', errors);
        final a = _asInt(q['a'], '$qwhere.a', errors);
        if (opts != null && opts.length != 3) {
          errors.add(
            '$qwhere.opts: se esperaban 3 opciones, hay ${opts.length}',
          );
        }
        if (a != null && (a < 0 || a > 2)) {
          errors.add('$qwhere.a: $a fuera de rango (0..2)');
        }
      }
    }
  }
}
