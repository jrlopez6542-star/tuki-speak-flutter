// Port puro de `scoreSpeech` + `simScore` + `align` + `normText`
// (PWA: `src/utils.js:39-88`, repo `tuki-temas-globales`, main `6c96a03c`).
//
// DOMINIO PURO: sin imports de Flutter, sin micrófono, sin plataforma.
// La puntuación de voz de F1 es por transcripción (como el fallback
// WebSR de la PWA), no fonética; Azure es F3 (D-06).
//
// Umbral de aprobado: 75 (defecto de la PWA, `src/state.js:16`,
// `settings.threshold`; en F1 es fijo 75, sin pantalla de Ajustes).
// Colores por palabra (`colorOf`, `utils.js:73`): verde >= 0.85,
// amarillo >= 0.4, rojo < 0.4. Aquí se exponen como [WordColor] del
// dominio; el mapeo a colores de UI lo hace el widget en I-F1-06.
//
// Diferencias declaradas respecto al JS (no silenciosas):
// - Dart no tiene `String.normalize('NFD')`: las tildes se quitan con
//   una tabla explícita de letras latinas precompuestas ([_diacritics]).
//   Un carácter que en JS tampoco se descompone (p. ej. `ß`, `æ`) cae
//   igual en el filtro `[^a-z0-9' ]`, como en el original.
// - `scoreSpeech` con `alternatives` vacía devuelve 0 (el JS lanzaría
//   al leer `alts[0]`); una escucha sin alternativas no es un intento
//   puntuable, es `no-speech` (lo distingue `SpeechStt`).

import 'dart:math' as math;

/// Umbral de aprobado de voz (PWA `settings.threshold`, defecto 75).
const int speechPassThreshold = 75;

/// Una hipótesis del reconocedor: texto + confianza 0..1 (`-1` = no
/// disponible, `speech_to_text` 7.5.0).
class SpeechAlternative {
  const SpeechAlternative({required this.transcript, this.confidence = -1});

  /// Texto transcrito de esta alternativa.
  final String transcript;

  /// Confianza 0..1; `-1` si el reconocedor no la proporciona.
  final double confidence;
}

/// Color de una palabra puntuada (`colorOf`, `utils.js:73`).
enum WordColor {
  /// Puntaje >= 0.85: bien pronunciada.
  green,

  /// Puntaje >= 0.4: dudosa.
  yellow,

  /// Puntaje < 0.4: repetir.
  red,
}

/// Puntaje de una palabra del objetivo (`words[]` de `scoreSpeech`).
class WordScore {
  const WordScore({
    required this.token,
    required this.score,
    required this.color,
    required this.heard,
  });

  /// Palabra del objetivo tal como se muestra (con su puntuación).
  final String token;

  /// Puntaje 0..1 de esta palabra (mínimo de sus partes normalizadas).
  final double score;

  /// Color derivado de [score] (`colorOf`).
  final WordColor color;

  /// Lo que el reconocedor oyó en esa posición (puede ser '').
  final String heard;
}

/// Resultado de puntuar un intento de voz (`scoreSpeech`).
class SpeechScore {
  const SpeechScore({
    required this.pct,
    required this.words,
    required this.heard,
    required this.confidence,
    required this.alternatives,
  });

  /// Puntaje total 0..100 (redondeado, con tope 0..100).
  final int pct;

  /// Puntaje por palabra del objetivo, en orden.
  final List<WordScore> words;

  /// Transcripción de la mejor alternativa (la primera).
  final String heard;

  /// Confianza de la mejor alternativa (`-1` si no disponible).
  final double confidence;

  /// Todas las alternativas recibidas (la primera es la mejor).
  final List<SpeechAlternative> alternatives;

  /// Aprobado: `pct >= 75` (umbral de la PWA).
  bool get pass => pct >= speechPassThreshold;
}

/// `simScore` (`utils.js:72`): 1 idéntica, 0.6 si >= 0.8, 0.2 si > 0.
double simScore(double similarity) {
  if (similarity >= 1) return 1;
  if (similarity >= 0.8) return 0.6;
  if (similarity > 0) return 0.2;
  return 0;
}

/// `colorOf` (`utils.js:73`).
WordColor colorOf(double score) {
  if (score >= 0.85) return WordColor.green;
  if (score >= 0.4) return WordColor.yellow;
  return WordColor.red;
}

// ---- Normalización (`normText`, `utils.js:39-56`) ----

const List<String> _ones = [
  'zero',
  'one',
  'two',
  'three',
  'four',
  'five',
  'six',
  'seven',
  'eight',
  'nine',
  'ten',
  'eleven',
  'twelve',
  'thirteen',
  'fourteen',
  'fifteen',
  'sixteen',
  'seventeen',
  'eighteen',
  'nineteen',
];

