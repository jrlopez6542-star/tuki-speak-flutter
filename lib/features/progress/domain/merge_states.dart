// Fusión nube ↔ local (`mergeStates`) de la PWA.
//
// Port EXACTO de la semántica EFECTIVA final, que es la cadena completa
// de envoltorios sobre la base (tuki-speak, main 6c96a03c):
//
// 1. Base: `mergeStates(a, b)` en `src/main.js:2302-2328`.
// 2. `_merge25` (`main.js:2365-2372`, v2.5): fusiona `tc`.
// 3. `_merge251` (`main.js:2479-2480`, v2.5.1): une `sumPending` (tope 10)
//    y pone `fix251 = 1`.
// 4. `_merge27` (`main.js:2504-2511`, v2.7): fusiona `pd`.
// 5. `_merge28` (`main.js:2539`, v2.8): aplica `sanitizeState(b)` ANTES
//    de toda la cadena — solo `b` se sanitiza, `a` se usa tal cual.
//    `sanitizeState` vive en `src/account.js:43-102` y `sanitizeSettings`
//    en `src/account.js:29-41`.
//
// Dos APIs:
// - [mergeStateMaps]: port exacto sobre mapas JSON. Es la que preserva
//   la regla de claves secretas de forma observable (las claves de `a`
//   sobreviven en el mapa resultante, como en JS).
// - [mergeStates]: envoltorio tipado sobre [UserProgress]. Como el modelo
//   nunca guarda claves secretas, esa regla es vacua en el envoltorio
//   (se documenta en su doc); el resto de reglas es idéntico.
//
// Regla de oro de la PWA: nunca se pierde progreso. `o` empieza como
// copia profunda de `a` y solo las claves listadas abajo se fusionan;
// todo lo demás (incluidas `coins`, `unitsDone`, `stories`, `radio`,
// `v`, `tukiSkin`, `placementFree`, `chatProfile` y cualquier clave
// desconocida de `b`) queda como esté en `a` — ver DIVERGENCIAS.
//
// DIVERGENCIAS (preflight §5.6 vs. código real, verificadas leyendo el
// código; el port sigue al CÓDIGO, no al preflight):
// 1. El preflight no menciona: vidas por `heartTs` mayor (no por
//    `hearts` mayor); `plans`/`challenges` con victoria de `a` por clave;
//    `hard`; `tc`; `sumPending`/`fix251`; `pd`; ni `sanitizeState(b)`.
// 2. `coins`, `unitsDone`, `stories`, `radio`, `v`, `tukiSkin`,
//    `placementFree` y `chatProfile` NO se fusionan: la base no los toca
//    y quedan como estén en `a` (local). El preflight no lo dice.
// 3. `azureRegion` NO está en `SECRET_KEYS` (`main.js:2283`); solo está
//    en `LOCK_FIELDS` (`account.js:75`). Con `b.mt` mayor, `azureRegion`
//    puede venir de `b`. Solo `geminiKey`/`openaiKey`/`azureKey` son
//    siempre del lado local.
// 4. `sanitizeState(b)` tiene dos efectos destructivos reales:
//    - `placement` objeto (`{date, start, score}`, `ui.js:1423`) se
//      convierte a `null`: solo sobrevive si es cadena (`'skipped'`).
//      (`account.js:57`).
//    - Las entradas de `plans` (que en la PWA son `1`, `main.js:1708`)
//      se borran por no ser objetos (`account.js:69`). Al fusionar, los
//      planes remotos se pierden; solo sobreviven los locales.
// 5. El `Set` de `ts` de `_merge251` (`main.js:2480`) es código muerto en
//    JS (se calcula y nunca se usa); no se porta.
// 6. `mt` es de nivel superior en `S` (no `settings.mt`): lo actualiza
//    `save()` cuando cambia la firma de ajustes (`main.js:2284-2286`).

import 'dart:convert';
import 'dart:math' as math;

import 'user_progress.dart';

/// `SECRET_KEYS` (`src/main.js:2283`): las únicas claves que `mergeStates`
/// conserva siempre del lado local (`a`).
const List<String> mergeSecretKeys = <String>[
  'geminiKey',
  'openaiKey',
  'azureKey',
];

/// `LOCK_FIELDS` (`src/account.js:75`): claves del sobre cifrado.
/// OJO: `azureRegion` está aquí pero NO en `SECRET_KEYS`; ver DIVERGENCIAS.
const List<String> lockFieldKeys = <String>[
  'geminiKey',
  'openaiKey',
  'azureKey',
  'azureRegion',
];

