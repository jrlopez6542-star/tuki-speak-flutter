// Construcción de la cola de ejercicios de una lección.
//
// Port DETERMINISTA de `buildLesson` (`src/lessons.js:22-52`) y
// `buildVocabLesson` (`src/ui.js:1234-1251`). La PWA usa `shuffle`/`pick`
// (azar); aquí el orden es fijo y reproducible: F1 barajará la cola al
// iniciar la lección. La secuencia de kinds y la estructura de cada paso
// son las mismas que en la PWA.
//
// F0 solo entrega la función pura + tests; el motor de lección es F1.
// No importa nada de `lesson/domain` (otro agente): trabaja sobre el mapa
// JSON de la lección (`Map<String, dynamic>`, tal como sale de
// `assets/content/course.json`).
//
// Kinds (los mismos de `EX_TYPE_LABEL`, `src/lessons.js:107`):
// `learn`, `pick`, `quiz`, `order`, `ltype`, `speak`, `saypair`, `shadow`,
// `dialog`.
//
// Modos:
// - `'lesson'`: lección normal (empieza con `learn`).
// - `'practice'`: práctica (sin `learn`; un `speak` extra al final en
//   fonética y vocabulario, como en la PWA).

/// Un paso de la cola: su tipo y sus datos (siempre incluyen `lessonId`).
class QueueItem {
  /// Tipo de ejercicio (`learn`, `pick`, `quiz`, `order`, `ltype`,
  /// `speak`, `saypair`, `shadow`, `dialog`).
  final String kind;

  /// Datos del paso (texto, opciones, pares, etc.). Siempre con `lessonId`.
  final Map<String, dynamic> data;

  const QueueItem({required this.kind, required this.data});

  @override
  String toString() => 'QueueItem($kind, $data)';
}

// ---------------------------------------------------------------------------
// Lectura defensiva del mapa JSON (nunca lanza por un campo ausente: el
// paso que no se puede construir se omite; el contenido válido de F0
// siempre tiene los campos que cada tipo necesita).
// ---------------------------------------------------------------------------

List<List<String>> _pairsOf(Map<String, dynamic> json, String key) {
  final raw = json[key];
  if (raw is! List) return const <List<String>>[];
  return raw
      .whereType<List>()
      .map((e) => e.map((x) => x.toString()).toList())
      .toList();
}

List<Map<String, dynamic>> _mapsOf(Map<String, dynamic> json, String key) {
  final raw = json[key];
  if (raw is! List) return const <Map<String, dynamic>>[];
  return raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
}

/// Orden estable por longitud del inglés (índice 1), como los `.sort()` de
/// la PWA sobre `aLines`/`bLines` (con desempate por posición original).
List<List<String>> _byLength(List<List<String>> lines) {
  final indexed = lines.indexed.toList();
  indexed.sort((a, b) {
    final byLen = a.$2[1].length.compareTo(b.$2[1].length);
    return byLen != 0 ? byLen : a.$1.compareTo(b.$1);
  });
  return indexed.map((e) => e.$2).toList();
}

/// Construye la cola de ejercicios de la lección [lessonJson].
///
/// [lessonJson] es el mapa de una lección de `assets/content/course.json`
/// (con `id`, `type`, `ex`, `sents`, `pairs`, `quiz`, `lines`, `items`).
/// [mode] es `'lesson'` (por defecto) o `'practice'`.
List<QueueItem> buildQueue(
  Map<String, dynamic> lessonJson, {
  String mode = 'lesson',
}) {
  final id = lessonJson['id']?.toString() ?? '';
  final type = lessonJson['type']?.toString();
  if (type == 'dialog') return _dialogQueue(lessonJson, id, mode);
  if (type == 'vocab') return _vocabQueue(lessonJson, id, mode);
  return _phoneticQueue(lessonJson, id, mode);
}

// --- Fonética (sin `type`) — `src/lessons.js:39-52` -------------------------

