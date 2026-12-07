// Fusión por campo (F2-4, I-F2-04; F2-D-08 APROBADA 2026-11-24).
//
// Regla por campo para los 10 campos que `mergeStates` NO fusiona
// (PLAN-001 §E.2): se aplica DESPUÉS de `mergeStateMaps`, nunca en su
// lugar. Es un CAMBIO DEL CONTRATO D-05 aprobado por Jonathan
// (F2-D-08; ver DECISIONS-REGISTER-001): la PWA deja estos campos como
// estén en el lado local (`a`); Flutter, tras fusionar, aplica:
//
// - `coins` = máx. de ambos lados.
// - `unitsDone` = unión por unidad, fecha más antigua (mín.).
// - `stories` / `radio` = unión por id con el patrón de `done`:
//   si ambos lados tienen la entrada, gana la de `t` mayor (empate:
//   gana el local); si solo un lado la tiene, se conserva.
// - `chests` / `quests` = unión por clave, valor máx. (números: máx.
//   numérico; cadenas como `chests.dailyClaimed` (`YYYY-MM-DD`): máx.
//   lexicográfico, que es la fecha más reciente).
// - `tukiSkin` / `chatProfile` / `placementFree` = local (documentado;
//   `mergeStates` ya los deja como en `a`, aquí solo se afirma).
// - `v` = local (sin cambio).
// - Claves desconocidas de `b` se pierden (heredado de `mergeStates`:
//   `o` nace como copia de `a`; esta función no las re-añade).
//
// Dominio puro: funciones puras sobre mapas JSON, testeables sin
// Flutter ni Firebase. `mergeStatesWithFieldRules` es el punto de
// entrada que usa `SyncRepository`; [applyFieldRules] es el paso
// aislado (recibe local, remoto y el resultado de `mergeStateMaps`).

import 'dart:math' as math;

import 'package:tukispeak/features/progress/domain/merge_states.dart'
    show mergeStateMaps;
import 'package:tukispeak/features/progress/domain/user_progress.dart';

/// `+x || 0` (`src/main.js:2303`): coerción numérica con 0 por defecto.
double _num(dynamic x) {
  if (x is num) return x.toDouble();
  if (x is String) return double.tryParse(x) ?? 0;
  return 0;
}

/// Unión por clave con valor máx. (F2-D-08: `chests` / `quests`).
///
/// Números: máx. numérico. Cadenas: máx. lexicográfico. Otros tipos o
/// tipos mezclados: gana el local (documentado; p. ej. un `dailyClaimed`
/// no-cadena no se inventa desde el remoto).
Map<String, dynamic> _unionMax(Map<String, dynamic> a, Map<String, dynamic> b) {
  final r = Map<String, dynamic>.from(a);
  for (final entry in b.entries) {
    if (!r.containsKey(entry.key)) {
      r[entry.key] = entry.value;
      continue;
    }
    final x = r[entry.key];
    final y = entry.value;
    if (x is num && y is num) {
      r[entry.key] = math.max(_num(x), _num(y));
    } else if (x is String && y is String) {
      r[entry.key] = x.compareTo(y) >= 0 ? x : y;
    }
    // Mezcla de tipos o resto: queda el local.
  }
  return r;
}

/// Unión por clave con fecha más antigua (F2-D-08: `unitsDone`).
///
/// El valor es un instante (ms): gana el menor. Si un lado no es
/// número, se conserva el que sí lo es; si ninguno lo es, el local.
Map<String, dynamic> _unionEarliest(
  Map<String, dynamic> a,
  Map<String, dynamic> b,
) {
  final r = Map<String, dynamic>.from(a);
  for (final entry in b.entries) {
    if (!r.containsKey(entry.key)) {
      r[entry.key] = entry.value;
      continue;
    }
    final x = r[entry.key];
    final y = entry.value;
    if (x is num && y is num) {
      r[entry.key] = math.min(_num(x), _num(y));
    } else if (x is! num && y is num) {
      r[entry.key] = y;
    }
  }
  return r;
}