const List<String> _tens = [
  '',
  '',
  'twenty',
  'thirty',
  'forty',
  'fifty',
  'sixty',
  'seventy',
  'eighty',
  'ninety',
];

/// Ordinales 1..31 (`ORD`, `utils.js:37`); índice 0 sin uso.
const List<String?> _ordinals = [
  null,
  'first',
  'second',
  'third',
  'fourth',
  'fifth',
  'sixth',
  'seventh',
  'eighth',
  'ninth',
  'tenth',
  'eleventh',
  'twelfth',
  'thirteenth',
  'fourteenth',
  'fifteenth',
  'sixteenth',
  'seventeenth',
  'eighteenth',
  'nineteenth',
  'twentieth',
  'twenty first',
  'twenty second',
  'twenty third',
  'twenty fourth',
  'twenty fifth',
  'twenty sixth',
  'twenty seventh',
  'twenty eighth',
  'twenty ninth',
  'thirtieth',
  'thirty first',
];

const Map<String, String> _contractions = {
  "i'm": 'i am',
  "you're": 'you are',
  "we're": 'we are',
  "they're": 'they are',
  "he's": 'he is',
  "she's": 'she is',
  "it's": 'it is',
  "that's": 'that is',
  "what's": 'what is',
  "where's": 'where is',
  "there's": 'there is',
  "here's": 'here is',
  "how's": 'how is',
  "let's": 'let us',
  "i'll": 'i will',
  "you'll": 'you will',
  "we'll": 'we will',
  "they'll": 'they will',
  "i'd": 'i would',
  "you'd": 'you would',
  "we'd": 'we would',
  "i've": 'i have',
  "you've": 'you have',
  "we've": 'we have',
  "don't": 'do not',
  "doesn't": 'does not',
  "didn't": 'did not',
  "can't": 'can not',
  "cannot": 'can not',
  "won't": 'will not',
  "isn't": 'is not',
  "aren't": 'are not',
  "wasn't": 'was not',
  "weren't": 'were not',
  "haven't": 'have not',
  "hasn't": 'has not',
  "couldn't": 'could not',
  "wouldn't": 'would not',
  "shouldn't": 'should not',
};

/// Letras latinas precompuestas → base (sustituto de `normalize('NFD')`
/// + quitar marcas combinantes; ver cabecera del archivo).
const Map<String, String> _diacritics = {
  'à': 'a',
  'á': 'a',
  'â': 'a',
  'ã': 'a',
  'ä': 'a',
  'å': 'a',
  'ā': 'a',
  'ă': 'a',
  'ą': 'a',
  'ç': 'c',
  'è': 'e',
  'é': 'e',
  'ê': 'e',
  'ë': 'e',
  'ē': 'e',
  'ĕ': 'e',
  'ė': 'e',
  'ę': 'e',
  'ě': 'e',
  'ì': 'i',
  'í': 'i',
  'î': 'i',
  'ï': 'i',
  'ĩ': 'i',
  'ī': 'i',
  'ĭ': 'i',
  'į': 'i',
  'ñ': 'n',
  'ò': 'o',
  'ó': 'o',
  'ô': 'o',
  'õ': 'o',
  'ö': 'o',
  'ø': 'o',
  'ō': 'o',
  'ŏ': 'o',
  'ő': 'o',
  'ù': 'u',
  'ú': 'u',
  'û': 'u',
  'ü': 'u',
  'ũ': 'u',
  'ū': 'u',
  'ŭ': 'u',
  'ů': 'u',
  'ű': 'u',
  'ų': 'u',
  'ý': 'y',
  'ÿ': 'y',
};

String _stripDiacritics(String s) {
  final buffer = StringBuffer();
  for (final rune in s.runes) {
    final ch = String.fromCharCode(rune);
    buffer.write(_diacritics[ch] ?? ch);
  }
  return buffer.toString();
}

/// `numWords` (`utils.js:38`): número → palabras en inglés.
String numWords(int n) {
  if (n < 20) return _ones[n];
  if (n < 100) {
    return _tens[n ~/ 10] + (n % 10 != 0 ? ' ${_ones[n % 10]}' : '');
  }
  if (n < 1000) {
    return '${_ones[n ~/ 100]} hundred'
        '${n % 100 != 0 ? ' ${numWords(n % 100)}' : ''}';
  }
  return '$n';
}