List<QueueItem> _phoneticQueue(
  Map<String, dynamic> lessonJson,
  String id,
  String mode,
) {
  final pairs = _pairsOf(lessonJson, 'pairs');
  final quiz = _mapsOf(lessonJson, 'quiz');
  final ex = _pairsOf(lessonJson, 'ex');
  final sents = _pairsOf(lessonJson, 'sents');
  final pool = sents.map((s) => s[0]).toList();
  final out = <QueueItem>[];

  QueueItem? ear(int i) {
    if (pairs.isNotEmpty) {
      return QueueItem(
        kind: 'pick',
        data: {'lessonId': id, 'pair': pairs[i % pairs.length], 'side': 0},
      );
    }
    if (quiz.isNotEmpty) {
      return QueueItem(
        kind: 'quiz',
        data: {'lessonId': id, 'question': quiz[i % quiz.length]},
      );
    }
    return null;
  }

  QueueItem? sayPair(int i) {
    if (pairs.isNotEmpty) {
      return QueueItem(
        kind: 'saypair',
        data: {'lessonId': id, 'pair': pairs[i % pairs.length], 'side': 0},
      );
    }
    return ear(i);
  }

  void speakWord(int i) {
    if (i < ex.length) {
      out.add(
        QueueItem(
          kind: 'speak',
          data: {
            'lessonId': id,
            'variant': 'word',
            'text': ex[i][0],
            'es': ex[i][1],
          },
        ),
      );
    }
  }

  void speakSentence(int i) {
    if (i < sents.length) {
      out.add(
        QueueItem(
          kind: 'speak',
          data: {
            'lessonId': id,
            'variant': 'sentence',
            'text': sents[i][0],
            'es': sents[i][1],
          },
        ),
      );
    }
  }

  if (mode == 'lesson') {
    out.add(QueueItem(kind: 'learn', data: {'lessonId': id}));
  }
  for (final item in [ear(0), ear(1)]) {
    if (item != null) out.add(item);
  }
  speakWord(0);
  final sp2 = sayPair(2);
  if (sp2 != null) out.add(sp2);
  speakWord(1);
  speakSentence(0);
  if (sents.length > 1) {
    out.add(
      QueueItem(
        kind: 'order',
        data: {
          'lessonId': id,
          'text': sents[1][0],
          'es': sents[1][1],
          'pool': pool,
        },
      ),
    );
  }
  if (sents.length > 2) {
    out.add(
      QueueItem(
        kind: 'shadow',
        data: {'lessonId': id, 'text': sents[2][0], 'es': sents[2][1]},
      ),
    );
  }
  final sp3 = sayPair(3);
  if (sp3 != null) out.add(sp3);
  if (mode != 'lesson') speakWord(2);
  return out;
}

// --- Diálogo — `src/lessons.js:25-38` ----------------------------------------

List<QueueItem> _dialogQueue(
  Map<String, dynamic> lessonJson,
  String id,
  String mode,
) {
  final lines = _pairsOf(lessonJson, 'lines');
  final out = <QueueItem>[];
  if (mode == 'lesson') {
    out.add(QueueItem(kind: 'learn', data: {'lessonId': id}));
  }
  final bIdx = <int>[];
  for (var i = 0; i < lines.length; i++) {
    if (lines[i].isNotEmpty && lines[i][0] == 'B') bIdx.add(i);
  }
  // A-lines sin la primera, de más corta a más larga; B-lines igual.
  final aLines = _byLength(
    lines.where((x) => x.isNotEmpty && x[0] == 'A').skip(1).toList(),
  );
  final bLines = _byLength(
    lines.where((x) => x.isNotEmpty && x[0] == 'B').toList(),
  );
  for (var k = 0; k < bIdx.length; k++) {
    out.add(
      QueueItem(kind: 'dialog', data: {'lessonId': id, 'lineIndex': bIdx[k]}),
    );
    if (k == 1 && aLines.isNotEmpty) {
      out.add(
        QueueItem(
          kind: 'ltype',
          data: {'lessonId': id, 'text': aLines[0][1], 'es': aLines[0][2]},
        ),
      );
    }
    if (k == 2 && bLines.isNotEmpty) {
      out.add(
        QueueItem(
          kind: 'order',
          data: {
            'lessonId': id,
            'text': bLines[0][1],
            'es': bLines[0][2],
            'pool': lines.map((x) => x[1]).toList(),
          },
        ),
      );
    }
  }
  // Shadowing: la más corta de las 3 A-lines más cortas (= aLines[0]).
  if (aLines.isNotEmpty) {
    out.add(
      QueueItem(
        kind: 'shadow',
        data: {'lessonId': id, 'text': aLines[0][1], 'es': aLines[0][2]},
      ),
    );
  }
  return out;
}