/// Unión por id con el patrón de `done` (F2-D-08: `stories` / `radio`).
///
/// Cada entrada es `{done, correct, total, t}`. Si ambos lados tienen
/// la entrada, gana la de `t` mayor; con `t` igual, gana el local.
/// Si solo un lado la tiene, se conserva. Entradas no-objeto se
/// conservan tal cual (el local manda; el remoto solo añade).
Map<String, dynamic> _unionByNewestT(
  Map<String, dynamic> a,
  Map<String, dynamic> b,
) {
  final r = Map<String, dynamic>.from(a);
  for (final entry in b.entries) {
    if (!r.containsKey(entry.key)) {
      r[entry.key] = entry.value;
      continue;
    }
    final x = r[entry.key];
    final y = entry.value;
    if (x is Map && y is Map) {
      r[entry.key] = _num(y['t']) > _num(x['t'])
          ? Map<String, dynamic>.from(y)
          : Map<String, dynamic>.from(x);
    }
    // Entrada no-objeto: queda el local.
  }
  return r;
}

Map<String, dynamic> _asMap(dynamic x) =>
    x is Map ? Map<String, dynamic>.from(x) : <String, dynamic>{};

/// Aplica la regla por campo (F2-D-08) sobre [merged] — el resultado de
/// `mergeStateMaps(local, remote)` — usando [local] y [remote].
///
/// Devuelve un mapa nuevo; ni [local] ni [remote] ni [merged] se mutan.
/// `tukiSkin`, `chatProfile`, `placementFree` y `v` quedan como estén en
/// [merged] (que ya es el local, por la base); las claves desconocidas
/// de [remote] NO se re-añaden.
Map<String, dynamic> applyFieldRules(
  Map<String, dynamic> local,
  Map<String, dynamic> remote,
  Map<String, dynamic> merged,
) {
  final o = Map<String, dynamic>.from(merged);
  // `coins` = máx. (cambio de contrato D-05: la PWA lo dejaba local).
  o['coins'] = math.max(_num(local['coins']), _num(remote['coins']));
  // `unitsDone` = unión por unidad, fecha más antigua.
  o['unitsDone'] = _unionEarliest(
    _asMap(local['unitsDone']),
    _asMap(remote['unitsDone']),
  );
  // `stories` / `radio` = unión por id, gana la de `t` mayor.
  o['stories'] = _unionByNewestT(
    _asMap(local['stories']),
    _asMap(remote['stories']),
  );
  o['radio'] = _unionByNewestT(_asMap(local['radio']), _asMap(remote['radio']));
  // `chests` / `quests` = unión por clave, valor máx.
  o['chests'] = _unionMax(_asMap(local['chests']), _asMap(remote['chests']));
  o['quests'] = _unionMax(_asMap(local['quests']), _asMap(remote['quests']));
  // `tukiSkin`, `chatProfile`, `placementFree`, `v`: local documentado
  // (la base ya los deja como en `a`; no se tocan).
  return o;
}

/// `mergeStateMaps` + regla por campo (F2-D-08), sobre mapas JSON.
///
/// Es la fusión que ejecuta `SyncRepository` al adoptar un remoto.
Map<String, dynamic> mergeStatesWithFieldRules(
  Map<String, dynamic> local,
  Map<String, dynamic> remote,
) {
  final merged = mergeStateMaps(local, remote);
  return applyFieldRules(local, remote, merged);
}

/// Envoltorio tipado de [mergeStatesWithFieldRules] sobre [UserProgress].
UserProgress mergeProgressWithFieldRules(
  UserProgress local,
  UserProgress remote,
) {
  final merged = mergeStatesWithFieldRules(local.toJson(), remote.toJson());
  return UserProgress.fromJson(merged);
}