/// Claves prohibidas como claves de objeto (`BAD_KEYS`, `src/state.js:14`).
const Set<String> _badKeys = <String>{'__proto__', 'prototype', 'constructor'};

/// `+x || 0` (`mergeStates`, `src/main.js:2303`): coerción numérica con 0
/// por defecto. Acepta num y cadenas numéricas; todo lo demás es 0.
double _num(dynamic x) {
  if (x is num) {
    return x.toDouble();
  }
  if (x is String) {
    return double.tryParse(x) ?? 0;
  }
  return 0;
}

/// `clampNum` (`src/account.js:28`): número finito acotado a ±1e15.
num _clampNum(dynamic x) {
  final n = _num(x);
  if (!n.isFinite) {
    return 0;
  }
  return n.clamp(-1e15, 1e15);
}

/// Verdad en sentido JS (`||`, `&&`, `if (…)`): `null`, `false`, 0, `''`
/// y `NaN` son falsos; todo lo demás (incluidos mapas y listas, incluso
/// vacíos) es verdadero.
bool _truthy(dynamic x) {
  if (x == null) {
    return false;
  }
  if (x is bool) {
    return x;
  }
  if (x is num) {
    return x != 0 && x.isFinite;
  }
  if (x is String) {
    return x.isNotEmpty;
  }
  return true;
}

Map<String, dynamic> _asMap(dynamic x) {
  if (x is Map) {
    return Map<String, dynamic>.from(x);
  }
  return <String, dynamic>{};
}

List<dynamic> _asList(dynamic x) {
  if (x is List) {
    return List<dynamic>.from(x);
  }
  return <dynamic>[];
}

dynamic _deepCopy(dynamic value) {
  if (value is Map) {
    return <String, dynamic>{
      for (final entry in value.entries)
        entry.key.toString(): _deepCopy(entry.value),
    };
  }
  if (value is List) {
    return value.map(_deepCopy).toList();
  }
  return value;
}

// ---------------------------------------------------------------------------
// sanitizeState / sanitizeSettings (src/account.js:29-102)
// ---------------------------------------------------------------------------

/// `deepClean` (`src/account.js:18-27`).
///
/// - Cadenas: recortadas a 4000 caracteres.
/// - Números no finitos: 0. Booleanos: tal cual.
/// - Profundidad > 10: el valor se descarta (solo afecta a objetos y
///   listas; los primitivos se devuelven antes de la comprobación).
/// - Listas: máx. 3000 elementos. Objetos: se saltan [BAD_KEYS] y claves
///   de más de 200 caracteres.
/// - Más de 250000 nodos: lanza [StateError] (igual que el `throw` de JS).
/// Devuelve `dropped: true` cuando el valor se descarta.
({dynamic value, bool dropped}) _deepClean(
  dynamic x,
  int depth,
  List<int> counter,
) {
  if (x == null) {
    return (value: null, dropped: false);
  }
  if (x is String) {
    return (value: x.length > 4000 ? x.substring(0, 4000) : x, dropped: false);
  }
  if (x is num) {
    return (value: x.isFinite ? x : 0, dropped: false);
  }
  if (x is bool) {
    return (value: x, dropped: false);
  }
  if (depth > 10) {
    return (value: null, dropped: true);
  }
  counter[0]++;
  if (counter[0] > 250000) {
    throw StateError('El progreso es demasiado grande o está dañado.');
  }
  if (x is List) {
    final out = <dynamic>[];
    for (var i = 0; i < x.length && i < 3000; i++) {
      final cleaned = _deepClean(x[i], depth + 1, counter);
      if (!cleaned.dropped) {
        out.add(cleaned.value);
      }
    }
    return (value: out, dropped: false);
  }
  if (x is Map) {
    final out = <String, dynamic>{};
    for (final entry in x.entries) {
      final key = entry.key.toString();
      if (_badKeys.contains(key) || key.length > 200) {
        continue;
      }
      final cleaned = _deepClean(entry.value, depth + 1, counter);
      if (!cleaned.dropped) {
        out[key] = cleaned.value;
      }
    }
    return (value: out, dropped: false);
  }
  return (value: null, dropped: true);
}

bool _sameJsType(dynamic value, dynamic def) {
  if (def is String) {
    return value is String;
  }
  if (def is num) {
    return value is num;
  }
  if (def is bool) {
    return value is bool;
  }
  if (def is List) {
    return value is List;
  }
  if (def is Map) {
    return value is Map;
  }
  return true;
}