// --- Vocabulario — `src/ui.js:1234-1251` -------------------------------------

List<QueueItem> _vocabQueue(
  Map<String, dynamic> lessonJson,
  String id,
  String mode,
) {
  final items = _pairsOf(lessonJson, 'items');
  final out = <QueueItem>[];

  QueueItem? meaningQ(List<String> it) {
    if (it.length < 4) return null;
    final others = items.where((x) => x != it).map((x) => x[1]).toList();
    final opts = <String>[it[1]];
    if (it.length > 4) opts.add(it[4]);
    opts.addAll(others);
    final dedup = <String>[];
    for (final o in opts) {
      if (!dedup.contains(o)) dedup.add(o);
    }
    return QueueItem(
      kind: 'quiz',
      data: {
        'lessonId': id,
        'item': it,
        'question': '¿Qué significa «${it[0]}»?',
        'options': dedup.take(3).toList(),
        'answer': 0,
        'explanation':
            '«${it[0]}» = ${it[1]}.'
            '${it.length > 4 ? ' Ojo: NO significa «${it[4]}».' : ''}'
            ' Ej.: ${it[2]}',
      },
    );
  }

  QueueItem? enQ(List<String> it) {
    if (it.length < 4) return null;
    final opts = <String>[it[0]];
    opts.addAll(items.where((x) => x != it).map((x) => x[0]).take(2));
    return QueueItem(
      kind: 'quiz',
      data: {
        'lessonId': id,
        'item': it,
        'question': '¿Cómo se dice «${it[1]}» en inglés?',
        'options': opts,
        'answer': 0,
        'explanation': '${it[0]} — ${it[2]}',
      },
    );
  }

  void speakWord(int i) {
    if (i < items.length && items[i].length >= 2) {
      out.add(
        QueueItem(
          kind: 'speak',
          data: {
            'lessonId': id,
            'variant': 'word',
            'text': items[i][0],
            'es': items[i][1],
          },
        ),
      );
    }
  }

  void speakSentence(int i) {
    if (i < items.length && items[i].length >= 4) {
      out.add(
        QueueItem(
          kind: 'speak',
          data: {
            'lessonId': id,
            'variant': 'sentence',
            'text': items[i][2],
            'es': items[i][3],
          },
        ),
      );
    }
  }

  if (mode == 'lesson') {
    out.add(QueueItem(kind: 'learn', data: {'lessonId': id}));
  }
  for (final item in [
    items.isNotEmpty ? meaningQ(items[0]) : null,
    items.length > 1 ? meaningQ(items[1]) : null,
  ]) {
    if (item != null) out.add(item);
  }
  speakWord(0);
  if (items.length > 2) {
    final q = enQ(items[2]);
    if (q != null) out.add(q);
  }
  speakSentence(1);
  if (items.length > 3 && items[3].length >= 4) {
    out.add(
      QueueItem(
        kind: 'order',
        data: {
          'lessonId': id,
          'text': items[3][2],
          'es': items[3][3],
          'pool': items.map((x) => x[2]).toList(),
        },
      ),
    );
  }
  if (items.length > 4 && items[4].length >= 4) {
    out.add(
      QueueItem(
        kind: 'shadow',
        data: {'lessonId': id, 'text': items[4][2], 'es': items[4][3]},
      ),
    );
  }
  if (items.length > 5) {
    final q = meaningQ(items[5]);
    if (q != null) out.add(q);
  }
  if (mode != 'lesson') speakWord(5);
  return out;
}