/// `normText` (`utils.js:39-56`): minúsculas, sin tildes, contracciones
/// expandidas, números/años/horas a palabras, sin puntuación.
List<String> normText(String s) {
  var text = _stripDiacritics(s.toLowerCase());
  text = text.replaceAll(RegExp("[’‘`´]"), "'");
  text = text.replaceAllMapped(
    RegExp(r'\$(\d+)\.(\d\d)\b'),
    (m) => '${numWords(int.parse(m[1]!))} ${numWords(int.parse(m[2]!))}',
  );
  text = text.replaceAllMapped(RegExp(r'\$(\d+)'), (m) => '${m[1]} dollars');
  text = text.replaceAllMapped(
    RegExp(r'\b(\d{1,2})(st|nd|rd|th)\b'),
    (m) => _ordinals[int.parse(m[1]!)] ?? m[0]!,
  );
  text = text.replaceAllMapped(RegExp(r'\b(19|20)(\d\d)\b'), (m) {
    final a = m[1]!;
    final b = int.parse(m[2]!);
    if (a == '20' && b < 10) {
      return 'two thousand${b != 0 ? ' ${_ones[b]}' : ''}';
    }
    return '${numWords(int.parse(a))} '
        '${b < 10 ? (b != 0 ? 'oh ${_ones[b]}' : 'hundred') : numWords(b)}';
  });
  text = text.replaceAllMapped(RegExp(r'\b(\d{1,2}):(\d{2})\b'), (m) {
    final mm = m[2]!;
    return numWords(int.parse(m[1]!)) +
        (mm == '00' ? '' : ' ${numWords(int.parse(mm))}');
  });
  text = text.replaceAllMapped(
    RegExp(r'\b\d{1,3}\b'),
    (m) => numWords(int.parse(m[0]!)),
  );
  text = text.replaceAll(RegExp(r'[-–—/]'), ' ');
  text = text.replaceAll(RegExp(r"[^a-z0-9' ]"), ' ');
  return text
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .expand((w) {
        final stripped = w.replaceAll(RegExp(r"^'+|'+$"), '');
        return (_contractions[stripped] ?? stripped).split(' ');
      })
      .where((w) => w.isNotEmpty)
      .map((w) => {'ok': 'okay', 'mr': 'mister', 'ms': 'miss'}[w] ?? w)
      .toList();
}

// ---- Alineación (`lev`, `charSim`, `align`, `utils.js:57-71`) ----

/// Distancia de Levenshtein entre dos palabras (`lev`).
int lev(String a, String b) {
  final m = a.length;
  final n = b.length;
  if (m == 0) return n;
  if (n == 0) return m;
  var prev = List<int>.generate(n + 1, (j) => j);
  for (var i = 1; i <= m; i++) {
    final cur = <int>[i];
    for (var j = 1; j <= n; j++) {
      cur.add(
        math.min(
          math.min(prev[j] + 1, cur[j - 1] + 1),
          prev[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1),
        ),
      );
    }
    prev = cur;
  }
  return prev[n];
}

/// Similitud de caracteres 0..1 (`charSim`).
double charSim(String a, String b) =>
    1 - lev(a, b) / math.max(math.max(a.length, b.length), 1);

/// Una palabra objetivo alineada con lo oído (`align().res[]`).
class AlignedWord {
  const AlignedWord({required this.heard, required this.similarity});

  /// Palabra oída en esa posición (`null` si el objetivo no se oyó).
  final String? heard;

  /// Similitud 0..1 con la palabra objetivo (1 = idéntica).
  final double similarity;
}

/// Resultado de `align`: una entrada por palabra objetivo + extras.
class Alignment {
  const Alignment({required this.res, required this.extra});

  /// Alineación por palabra objetivo, en orden.
  final List<AlignedWord> res;

  /// Palabras oídas de más (`max(0, oídas - objetivo)`).
  final int extra;
}