/// `sanitizeSettings` (`src/account.js:29-41`).
///
/// - Descarta las claves de [mergeSecretKeys], [BAD_KEYS] y claves de más
///   de 60 caracteres.
/// - Si la clave existe en [defaultProgressSettings] y el tipo no coincide
///   con el del valor por defecto, se descarta.
/// - Cadenas: máx. 300 caracteres. Números: finitos o el valor por defecto
///   (o 0). Booleanos: tal cual. Listas de cadenas: máx. 5 elementos de
///   120 caracteres y JSON total < 2000. Objetos: `deepClean` si su JSON
///   tiene menos de 2000 caracteres.
Map<String, dynamic> sanitizeSettingsMap(dynamic s) {
  if (s is! Map) {
    return <String, dynamic>{};
  }
  final out = <String, dynamic>{};
  for (final entry in s.entries) {
    final key = entry.key.toString();
    if (mergeSecretKeys.contains(key) ||
        _badKeys.contains(key) ||
        key.length > 60) {
      continue;
    }
    final v = entry.value;
    final def = defaultProgressSettings[key];
    if (def != null && !_sameJsType(v, def)) {
      continue;
    }
    if (v is String) {
      out[key] = v.length > 300 ? v.substring(0, 300) : v;
    } else if (v is num) {
      out[key] = v.isFinite ? v : (def is num ? def : 0);
    } else if (v is bool) {
      out[key] = v;
    } else if (v is List &&
        v.every((e) => e is String) &&
        jsonEncode(v).length < 2000) {
      out[key] = v
          .whereType<String>()
          .take(5)
          .map((e) => e.length > 120 ? e.substring(0, 120) : e)
          .toList();
    } else if (v is Map && jsonEncode(v).length < 2000) {
      final cleaned = _deepClean(v, 0, <int>[0]);
      if (!cleaned.dropped) {
        out[key] = cleaned.value;
      }
    }
  }
  return out;
}

String _str(dynamic x, int n) {
  final s = x?.toString() ?? '';
  return s.length > n ? s.substring(0, n) : s;
}

/// Borra las entradas no-objeto de `m` y aplica `fn` a cada entrada
/// objeto, en vivo. Equivale a `objMap` (`src/account.js:64`).
void _objMap(
  Map<dynamic, dynamic> m,
  void Function(Map<dynamic, dynamic> e)? fn,
) {
  for (final key in List<dynamic>.from(m.keys)) {
    final e = m[key];
    if (e is! Map) {
      m.remove(key);
    } else if (fn != null) {
      fn(e);
    }
  }
}

/// `sanitizeState` (`src/account.js:43-102`).
///
/// Normaliza `b` antes de fusionar. Solo se tocan las claves presentes;
/// las ausentes NO se rellenan con valores por defecto (a diferencia de
/// `load()`). Las claves desconocidas se conservan (vía `deepClean`).
/// Lanza [ArgumentError] si `d` no es un objeto.
Map<String, dynamic> sanitizeStateMap(Map<String, dynamic> d) {
  final cleaned = _deepClean(d, 0, <int>[0]);
  if (cleaned.dropped || cleaned.value is! Map) {
    throw ArgumentError('El progreso no es válido.');
  }
  final o = Map<String, dynamic>.from(cleaned.value as Map);
  final fresh = UserProgress().toJson()..remove('unknownFields');

  // Coerción de tipos contra la forma de `freshState()`.
  for (final key in fresh.keys) {
    if (!o.containsKey(key)) {
      continue;
    }
    final want = fresh[key];
    final v = o[key];
    if (want is num) {
      o[key] = _clampNum(v);
    } else if (want is List) {
      if (v is! List) {
        o[key] = <dynamic>[];
      }
    } else if (want is Map) {
      if (v is! Map) {
        o[key] = <String, dynamic>{};
      }
    }
  }
  for (final key in <String>['placement', 'lastDay']) {
    if (o.containsKey(key)) {
      o[key] = o[key] is String ? _str(o[key], 40) : null;
    }
  }
  if (o.containsKey('chatProfile')) {
    o['chatProfile'] = o['chatProfile'] is String
        ? _str(o['chatProfile'], 600)
        : null;
  }
  if (o.containsKey('placementFree')) {
    final pf = o['placementFree'];
    if (pf is Map &&
        <String>['A0', 'A2', 'B1', 'B2', 'C1'].contains(pf['level'])) {
      o['placementFree'] = <String, dynamic>{
        'date': _str(pf['date'], 20),
        'level': pf['level'],
        'foci': pf['foci'] is List
            ? (pf['foci'] as List).take(3).map((f) => _str(f, 200)).toList()
            : <dynamic>[],
        'summary_es': _str(pf['summary_es'], 500),
        'scores': pf['scores'] is Map ? pf['scores'] : <String, dynamic>{},
        'azurePct': _clampNum(pf['azurePct']),
        'weak': pf['weak'] is List
            ? (pf['weak'] as List).take(3).toList()
            : <dynamic>[],
      };
    } else {
      o['placementFree'] = null;
    }
  }

  if (o['deck'] is Map) {
    _objMap(o['deck'] as Map, (e) {
      e['en'] = _str(e['en'], 400);
      e['es'] = _str(e['es'], 400);
      for (final n in <String>['ef', 'int', 'reps', 'due', 'lapses']) {
        if (e.containsKey(n)) {
          e[n] = _clampNum(e[n]);
        }
      }
    });
  }
  if (o['hard'] is Map) {
    _objMap(o['hard'] as Map, (e) {
      e['w'] = _str(e['w'], 80);
      e['n'] = _clampNum(e['n']);
      e['t'] = _clampNum(e['t']);
      if (e['note'] != null) {
        e['note'] = _str(e['note'], 300);
      }
    });
  }
  for (final k in <String>[
    'done',
    'ear',
    'wd',
    'ph',
    'days',
    'plans',
    'challenges',
    'stories',
    'radio',
  ]) {
    if (o[k] is Map) {
      _objMap(o[k] as Map, null);
    }
  }
  if (o['snd'] is Map) {
    final snd = o['snd'] as Map;
    for (final key in List<dynamic>.from(snd.keys)) {
      if (snd[key] is! List) {
        snd.remove(key);
      } else {
        snd[key] = (snd[key] as List).whereType<Map>().toList();
      }
    }
  }
  for (final k in <String>['summaries', 'interviews', 'convoItems']) {
    if (o.containsKey(k)) {
      o[k] = o[k] is List
          ? (o[k] as List).whereType<Map>().take(100).toList()
          : <dynamic>[];
    }
  }
  if (o['convoItems'] is List) {
    for (final c in o['convoItems'] as List) {
      if (c is Map) {
        c['en'] = _str(c['en'], 400);
        if (c['es'] != null) {
          c['es'] = _str(c['es'], 400);
        }
        c['ts'] = _clampNum(c['ts']);
      }
    }
  }
  if (o['summaries'] is List) {
    o['summaries'] = (o['summaries'] as List)
        .whereType<Map>()
        .map(_sanitizeSummary)
        .toList();
  }
  if (o['badges'] is Map) {
    final badges = o['badges'] as Map;
    for (final key in badges.keys) {
      badges[key] = _clampNum(badges[key]);
    }
  }
  for (final k in <String>['tc', 'pd']) {
    if (o.containsKey(k) && o[k] is! Map) {
      o[k] = <String, dynamic>{};
    }
  }
  o['settings'] = sanitizeSettingsMap(o['settings']);
  return o;
}

Map<String, dynamic> _sanitizeSummary(Map<dynamic, dynamic> raw) {
  final r = Map<String, dynamic>.from(raw);
  final data = r['data'] is Map
      ? Map<String, dynamic>.from(r['data'] as Map)
      : <String, dynamic>{};
  List<Map<String, dynamic>> arr(
    dynamic x,
    Map<String, dynamic> Function(Map<String, dynamic>) f,
  ) {
    if (x is! List) {
      return <Map<String, dynamic>>[];
    }
    return x
        .whereType<Map>()
        .take(12)
        .map((m) => f(Map<String, dynamic>.from(m)))
        .toList();
  }

  final livePronRaw = data['livePron'];
  final Map<String, dynamic>? livePron = livePronRaw is Map
      ? <String, dynamic>{
          'pct': _clampNum(livePronRaw['pct']),
          'turns': _clampNum(livePronRaw['turns']),
          'weak': arr(
            livePronRaw['weak'],
            (w) => <String, dynamic>{
              'p': _str(w['p'], 10),
              's': _clampNum(w['s']),
            },
          ).where((w) => (w['p'] as String).isNotEmpty).toList(),
          'words': arr(
            livePronRaw['words'],
            (w) => <String, dynamic>{
              'word': _str(w['word'], 80),
              's': _clampNum(w['s']),
            },
          ).where((w) => (w['word'] as String).isNotEmpty).toList(),
        }
      : null;
  return <String, dynamic>{
    ...r,
    // JS: `r.id || uid()` — sin id se genera uno (aquí, basado en reloj).
    'id': _str(
      _truthy(r['id']) ? r['id'] : 'u${DateTime.now().microsecondsSinceEpoch}',
      40,
    ),
    'ts': _clampNum(r['ts']),
    'title': _str(r['title'], 120),
    'date': _str(r['date'], 20),
    'added': _clampNum(r['added']),
    'data': <String, dynamic>{
      'summary_es': _str(data['summary_es'], 1500),
      'scores': data['scores'] is Map ? data['scores'] : <String, dynamic>{},
      'mistakes': arr(
        data['mistakes'],
        (m) => <String, dynamic>{
          'said': _str(m['said'], 400),
          'correct': _str(m['correct'], 400),
          'explain_es': _str(m['explain_es'], 600),
        },
      ).where((m) => (m['correct'] as String).isNotEmpty).toList(),
      'new_words': arr(
        data['new_words'],
        (w) => <String, dynamic>{
          'en': _str(w['en'], 200),
          'es': _str(w['es'], 200),
        },
      ).where((w) => (w['en'] as String).isNotEmpty).toList(),
      'mispronounced': arr(
        data['mispronounced'],
        (w) => <String, dynamic>{
          'word': _str(w['word'], 80),
          'note_es': _str(w['note_es'], 300),
        },
      ).where((w) => (w['word'] as String).isNotEmpty).toList(),
      'misheard': arr(
        data['misheard'],
        (w) => <String, dynamic>{
          'word': _str(w['word'], 80),
          'heard_as': _str(w['heard_as'], 80),
          'note_es': _str(w['note_es'], 300),
        },
      ).where((w) => (w['word'] as String).isNotEmpty).toList(),
      'tips_es': data['tips_es'] is List
          ? (data['tips_es'] as List).take(6).map((t) => _str(t, 400)).toList()
          : <dynamic>[],
      ...?livePron == null ? null : {'livePron': livePron},
    },
  };
}