/// Alineación palabra por palabra entre objetivo [target] y oído [heard]
/// (`align`, `utils.js:63-71`). Sustitución, borrado e inserción cuestan
/// 1; sustituir por una palabra parecida cuesta menos
/// (`1 - charSim * 0.6`). En empates gana sustitución, luego borrado,
/// luego inserción (igual que el `sort` estable del JS).
Alignment align(List<String> target, List<String> heard) {
  final n = target.length;
  final m = heard.length;
  final dist = List<List<double>>.generate(
    n + 1,
    (_) => List<double>.filled(m + 1, 0),
  );
  final back = List<List<String>>.generate(
    n + 1,
    (_) => List<String>.filled(m + 1, ''),
  );
  for (var i = 0; i <= n; i++) {
    for (var j = 0; j <= m; j++) {
      if (i == 0) {
        dist[i][j] = j.toDouble();
        back[i][j] = 'I';
        continue;
      }
      if (j == 0) {
        dist[i][j] = i.toDouble();
        back[i][j] = 'D';
        continue;
      }
      final subCost = target[i - 1] == heard[j - 1]
          ? 0.0
          : 1 - charSim(target[i - 1], heard[j - 1]) * 0.6;
      // Orden S, D, I: el primer mínimo gana (empates como en el JS).
      final options = [
        (dist[i - 1][j - 1] + subCost, 'S'),
        (dist[i - 1][j] + 1, 'D'),
        (dist[i][j - 1] + 1, 'I'),
      ];
      var best = options[0];
      for (final option in options.skip(1)) {
        if (option.$1 < best.$1) best = option;
      }
      dist[i][j] = best.$1;
      back[i][j] = best.$2;
    }
  }
  final res = List<AlignedWord?>.filled(n, null);
  var i = n;
  var j = m;
  while (i > 0 || j > 0) {
    final b = back[i][j];
    if (b == 'S') {
      res[i - 1] = AlignedWord(
        heard: heard[j - 1],
        similarity: target[i - 1] == heard[j - 1]
            ? 1
            : charSim(target[i - 1], heard[j - 1]),
      );
      i--;
      j--;
    } else if (b == 'D') {
      res[i - 1] = const AlignedWord(heard: null, similarity: 0);
      i--;
    } else {
      j--;
    }
  }
  return Alignment(
    res: res
        .map((r) => r ?? const AlignedWord(heard: null, similarity: 0))
        .toList(),
    extra: math.max(0, m - n),
  );
}

// ---- Puntuación (`scoreSpeech`, `utils.js:75-88`) ----

/// Evalúa un intento de voz contra [target] con las [alternatives] del
/// reconocedor (la primera es la mejor).
///
/// - Alineación palabra por palabra (`simScore`: 1 idéntica, 0.6 si
///   >= 0.8, 0.2 si > 0, 0 si nada).
/// - Si una alternativa secundaria acierta una palabra que la primera
///   falló, esa palabra sube a 0.75.
/// - `total = media(palabras) - min(0.15, extras * 0.05)`.
/// - Escalado por confianza: `total *= 0.75 + 0.25 * min(1, conf / 0.9)`;
///   si la confianza es `-1` (o 0), el factor es 1.0 (sin descuento).
/// - `pct = round(clamp(total, 0, 1) * 100)`; `pass = pct >= 75`.
SpeechScore scoreSpeech(String target, List<SpeechAlternative> alternatives) {
  final display = target
      .split(RegExp(r'\s+'))
      .where((tok) => tok.isNotEmpty)
      .map((tok) => (tok: tok, parts: normText(tok)))
      .toList();
  final t = display.expand((d) => d.parts).toList();

  if (alternatives.isEmpty) {
    return SpeechScore(
      pct: 0,
      words: display
          .map(
            (d) => WordScore(
              token: d.tok,
              score: 0,
              color: WordColor.red,
              heard: '',
            ),
          )
          .toList(),
      heard: '',
      confidence: -1,
      alternatives: const [],
    );
  }

  final perAlt = alternatives.map((a) {
    final h = normText(a.transcript);
    final al = align(t, h);
    return (
      alignment: al,
      scores: al.res.map((r) => simScore(r.similarity)).toList(),
      extra: al.extra,
    );
  }).toList();
  final top = perAlt[0];

  final scores = List<double>.generate(t.length, (k) {
    var s = top.scores[k];
    if (s < 1 && perAlt.skip(1).any((p) => p.scores[k] == 1)) {
      s = math.max(s, 0.75);
    }
    return s;
  });

  var k = 0;
  final words = display.map((d) {
    final sub = scores.sublist(k, k + d.parts.length);
    final heard = top.alignment.res
        .sublist(k, k + d.parts.length)
        .map((r) => r.heard)
        .whereType<String>()
        .where((h) => h.isNotEmpty)
        .join(' ');
    k += d.parts.length;
    final s = d.parts.isEmpty ? 1.0 : sub.reduce((a, b) => a < b ? a : b);
    return WordScore(token: d.tok, score: s, color: colorOf(s), heard: heard);
  }).toList();

  var total =
      (scores.isEmpty ? 0.0 : scores.reduce((a, b) => a + b) / scores.length) -
      math.min(0.15, top.extra * 0.05);
  final conf = alternatives[0].confidence;
  if (conf > 0) {
    total *= 0.75 + 0.25 * math.min(1, conf / 0.9);
  }
  final pct = ((total.clamp(0.0, 1.0)) * 100).round();
  return SpeechScore(
    pct: pct,
    words: words,
    heard: alternatives[0].transcript,
    confidence: conf,
    alternatives: alternatives,
  );
}