// ---------------------------------------------------------------------------
// mergeStates — base (src/main.js:2302-2328) + envoltorios
// ---------------------------------------------------------------------------

/// `fieldMax` (línea 2311): por campo numérico, el mayor; por campo no
/// numérico, el valor de `y` solo si `x` no lo tiene.
Map<String, dynamic> _fieldMax(Map<String, dynamic> x, Map<String, dynamic> y) {
  final r = Map<String, dynamic>.from(x);
  for (final entry in y.entries) {
    if (entry.value is num) {
      r[entry.key] = math.max(_num(r[entry.key]), _num(entry.value));
    } else if (!r.containsKey(entry.key)) {
      r[entry.key] = entry.value;
    }
  }
  return r;
}

/// `perKey` (línea 2312): por clave, `pick` si existe en ambos lados;
/// si solo existe en `y`, se toma tal cual.
Map<String, dynamic> _perKey(
  Map<String, dynamic> x,
  Map<String, dynamic> y,
  Map<String, dynamic> Function(Map<String, dynamic>, Map<String, dynamic>)
  pick,
) {
  final r = Map<String, dynamic>.from(x);
  for (final entry in y.entries) {
    if (!r.containsKey(entry.key)) {
      r[entry.key] = entry.value;
    } else {
      r[entry.key] = pick(_asMap(r[entry.key]), _asMap(entry.value));
    }
  }
  return r;
}

/// `byId` (línea 2323): unión por `id` — gana el primero (`a` antes que
/// `b`) — ordenada por `ts` descendente, con tope `cap`.
List<dynamic> _byId(List<dynamic> x, List<dynamic> y, int cap) {
  final m = <String, Map<String, dynamic>>{};
  for (final e in [...x, ...y]) {
    if (e is Map && _truthy(e['id']) && !m.containsKey(e['id'].toString())) {
      m[e['id'].toString()] = Map<String, dynamic>.from(e);
    }
  }
  final values = m.values.toList()
    ..sort((p, q) => _num(q['ts']).compareTo(_num(p['ts'])));
  return values.take(cap).toList();
}

/// Base `mergeStates` (`src/main.js:2302-2328`). `b` debe llegar ya
/// sanitizado (eso lo hace [mergeStateMaps] vía `_merge28`).
Map<String, dynamic> _mergeBase(
  Map<String, dynamic> a,
  Map<String, dynamic> b,
) {
  // Línea 2303: `o` es una copia profunda de `a`.
  final o = Map<String, dynamic>.from(_deepCopy(a) as Map);

  // Línea 2304: máximos simples.
  for (final k in <String>[
    'xp',
    'bestStreak',
    'spoken',
    'sessions',
    'reviewed',
    'chats',
    'lives',
  ]) {
    o[k] = math.max(_num(a[k]), _num(b[k]));
  }

  // Líneas 2305-2306: racha por `lastDay` más reciente; si empatan, máx.
  final al = a['lastDay']?.toString() ?? '';
  final bl = b['lastDay']?.toString() ?? '';
  if (bl.compareTo(al) > 0) {
    o['lastDay'] = b['lastDay'];
    o['streak'] = _num(b['streak']);
    o['freezes'] = _num(b['freezes']);
  } else if (bl == al) {
    o['streak'] = math.max(_num(a['streak']), _num(b['streak']));
    o['freezes'] = math.max(_num(a['freezes']), _num(b['freezes']));
  }
  // Si `bl < al`, `lastDay`/`streak`/`freezes` quedan como en `a`.

  // Línea 2307: vidas por `heartTs` mayor (no por `hearts` mayor).
  if (_num(b['heartTs']) > _num(a['heartTs'])) {
    o['hearts'] = b['hearts'];
    o['heartTs'] = b['heartTs'];
  }

  // Líneas 2313-2314: `days` y `done` por clave con máx. por campo.
  o['days'] = _perKey(_asMap(a['days']), _asMap(b['days']), _fieldMax);
  o['done'] = _perKey(_asMap(a['done']), _asMap(b['done']), (x, y) {
    final r = _fieldMax(x, y);
    // Semántica de `placed` (línea 2314): si solo un lado la tiene
    // marcada como hecha por la prueba de nivel, se borra; y si hay
    // intentos reales (`times > 0`), tampoco cuenta como `placed`.
    if ((_truthy(x['placed']) && !_truthy(y['placed'])) ||
        (_truthy(y['placed']) && !_truthy(x['placed']))) {
      r.remove('placed');
    }
    if (_num(r['times']) > 0 && _truthy(r['placed'])) {
      r.remove('placed');
    }
    return r;
  });

  // Línea 2315: `deck`: gana la tarjeta con más `reps` (o `due` mayor).
  o['deck'] = _perKey(_asMap(a['deck']), _asMap(b['deck']), (x, y) {
    return _num(y['reps']) > _num(x['reps']) ||
            (_num(y['reps']) == _num(x['reps']) &&
                _num(y['due']) > _num(x['due']))
        ? y
        : x;
  });

  // Línea 2316: `snd`: unión ordenada por `t`, dedup por `t:s`, últimos 40.
  o['snd'] = _mergeSnd(_asMap(a['snd']), _asMap(b['snd']));

  Map<String, dynamic> byN(Map<String, dynamic> x, Map<String, dynamic> y) =>
      _num(y['n']) > _num(x['n']) ? y : x;

  // Líneas 2318-2319: `wd`/`ph` por mayor `n`; `ear` por mayor total.
  o['wd'] = _perKey(_asMap(a['wd']), _asMap(b['wd']), byN);
  o['ph'] = _perKey(_asMap(a['ph']), _asMap(b['ph']), byN);
  o['ear'] = _perKey(_asMap(a['ear']), _asMap(b['ear']), (x, y) {
    return _num(y['r']) + _num(y['w']) > _num(x['r']) + _num(x['w']) ? y : x;
  });

  // Línea 2320: `badges`: fecha mínima.
  o['badges'] = _mergeBadges(_asMap(a['badges']), _asMap(b['badges']));

  // Línea 2321: `plans`/`challenges`: `a` gana por clave
  // (`{...b, ...a}`).
  o['plans'] = <String, dynamic>{..._asMap(b['plans']), ..._asMap(a['plans'])};
  o['challenges'] = <String, dynamic>{
    ..._asMap(b['challenges']),
    ..._asMap(a['challenges']),
  };

  // Línea 2322: `hard`: gana el de `t` mayor, pero `n` es el máx.
  o['hard'] = _perKey(_asMap(a['hard']), _asMap(b['hard']), (x, y) {
    final n = math.max(_num(x['n']), _num(y['n']));
    final base = _num(y['t']) > _num(x['t']) ? y : x;
    return <String, dynamic>{...base, 'n': n};
  });

  // Líneas 2323-2324: `summaries` (tope 60) e `interviews` (tope 30).
  o['summaries'] = _byId(_asList(a['summaries']), _asList(b['summaries']), 60);
  o['interviews'] = _byId(
    _asList(a['interviews']),
    _asList(b['interviews']),
    30,
  );

  // Línea 2325: `convoItems`: unión por `en` (minúsculas), gana el de
  // `ts` mayor (en empate, el primero, es decir `a`); tope 60.
  final ci = <String, Map<String, dynamic>>{};
  for (final c in [..._asList(a['convoItems']), ..._asList(b['convoItems'])]) {
    if (c is Map) {
      final k = c['en']?.toString().toLowerCase() ?? '';
      if (!ci.containsKey(k) || _num(ci[k]!['ts']) < _num(c['ts'])) {
        ci[k] = Map<String, dynamic>.from(c);
      }
    }
  }
  final convoValues = ci.values.toList()
    ..sort((p, q) => _num(q['ts']).compareTo(_num(p['ts'])));
  o['convoItems'] = convoValues.take(60).toList();

  // Línea 2326: `placement`: primero no nulo (con falsy de JS: `''`, 0 o
  // `false` también caen al siguiente).
  o['placement'] = _truthy(a['placement'])
      ? a['placement']
      : _truthy(b['placement'])
      ? b['placement']
      : null;

  // Líneas 2327-2328: `settings` por mayor `mt`, PERO las claves secretas
  // siempre del lado local (`a`). Nótese que `b` ya viene sanitizado, así
  // que sus claves secretas ya fueron eliminadas por `sanitizeSettings`;
  // aquí se restauran las de `a` (o `''` si `a` no las tiene).
  final keep = <String, dynamic>{
    for (final k in mergeSecretKeys)
      k: _truthy(_asMap(a['settings'])[k]) ? _asMap(a['settings'])[k] : '',
  };
  var nextSettings = _asMap(o['settings']);
  if (_num(b['mt']) > _num(a['mt'])) {
    nextSettings = <String, dynamic>{
      ..._asMap(a['settings']),
      ..._asMap(b['settings']),
    };
    o['mt'] = b['mt'];
  }
  for (final k in mergeSecretKeys) {
    nextSettings[k] = keep[k];
  }
  o['settings'] = nextSettings;
  return o;
}

/// Unión de `snd` por clave (línea 2316): ordenada por `t`, dedup por
/// `t:s`, últimos 40 elementos.
Map<String, dynamic> _mergeSnd(Map<String, dynamic> x, Map<String, dynamic> y) {
  final r = Map<String, dynamic>.from(x);
  for (final entry in y.entries) {
    final key = entry.key;
    if (!r.containsKey(key)) {
      r[key] = entry.value;
      continue;
    }
    final seen = <String>{};
    final merged = <dynamic>[];
    final all = [..._asList(r[key]), ..._asList(entry.value)]
      ..sort(
        (p, q) =>
            _num(p is Map ? p['t'] : null)
                .compareTo(_num(q is Map ? q['t'] : null)),
      );
    for (final e in all) {
      if (e is Map) {
        final k = '${e['t']}:${e['s']}';
        if (!seen.contains(k)) {
          seen.add(k);
          merged.add(e);
        }
      }
    }
    r[key] = merged.length > 40 ? merged.sublist(merged.length - 40) : merged;
  }
  return r;
}

/// `badges` por clave (línea 2320): fecha mínima.
Map<String, dynamic> _mergeBadges(
  Map<String, dynamic> x,
  Map<String, dynamic> y,
) {
  final r = Map<String, dynamic>.from(x);
  for (final entry in y.entries) {
    if (!r.containsKey(entry.key)) {
      r[entry.key] = entry.value;
    } else {
      r[entry.key] = math.min(_num(r[entry.key]), _num(entry.value));
    }
  }
  return r;
}

/// `_merge25` (`src/main.js:2365-2372`, v2.5): fusiona `tc`.
Map<String, dynamic> _mergeTc(
  Map<String, dynamic> o,
  Map<String, dynamic> a,
  Map<String, dynamic> b,
) {
  final ta = _asMap(a['tc']);
  final tb = _asMap(b['tc']);
  final items = Map<String, dynamic>.from(_asMap(tb['items']));
  for (final entry in _asMap(ta['items']).entries) {
    final existing = items[entry.key];
    final existingN = existing is Map ? _num(existing['n']) : 0;
    final taN = entry.value is Map ? _num((entry.value as Map)['n']) : 0;
    // `tb` gana solo si su `n` es ESTRICTAMENTE mayor; en empate gana `a`.
    if (existing is! Map || existingN <= taN) {
      items[entry.key] = entry.value;
    }
  }
  final ai = <String, Map<String, dynamic>>{};
  for (final e in [..._asList(ta['ai']), ..._asList(tb['ai'])]) {
    if (e is Map && _truthy(e['id']) && !ai.containsKey(e['id'].toString())) {
      ai[e['id'].toString()] = Map<String, dynamic>.from(e);
    }
  }
  final aiValues = ai.values.toList();
  final tc = <String, dynamic>{
    'items': items,
    // `slice(-80)`: se quedan los ÚLTIMOS 80 en orden de inserción.
    'ai': aiValues.length > 80
        ? aiValues.sublist(aiValues.length - 80)
        : aiValues,
  };
  for (final k in <String>['sessions', 'xp', 'ok', 'first']) {
    tc[k] = math.max(_num(ta[k]), _num(tb[k]));
  }
  o['tc'] = tc;
  return o;
}

/// `_merge251` (`src/main.js:2479-2480`, v2.5.1): une `sumPending` por
/// `id` (gana el primero, `a` antes que `b`), tope 10, y pone `fix251 = 1`.
/// (El `Set` de `ts` de esa línea es código muerto en JS: se calcula pero
/// nunca se usa; no se porta.)
Map<String, dynamic> _mergeSumPending(
  Map<String, dynamic> o,
  Map<String, dynamic> a,
  Map<String, dynamic> b,
) {
  final seen = <String>{};
  final out = <dynamic>[];
  for (final p in [..._asList(a['sumPending']), ..._asList(b['sumPending'])]) {
    if (p is Map && _truthy(p['id'])) {
      final id = p['id'].toString();
      if (!seen.contains(id)) {
        seen.add(id);
        out.add(p);
      }
    }
  }
  o['sumPending'] = out.take(10).toList();
  o['fix251'] = 1;
  return o;
}

/// `_merge27` (`src/main.js:2504-2511`, v2.7): fusiona `pd`.
Map<String, dynamic> _mergePd(
  Map<String, dynamic> o,
  Map<String, dynamic> a,
  Map<String, dynamic> b,
) {
  final pa = _asMap(a['pd']);
  final pb = _asMap(b['pd']);
  final days = Map<String, dynamic>.from(_asMap(pb['days']));
  for (final entry in _asMap(pa['days']).entries) {
    final existing = days[entry.key];
    final existingN = existing is Map ? _num(existing['n']) : 0;
    final paN = entry.value is Map ? _num((entry.value as Map)['n']) : 0;
    // `pb` gana solo si su `n` es ESTRICTAMENTE mayor; en empate gana `a`.
    if (existing is! Map || existingN <= paN) {
      days[entry.key] = entry.value;
    }
  }
  final rec = <String, Map<String, dynamic>>{};
  for (final r in [..._asList(pa['recent']), ..._asList(pb['recent'])]) {
    if (r is Map && _truthy(r['d'])) {
      final ids = _asList(r['ids']).map((e) => e.toString()).join(',');
      // En duplicado gana el ÚLTIMO (`pb`, que se inserta después).
      rec['${r['d']}|$ids'] = Map<String, dynamic>.from(r);
    }
  }
  final recValues = rec.values.toList()
    ..sort(
      (x, y) => (x['d']?.toString() ?? '').compareTo(y['d']?.toString() ?? ''),
    );
  o['pd'] = <String, dynamic>{
    'days': days,
    // Orden ascendente por `d`, últimos 40.
    'recent': recValues.length > 40
        ? recValues.sublist(recValues.length - 40)
        : recValues,
    'best': math.max(_num(pa['best']), _num(pb['best'])),
  };
  return o;
}

/// Port EXACTO de la cadena efectiva de `mergeStates` sobre mapas JSON.
///
/// Orden real: `sanitizeState(b)` (`_merge28`) → base → `tc` (`_merge25`)
/// → `sumPending`/`fix251` (`_merge251`) → `pd` (`_merge27`).
///
/// `a` es el estado local y `b` el remoto/importado. El resultado es un
/// mapa nuevo (ni `a` ni `b` se mutan).
Map<String, dynamic> mergeStateMaps(
  Map<String, dynamic> a,
  Map<String, dynamic> b,
) {
  final sanitizedB = sanitizeStateMap(b);
  var o = _mergeBase(a, sanitizedB);
  o = _mergeTc(o, a, sanitizedB);
  o = _mergeSumPending(o, a, sanitizedB);
  o = _mergePd(o, a, sanitizedB);
  return o;
}

/// Envoltorio tipado de [mergeStateMaps] sobre [UserProgress].
///
/// Las reglas son las mismas, con una excepción estructural: el modelo
/// nunca guarda claves secretas en `settings` (ver `user_progress.dart`),
/// así que la regla «claves secretas siempre del lado local» no tiene
/// nada que conservar — el resultado tampoco las contiene. Para verificar
/// esa regla en su forma exacta, usar [mergeStateMaps] directamente.
UserProgress mergeStates(UserProgress a, UserProgress b) {
  final merged = mergeStateMaps(a.toJson(), b.toJson());
  return UserProgress.fromJson(merged);
}
