// Migración única `SharedPreferences` → almacén estructurado (F2-7, I-F2-07).
//
// Fuentes vinculantes:
// - PLAN-001 §B.5 (diseño de persistencia y migración; F2-D-04 = `sqflite`).
// - ACCEPTANCE-001 §3.3 (F2-T23, F2-T24, F2-T24b, F2-T25, F2-T25b).
// - RISKS-001 R-F2-18 (pérdida de progreso al migrar) y R-F2-19 (elección
//   de almacén).
// - PWA `src/state.js:24-33` (migración v1→v2 con backup) y `load()` (:33-44,
//   relleno por campo desde `freshState()`).
// - PWA `src/account.js:43-73` (`sanitizeState`), `:29-41` (`sanitizeSettings`),
//   `:15` (`clampNum`), `:17-27` (`deepClean`).
//
// Este archivo es Dart puro: no importa `sqflite` ni ningún plugin y no usa
// platform channels. Toda la lógica de decisión (parseo, reparación por
// campo, cuarentena, marcador, checksum) vive en funciones puras testeables
// sin dispositivo. La E/S se hace solo a través de las interfaces inyectables
// [LocalStore] (origen en prefs) y [StructuredProgressStore] (destino).
//
// Reglas que implementa el orquestador [migratePrefsToSqflite] (PLAN §B.5,
// en orden):
// 1. Copiar el string raw a la clave de respaldo (`tuki_flutter.v1.backup-f2`,
//    con fecha, en sobre JSON); no sobrescribirla jamás.
// 2. Parsear y reparar POR CAMPO con semántica `sanitizeState`/`load()` de la
//    PWA (nunca `fresh()` total por un solo campo malo).
// 3. Si no parsea o la reparación es imposible: CUARENTENA (clave
//    `tuki_flutter.v1.quarantine` con el raw + motivo), vacío SOLO EN MEMORIA,
//    aviso, y NO SE ESCRIBE NADA hasta decisión del usuario.
// 4. Escribir blob verbatim + tablas en UNA sola transacción y marcar la
//    migración hecha con checksum.
// La clave original `tuki_flutter.v1` se conserva como respaldo y NO se
// borra en F2. Sin Firebase, sin nuevas dependencias, sin Azure, sin Tutor IA.

import 'dart:convert';

import 'package:tukispeak/core/storage/local_store.dart';
import 'package:tukispeak/features/progress/domain/user_progress.dart';

/// Clave del blob de progreso F1 en `SharedPreferences` (origen).
///
/// Distinta de `tukiSpeak.v1` de la PWA (PLAN-001 §B.1).
const String progressPrefsKey = 'tuki_flutter.v1';

/// Clave del respaldo previo a la migración (PLAN §B.5).
///
/// No se sobrescribe jamás desde ningún camino de guardado. El valor es un
/// sobre JSON con la fecha y el raw, p. ej.
/// `{"at": "2026-11-25T11:00:00.000", "raw": "<string raw F1 verbatim>"}`
/// (ver [encodeBackupEnvelope]); la fecha va en el sobre.
const String progressBackupKey = 'tuki_flutter.v1.backup-f2';

/// Clave de cuarentena para un blob que no parsea o no se puede reparar.
///
/// Valor: sobre JSON `{"at": ..., "reason": ..., "raw": ...}` (PLAN §B.5).
const String progressQuarantineKey = 'tuki_flutter.v1.quarantine';

/// Clave del marcador de migración (PLAN §B.5).
///
/// Valor: `{"state": pending|done|failed, "checksum": {...}|null,
/// "at": "2026-11-25T11:00:00.000", "reason": "opcional, solo si failed"}`.
const String migrationMarkerKey = 'tuki_flutter.migration.v1';

/// Claves que `deepClean` elimina siempre (`src/state.js:13`, `BAD_KEYS`).
const Set<String> _badKeys = <String>{'__proto__', 'prototype', 'constructor'};

/// Niveles válidos de `placementFree` (`src/account.js:61`).
const Set<String> _placementFreeLevels = <String>{'A0', 'A2', 'B1', 'B2', 'C1'};

/// El blob no se pudo parsear o la reparación es imposible.
class ProgressUnparseable implements Exception {
  const ProgressUnparseable(this.reason);

  /// Motivo legible (sin incluir el raw) para la cuarentena y el aviso.
  final String reason;

  @override
  String toString() => 'ProgressUnparseable: $reason';
}

/// La versión del blob no admite migración (v>2 o tipo incompatible).
///
/// No es un blob corrupto: no va a cuarentena, el original queda íntegro y
/// simplemente no se migra (PLAN §B.5).
class ProgressVersionNotSupported implements Exception {
  const ProgressVersionNotSupported(this.reason);

  final String reason;

  @override
  String toString() => 'ProgressVersionNotSupported: $reason';
}

/// Resultado de la verificación al abrir un almacén estructurado.
class StoreOpenReport {
  const StoreOpenReport({
    required this.integrityOk,
    this.rebuiltTables = const <String>[],
    this.blobRev,
  });

  /// `PRAGMA integrity_check` devolvió `ok`.
  final bool integrityOk;

  /// Tablas derivadas reconstruidas desde el blob por divergencia.
  final List<String> rebuiltTables;

  /// `rev` del blob guardado, o `null` si el almacén está vacío.
  final int? blobRev;
}

/// Contrato del almacén estructurado de progreso (destino de la migración).
///
/// Lo implementa `LocalStoreSqflite` (`local_store_sqflite.dart`); los tests
/// usan un falso en memoria con la misma interfaz. El camino `sqflite` real
/// necesita platform channel y se cubre en el integration test
/// `migration_flow_test.dart` (I-F2-08), no en `flutter test`.
///
/// Reglas del contrato (PLAN §B.5): la columna `progress.blob` es la fuente
/// canónica (JSON completo verbatim); las tablas son índices derivados de
/// lectura; ninguna escritura toca tablas sin tocar el blob en la misma
/// transacción; ante divergencia blob↔tablas manda el blob.
abstract class StructuredProgressStore {
  /// Abre (o crea) la base y verifica integridad + coherencia blob↔tablas.
  Future<StoreOpenReport> open();

  /// Escribe blob + tablas derivadas + `rev` en UNA transacción atómica.
  ///
  /// Cada entrada se escribe por clave con `INSERT OR REPLACE`; las claves
  /// que ya no están en el nuevo conjunto se borran dentro de la misma
  /// transacción, así las tablas quedan como espejo exacto del blob.
  Future<void> writeProgressInTransaction({
    required String blob,
    required Map<String, String> deck,
    required Map<String, String> done,
    required Map<String, String> days,
    required int rev,
    required int updatedAt,
  });

  /// El blob guardado, o `null` si el almacén está vacío.
  Future<String?> readProgressBlob();

  /// El `rev` del blob guardado, o `null` si el almacén está vacío.
  Future<int?> readRevision();

  /// Entradas del mazo con `due <= nowMs`, ordenadas por `due` ascendente.
  Future<Map<String, String>> readDeckDue(int nowMs);

  /// Una entrada del mazo por clave, o `null` si no existe.
  Future<String?> readDeckEntry(String key);

  /// Una entrada de `done` por lección, o `null` si no existe.
  Future<String?> readDoneEntry(String lessonId);

  /// Una entrada de `days` por día (`YYYY-MM-DD`), o `null` si no existe.
  Future<String?> readDayEntry(String dayKey);

  /// Todas las entradas del mazo.
  Future<Map<String, String>> readAllDeck();

  /// Todas las entradas de `done`.
  Future<Map<String, String>> readAllDone();

  /// Todas las entradas de `days`.
  Future<Map<String, String>> readAllDays();

  /// Reconstruye las tablas derivadas desde el blob (el blob manda).
  Future<void> rebuildDerivedFromBlob();

  /// Cierra la base.
  Future<void> close();
}

/// Checksum de verificación de la migración (PLAN §B.5).
///
/// Conteos `done`/`deck`/`days` + XP + monedas del progreso reparado. Se
/// guarda en el marcador y se verifica antes de marcar `done`.
class ProgressChecksum {
  const ProgressChecksum({
    required this.done,
    required this.deck,
    required this.days,
    required this.xp,
    required this.coins,
  });

  final int done;
  final int deck;
  final int days;
  final int xp;
  final int coins;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'done': done,
    'deck': deck,
    'days': days,
    'xp': xp,
    'coins': coins,
  };

  factory ProgressChecksum.fromJson(Map<String, dynamic> json) {
    int asInt(dynamic value) => value is num ? value.toInt() : 0;
    return ProgressChecksum(
      done: asInt(json['done']),
      deck: asInt(json['deck']),
      days: asInt(json['days']),
      xp: asInt(json['xp']),
      coins: asInt(json['coins']),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ProgressChecksum &&
      other.done == done &&
      other.deck == deck &&
      other.days == days &&
      other.xp == xp &&
      other.coins == coins;

  @override
  int get hashCode => Object.hash(done, deck, days, xp, coins);
}

/// Calcula el [ProgressChecksum] de un progreso ya parseado (y reparado).
ProgressChecksum computeChecksum(Map<String, dynamic> parsed) {
  int count(dynamic value) => value is Map ? value.length : 0;
  int asInt(dynamic value) => value is num ? value.toInt() : 0;
  return ProgressChecksum(
    done: count(parsed['done']),
    deck: count(parsed['deck']),
    days: count(parsed['days']),
    xp: asInt(parsed['xp']),
    coins: asInt(parsed['coins']),
  );
}

/// Tablas derivadas de un progreso parseado: un JSON por entrada.
class DerivedProgressRows {
  const DerivedProgressRows({
    required this.deck,
    required this.done,
    required this.days,
  });

  /// `deck[clave] = JSON de la tarjeta`.
  final Map<String, String> deck;

  /// `done[lessonId] = JSON del registro`.
  final Map<String, String> done;

  /// `days[dayKey] = JSON del día`.
  final Map<String, String> days;
}

/// Deriva las filas de `deck`/`done`/`days` desde el progreso parseado.
///
/// Las entradas que no son mapas se omiten (la reparación por campo ya las
/// elimina; aquí se defiende igual para la reconstrucción desde el blob).
DerivedProgressRows deriveRowsFromParsed(Map<String, dynamic> parsed) {
  Map<String, String> rowsOf(dynamic value) {
    if (value is! Map) return <String, String>{};
    final out = <String, String>{};
    for (final entry in value.entries) {
      if (entry.value is Map) {
        out[entry.key.toString()] = jsonEncode(entry.value);
      }
    }
    return out;
  }

  return DerivedProgressRows(
    deck: rowsOf(parsed['deck']),
    done: rowsOf(parsed['done']),
    days: rowsOf(parsed['days']),
  );
}

/// Tablas derivadas que divergen del blob (el blob manda, PLAN §B.5).
///
/// Compara cada tabla guardada con las filas derivadas del progreso
/// parseado; devuelve los nombres de las tablas que no coinciden.
List<String> findDivergedTables({
  required Map<String, dynamic> parsed,
  required Map<String, String> deck,
  required Map<String, String> done,
  required Map<String, String> days,
}) {
  final expected = deriveRowsFromParsed(parsed);
  final diverged = <String>[];
  bool matches(Map<String, String> stored, Map<String, String> wanted) {
    if (stored.length != wanted.length) return false;
    for (final entry in wanted.entries) {
      final storedJson = stored[entry.key];
      if (storedJson == null) return false;
      dynamic storedValue;
      try {
        storedValue = jsonDecode(storedJson);
      } on FormatException {
        return false;
      }
      if (!_deepEquals(storedValue, jsonDecode(entry.value))) return false;
    }
    return true;
  }

  if (!matches(deck, expected.deck)) diverged.add('deck');
  if (!matches(done, expected.done)) diverged.add('done');
  if (!matches(days, expected.days)) diverged.add('days');
  return diverged;
}

/// Estado del marcador de migración (`tuki_flutter.migration.v1`).
enum MigrationState {
  /// Migración iniciada pero no verificada (reanudable).
  pending,

  /// Migración verificada por checksum.
  done,

  /// Migración no completada (cuarentena, versión no soportada o fallo).
  failed,
}

/// Marcador de migración (PLAN §B.5): `{state, checksum, at, reason?}`.
class MigrationMarker {
  const MigrationMarker({
    required this.state,
    required this.at,
    this.checksum,
    this.reason,
  });

  final MigrationState state;
  final ProgressChecksum? checksum;
  final DateTime at;
  final String? reason;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'state': state.name,
    'checksum': checksum?.toJson(),
    'at': at.toIso8601String(),
    if (reason != null) 'reason': reason,
  };

  /// Parsea un marcador; `null` si el valor guardado no es un marcador
  /// válido (un marcador corrupto nunca bloquea la migración: se reintenta).
  static MigrationMarker? tryParse(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      final MigrationState? state;
      switch (decoded['state']) {
        case 'pending':
          state = MigrationState.pending;
        case 'done':
          state = MigrationState.done;
        case 'failed':
          state = MigrationState.failed;
        default:
          state = null;
      }
      if (state == null) return null;
      final atRaw = decoded['at'];
      final at = atRaw is String ? DateTime.tryParse(atRaw) : null;
      if (at == null) return null;
      ProgressChecksum? checksum;
      if (decoded['checksum'] is Map) {
        checksum = ProgressChecksum.fromJson(
          Map<String, dynamic>.from(decoded['checksum'] as Map),
        );
      }
      return MigrationMarker(
        state: state,
        at: at,
        checksum: checksum,
        reason: decoded['reason'] is String
            ? decoded['reason'] as String
            : null,
      );
    } catch (_) {
      return null;
    }
  }
}

/// Sobre de respaldo: `{"at": <ISO 8601>, "raw": <string raw verbatim>}`.
String encodeBackupEnvelope({required String raw, required DateTime at}) =>
    jsonEncode(<String, dynamic>{'at': at.toIso8601String(), 'raw': raw});

/// Sobre de respaldo decodificado.
class BackupEnvelope {
  const BackupEnvelope({required this.raw, required this.at});

  /// El string raw F1 verbatim.
  final String raw;

  /// Cuándo se hizo el respaldo.
  final DateTime at;
}

/// Decodifica un sobre de respaldo; lanza [FormatException] si no es válido.
BackupEnvelope decodeBackupEnvelope(String encoded) {
  final decoded = jsonDecode(encoded);
  if (decoded is! Map<String, dynamic>) {
    throw const FormatException('El respaldo no es un objeto JSON.');
  }
  final raw = decoded['raw'];
  final atRaw = decoded['at'];
  if (raw is! String || atRaw is! String) {
    throw const FormatException('El respaldo no tiene raw y fecha.');
  }
  final at = DateTime.tryParse(atRaw);
  if (at == null) {
    throw const FormatException('El respaldo no tiene una fecha válida.');
  }
  return BackupEnvelope(raw: raw, at: at);
}

/// Vista reparada de un blob F1 (el blob guardado sigue siendo el raw
/// verbatim; esta vista es la que alimenta las tablas derivadas, el
/// checksum y el estado en memoria tras migrar).
class RepairedProgress {
  const RepairedProgress({
    required this.parsed,
    required this.sourceVersion,
    required this.legacyPlacement,
    required this.repairedFields,
    required this.filledDefaults,
  });

  /// El progreso parseado y reparado por campo.
  final Map<String, dynamic> parsed;

  /// Versión del blob de origen (1 si faltaba `v`, como `load()` PWA).
  final int sourceVersion;

  /// `true` si v=1 con progreso y se aplicó `placement='legacy'`
  /// (`src/state.js:44`). Solo afecta a esta vista: el blob guardado
  /// sigue siendo el raw verbatim (ver divergencia declarada en el
  /// informe de I-F2-07).
  final bool legacyPlacement;

  /// Campos presentes en el raw cuyo valor se corrigió (tipo, coerción,
  /// truncado o entradas eliminadas). Un solo campo malo nunca descarta
  /// el blob entero (PLAN §B.5).
  final List<String> repairedFields;

  /// Campos ausentes en el raw que se rellenaron desde el estado nuevo
  /// (`load()`, `src/state.js:33`: `S[k] = f[k]` si falta).
  final List<String> filledDefaults;
}

// ---------------------------------------------------------------------------
// Limpieza profunda y reparación por campo (semántica PWA, Dart puro).
// ---------------------------------------------------------------------------

/// Marcador interno: el valor debe eliminarse del mapa/lista padre.
const Object _dropped = Object();

class _NodeCounter {
  int n = 0;
}

/// `deepClean` (`src/account.js:17-27`): strings a 4000 caracteres, números
/// finitos (si no, 0), sin claves `__proto__`/`prototype`/`constructor` ni
/// claves de más de 200 caracteres, profundidad máxima 10, tope de 3000
/// ítems por lista. Lanza [ProgressUnparseable] si el grafo es demasiado
/// grande (más de 250000 nodos). Las claves eliminadas se registran en
/// [droppedKeys] (si no es `null`) para informar la reparación.
dynamic _deepClean(
  dynamic value,
  int depth,
  _NodeCounter counter, [
  List<String>? droppedKeys,
]) {
  if (depth > 10) return _dropped;
  counter.n++;
  if (counter.n > 250000) {
    throw const ProgressUnparseable(
      'El progreso es demasiado grande o está dañado.',
    );
  }
  if (value == null) return null;
  if (value is String) {
    return value.length > 4000 ? value.substring(0, 4000) : value;
  }
  if (value is num) return value.isFinite ? value : 0;
  if (value is bool) return value;
  if (value is List) {
    final out = <dynamic>[];
    for (final item in value.take(3000)) {
      final cleaned = _deepClean(item, depth + 1, counter, droppedKeys);
      if (!identical(cleaned, _dropped)) out.add(cleaned);
    }
    return out;
  }
  if (value is Map) {
    final out = <String, dynamic>{};
    for (final entry in value.entries) {
      final key = entry.key.toString();
      if (_badKeys.contains(key) || key.length > 200) {
        droppedKeys?.add(key);
        continue;
      }
      final cleaned = _deepClean(entry.value, depth + 1, counter, droppedKeys);
      if (!identical(cleaned, _dropped)) out[key] = cleaned;
    }
    return out;
  }
  return _dropped;
}

/// `clampNum` (`src/account.js:15`): coerción numérica, finito, acotado
/// a ±1e15, si no 0. Acepta strings numéricos como la PWA (`+x`).
num _clampNum(dynamic value) {
  num? n;
  if (value is num) {
    n = value;
  } else if (value is String) {
    n = num.tryParse(value);
  }
  if (n == null || !n.isFinite) return 0;
  if (n > 1e15) return 1e15;
  if (n < -1e15) return -1e15;
  return n;
}

/// Igualdad profunda de valores JSON (mapas sin orden, listas con orden).
bool _deepEquals(dynamic a, dynamic b) {
  if (identical(a, b)) return true;
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final key in a.keys) {
      if (!b.containsKey(key) || !_deepEquals(a[key], b[key])) return false;
    }
    return true;
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_deepEquals(a[i], b[i])) return false;
    }
    return true;
  }
  return a == b;
}

String _slice(String value, int max) =>
    value.length > max ? value.substring(0, max) : value;

/// `sanitizeSettings` (`src/account.js:29-41`): sin claves secretas, sin
/// claves malas ni de más de 60 caracteres, con el tipo del valor por
/// defecto cuando existe (números y strings con sus topes; listas de
/// strings hasta 5 ítems; objetos con `deepClean`). Los valores por defecto
/// se conservan para lo que falte (como `load()`: `settings` se funde
/// sobre `DEFAULT_SETTINGS`).
Map<String, dynamic> _sanitizeSettings(
  dynamic raw,
  Map<String, dynamic> defaults,
) {
  final out = Map<String, dynamic>.from(defaults);
  if (raw is! Map) return out;
  for (final entry in raw.entries) {
    final key = entry.key.toString();
    if (secretSettingKeys.contains(key) ||
        _badKeys.contains(key) ||
        key.length > 60) {
      continue;
    }
    final value = entry.value;
    final def = defaults[key];
    if (def != null && value != null) {
      final sameType =
          value.runtimeType == def.runtimeType ||
          (def is num && value is num) ||
          (def is List && value is List) ||
          (def is Map && value is Map);
      if (!sameType) continue;
    }
    if (value is String) {
      out[key] = _slice(value, 300);
    } else if (value is num) {
      out[key] = value.isFinite ? value : (def is num ? def : 0);
    } else if (value is bool) {
      out[key] = value;
    } else if (value is List &&
        value.every((item) => item is String) &&
        jsonEncode(value).length < 2000) {
      out[key] = value
          .take(5)
          .map((item) => _slice(item as String, 120))
          .toList();
    } else if (value is Map && jsonEncode(value).length < 2000) {
      out[key] = _deepClean(value, 0, _NodeCounter());
    }
    // Cualquier otro tipo se descarta (se conserva el valor por defecto).
  }
  return out;
}

/// Repara las entradas del mazo (`sanitizeState`, `src/account.js:66`):
/// entradas no-mapa se eliminan; `en`/`es` a 400 caracteres;
/// `ef`/`int`/`reps`/`due`/`lapses` con `clampNum`.
bool _repairDeck(Map<String, dynamic> deck) {
  var changed = false;
  for (final key in deck.keys.toList()) {
    final entry = deck[key];
    if (entry is! Map) {
      deck.remove(key);
      changed = true;
      continue;
    }
    final card = Map<String, dynamic>.from(entry);
    card['en'] = _slice(card['en']?.toString() ?? '', 400);
    card['es'] = _slice(card['es']?.toString() ?? '', 400);
    for (final field in <String>['ef', 'int', 'reps', 'due', 'lapses']) {
      if (card.containsKey(field)) card[field] = _clampNum(card[field]);
    }
    if (!_deepEquals(card, entry)) changed = true;
    deck[key] = card;
  }
  return changed;
}

/// Repara `hard` (`src/account.js:67`): `w` a 80 caracteres, `n`/`t` con
/// `clampNum`, `note` a 300 caracteres.
bool _repairHard(Map<String, dynamic> hard) {
  var changed = false;
  for (final key in hard.keys.toList()) {
    final entry = hard[key];
    if (entry is! Map) {
      hard.remove(key);
      changed = true;
      continue;
    }
    final item = Map<String, dynamic>.from(entry);
    item['w'] = _slice(item['w']?.toString() ?? '', 80);
    item['n'] = _clampNum(item['n']);
    item['t'] = _clampNum(item['t']);
    if (item['note'] != null) {
      item['note'] = _slice(item['note'].toString(), 300);
    }
    if (!_deepEquals(item, entry)) changed = true;
    hard[key] = item;
  }
  return changed;
}

/// Repara `snd` (`src/account.js:70`): cada valor debe ser lista de mapas.
bool _repairSnd(Map<String, dynamic> snd) {
  var changed = false;
  for (final key in snd.keys.toList()) {
    final entry = snd[key];
    if (entry is! List) {
      snd.remove(key);
      changed = true;
      continue;
    }
    final kept = entry.whereType<Map>().toList();
    if (kept.length != entry.length) changed = true;
    snd[key] = kept;
  }
  return changed;
}

/// Repara `tukiSkin` (`src/state.js:35-38`): `hand`/`plumage` con valor por
/// defecto y `owned` como lista que incluye ambos.
bool _repairTukiSkin(Map<String, dynamic> skin, Map<String, dynamic> template) {
  var changed = false;
  if (skin['hand'] is! String || (skin['hand'] as String).isEmpty) {
    skin['hand'] = 'none';
    changed = true;
  }
  if (skin['plumage'] is! String || (skin['plumage'] as String).isEmpty) {
    skin['plumage'] = 'classic';
    changed = true;
  }
  final owned = skin['owned'];
  final List<dynamic> ownedList;
  if (owned is List) {
    ownedList = owned.whereType<String>().toList();
  } else {
    ownedList = <dynamic>[];
    changed = true;
  }
  if (!ownedList.contains('hand:none')) {
    ownedList.add('hand:none');
    changed = true;
  }
  if (!ownedList.contains('plumage:classic')) {
    ownedList.add('plumage:classic');
    changed = true;
  }
  if (!_deepEquals(ownedList, owned)) changed = true;
  skin['owned'] = ownedList;
  if (skin['hat'] is! String) {
    skin['hat'] = template['hat'];
    changed = true;
  }
  if (skin['outfit'] is! String) {
    skin['outfit'] = template['outfit'];
    changed = true;
  }
  return changed;
}

/// Repara `placementFree` (`src/account.js:61`): solo sobrevive si es un
/// mapa con un nivel válido; si no, `null`.
dynamic _repairPlacementFree(dynamic value) {
  if (value is! Map) return null;
  final level = value['level'];
  if (level is! String || !_placementFreeLevels.contains(level)) return null;
  final foci = value['foci'];
  final weak = value['weak'];
  final scores = value['scores'];
  return <String, dynamic>{
    'date': _slice(value['date']?.toString() ?? '', 20),
    'level': level,
    'foci': foci is List
        ? foci.take(3).map((f) => _slice(f.toString(), 200)).toList()
        : <dynamic>[],
    'summary_es': _slice(value['summary_es']?.toString() ?? '', 500),
    'scores': scores is Map ? scores : <String, dynamic>{},
    'azurePct': _clampNum(value['azurePct']),
    'weak': weak is List ? weak.take(3).toList() : <dynamic>[],
  };
}

/// Parsea un blob F1 y lo repara POR CAMPO (nunca `fresh()` total por un
/// solo campo malo).
///
/// Semántica PWA: `load()` (`src/state.js:24-44`) rellena los campos
/// ausentes desde el estado nuevo y migra v1→v2 con `placement='legacy'`
/// si había progreso; `sanitizeState` (`src/account.js:43-73`) repara
/// tipos por campo (números con `clampNum`, mapas que no son mapas a `{}`,
/// listas que no son listas a `[]`, entradas no-mapa eliminadas).
///
/// Lanza [ProgressUnparseable] si el JSON no parsea, no es un objeto o es
/// demasiado grande/dañado, y [ProgressVersionNotSupported] si `v>2` o si
/// `v` tiene un tipo incompatible. El [nowMs] fija la hora de los valores
/// por defecto dependientes del reloj (`heartTs`, `mt`, como `fresh()`).
RepairedProgress parseAndRepairProgress(String raw, {int? nowMs}) {
  final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
  dynamic decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException catch (e) {
    throw ProgressUnparseable('JSON inválido: ${e.message}');
  }
  if (decoded is! Map) {
    throw const ProgressUnparseable('El progreso no es un objeto JSON.');
  }
  final droppedKeys = <String>[];
  final cleaned = _deepClean(decoded, 0, _NodeCounter(), droppedKeys);
  if (cleaned is! Map<String, dynamic>) {
    throw const ProgressUnparseable('El progreso no es un objeto JSON.');
  }

  // Versión (`src/state.js:28`: `oldV = S.v || 1`).
  final vRaw = cleaned['v'];
  final int sourceVersion;
  if (vRaw == null) {
    sourceVersion = 1;
  } else if (vRaw is num) {
    sourceVersion = vRaw.toInt();
  } else {
    throw const ProgressVersionNotSupported(
      'La versión del progreso tiene un tipo incompatible.',
    );
  }
  if (sourceVersion > 2) {
    throw ProgressVersionNotSupported(
      'Progreso de una versión más nueva (v$sourceVersion); no se migró.',
    );
  }
  final effectiveVersion = sourceVersion < 1 ? 1 : sourceVersion;

  // Plantilla de valores por defecto = estado nuevo (`fresh()`).
  final template = UserProgress(heartTs: now, mt: now).toJson();
  final repaired = <String, dynamic>{};
  final repairedFields = <String>[];
  final filledDefaults = <String>[];

  // Campos desconocidos: opacos, se preservan tal cual (R-F0-18).
  for (final entry in cleaned.entries) {
    if (!template.containsKey(entry.key)) repaired[entry.key] = entry.value;
  }

  for (final key in template.keys) {
    if (!cleaned.containsKey(key)) {
      repaired[key] = template[key];
      filledDefaults.add(key);
      continue;
    }
    final want = template[key];
    final value = cleaned[key];

    // Campos anulables con regla propia (`sanitizeState`, `:58-61`).
    if (key == 'lastDay') {
      repaired[key] = value is String ? _slice(value, 40) : null;
    } else if (key == 'placement') {
      if (value is String) {
        repaired[key] = _slice(value, 40);
      } else if (value is Map) {
        repaired[key] = value;
      } else {
        repaired[key] = null;
      }
    } else if (key == 'chatProfile') {
      repaired[key] = value is String ? _slice(value, 600) : null;
    } else if (key == 'placementFree') {
      repaired[key] = _repairPlacementFree(value);
    } else if (want is num) {
      repaired[key] = _clampNum(value).toInt();
    } else if (want is bool) {
      repaired[key] = value is bool ? value : want;
    } else if (want is List) {
      if (value is! List) {
        repaired[key] = <dynamic>[];
      } else if (key == 'sumPending') {
        repaired[key] = value;
      } else {
        final filtered = value
            .whereType<Map>()
            .map((entry) => Map<String, dynamic>.from(entry))
            .take(100)
            .toList();
        if (key == 'convoItems') {
          for (final item in filtered) {
            item['en'] = _slice(item['en']?.toString() ?? '', 400);
            if (item['es'] != null) {
              item['es'] = _slice(item['es'].toString(), 400);
            }
            item['ts'] = _clampNum(item['ts']);
          }
        }
        repaired[key] = filtered;
      }
    } else if (want is Map) {
      if (value is! Map) {
        repaired[key] = want is Map<String, dynamic>
            ? Map<String, dynamic>.from(want)
            : <String, dynamic>{};
      } else {
        final map = Map<String, dynamic>.from(value);
        if (key == 'settings') {
          final templateSettings = Map<String, dynamic>.from(
            template['settings'] as Map,
          );
          final sanitized = _sanitizeSettings(value, templateSettings);
          final mergedRaw = <String, dynamic>{...templateSettings, ...map};
          repaired[key] = sanitized;
          if (!_deepEquals(sanitized, mergedRaw)) {
            repairedFields.add(key);
          }
          continue;
        }
        var changed = false;
        switch (key) {
          case 'deck':
            changed = _repairDeck(map);
          case 'hard':
            changed = _repairHard(map);
          case 'snd':
            changed = _repairSnd(map);
          case 'tukiSkin':
            changed = _repairTukiSkin(
              map,
              Map<String, dynamic>.from(template['tukiSkin'] as Map),
            );
          case 'tc':
          case 'pd':
          case 'chests':
            changed = false;
          case 'badges':
          case 'unitsDone':
          case 'quests':
            // Valores numéricos (`badges[id] = timestamp`,
            // `unitsDone[id] = ms`, `quests[clave] = 1`): no son mapas,
            // así que `objMap` no aplica; se conservan con `clampNum`.
            for (final entryKey in map.keys.toList()) {
              final entryValue = map[entryKey];
              if (entryValue is num || entryValue is String) {
                final numeric = _clampNum(entryValue);
                if (!_deepEquals(numeric, entryValue)) changed = true;
                map[entryKey] = numeric;
              } else {
                map.remove(entryKey);
                changed = true;
              }
            }
          default:
            // `objMap` (`src/account.js:64-65`): entradas que no son
            // mapas se eliminan.
            for (final entryKey in map.keys.toList()) {
              if (map[entryKey] is! Map) {
                map.remove(entryKey);
                changed = true;
              }
            }
        }
        repaired[key] = map;
        if (changed) repairedFields.add(key);
        continue;
      }
    } else {
      repaired[key] = value;
    }

    if (!_deepEquals(repaired[key], value)) repairedFields.add(key);
  }

  // Migración v1→v2 (`src/state.js:44`): `v = 2` y `placement='legacy'`
  // si había progreso. Solo afecta a esta vista reparada: el blob
  // guardado sigue siendo el raw verbatim (PLAN §B.5, equivalencia).
  var legacyPlacement = false;
  repaired['v'] = 2;
  if (effectiveVersion == 1) {
    final done = repaired['done'];
    final xp = repaired['xp'];
    final hadProgress =
        (done is Map && done.isNotEmpty) || (xp is num && xp > 0);
    if (hadProgress && repaired['placement'] == null) {
      repaired['placement'] = 'legacy';
      legacyPlacement = true;
    }
  }

  return RepairedProgress(
    parsed: repaired,
    sourceVersion: effectiveVersion,
    legacyPlacement: legacyPlacement,
    repairedFields: <String>[
      ...{...repairedFields, ...droppedKeys},
    ],
    filledDefaults: filledDefaults,
  );
}

// ---------------------------------------------------------------------------
// Orquestador.
// ---------------------------------------------------------------------------

/// Resultado de [migratePrefsToSqflite].
enum MigrationOutcome {
  /// Migración completada y verificada por checksum.
  migrated,

  /// El marcador ya decía `done` y el almacén tiene el blob.
  alreadyDone,

  /// No hay clave `tuki_flutter.v1` en prefs: nada que migrar.
  notNeeded,

  /// Versión más nueva (v>2) o `v` con tipo incompatible: no se migra,
  /// original íntegro, aviso. No es cuarentena.
  notMigratedNewerVersion,

  /// Blob que no parsea o irreparable: cuarentena, vacío solo en memoria,
  /// nada escrito hasta decisión del usuario.
  quarantined,

  /// Fallo transitorio (escritura o marcador): nada quedó a medias, el
  /// siguiente arranque lo reintenta.
  failed,
}

/// Resultado de una ejecución de la migración.
class MigrationResult {
  const MigrationResult({
    required this.outcome,
    required this.message,
    this.checksum,
    this.repairedFields = const <String>[],
    this.filledDefaults = const <String>[],
    this.repairedProgress,
    this.backupWritten = false,
    this.quarantined = false,
    this.wroteNothing = false,
  });

  /// Qué pasó.
  final MigrationOutcome outcome;

  /// Aviso en español para mostrar al usuario (o `''` si no hace falta).
  final String message;

  /// Checksum verificado (solo si [outcome] es `migrated` o `alreadyDone`).
  final ProgressChecksum? checksum;

  /// Campos reparados por campo (solo si `migrated`).
  final List<String> repairedFields;

  /// Campos rellenados desde el estado nuevo (solo si `migrated`).
  final List<String> filledDefaults;

  /// Vista reparada del progreso (estado en memoria tras migrar).
  final Map<String, dynamic>? repairedProgress;

  /// Se escribió el respaldo `tuki_flutter.v1.backup-f2` en esta ejecución.
  final bool backupWritten;

  /// El blob quedó en cuarentena.
  final bool quarantined;

  /// No se escribió nada en el almacén estructurado en esta ejecución.
  final bool wroteNothing;
}

/// Migración única desde `LocalStorePrefs` (clave `tuki_flutter.v1`) al
/// almacén estructurado (PLAN §B.5, pasos 1–4 en orden).
///
/// [prefs] es el origen (normalmente `LocalStorePrefs`); [store] es el
/// destino y debe estar abierto (el llamador —`main.dart` en la
/// integración— abre el almacén antes de migrar). [now] fija la hora
/// (inyectable en tests; por defecto `DateTime.now`).
///
/// Idempotente y reanudable: si el marcador dice `done` y el almacén tiene
/// el blob, no hace nada; si el marcador es `pending`/`failed` o no existe,
/// re-ejecuta la migración completa con `INSERT OR REPLACE` por clave y
/// verifica por checksum antes de marcar `done`. Si el almacén ya tiene un
/// blob DISTINTO del raw de prefs, no lo sobrescribe (podría ser progreso
/// más nuevo) y devuelve `failed` para decisión del usuario.
Future<MigrationResult> migratePrefsToSqflite({
  required LocalStore prefs,
  required StructuredProgressStore store,
  DateTime Function()? now,
}) async {
  final clock = now ?? DateTime.now;
  final at = clock();
  final nowMs = at.millisecondsSinceEpoch;

  // 0. Marcador: si ya está hecha y el almacén tiene el blob, no migrar.
  final markerRaw = await prefs.read(migrationMarkerKey);
  final marker = markerRaw == null ? null : MigrationMarker.tryParse(markerRaw);
  if (marker?.state == MigrationState.done) {
    final existingBlob = await store.readProgressBlob();
    if (existingBlob != null) {
      return MigrationResult(
        outcome: MigrationOutcome.alreadyDone,
        message: 'La migración ya estaba hecha.',
        checksum: marker?.checksum,
      );
    }
    // Marcador `done` pero almacén vacío: inconsistencia (p. ej. borrado
    // posterior); se re-ejecuta la migración completa.
  }

  // 1. Leer el origen. Sin clave, no hay nada que migrar.
  final raw = await prefs.read(progressPrefsKey);
  if (raw == null) {
    return const MigrationResult(
      outcome: MigrationOutcome.notNeeded,
      message: 'No hay progreso anterior que migrar.',
      wroteNothing: true,
    );
  }

  // 2. Respaldo previo (con fecha, en sobre) y jamás sobrescrito.
  var backupWritten = false;
  if (!await prefs.containsKey(progressBackupKey)) {
    try {
      await prefs.write(
        progressBackupKey,
        encodeBackupEnvelope(raw: raw, at: at),
      );
      backupWritten = true;
    } catch (_) {
      return const MigrationResult(
        outcome: MigrationOutcome.failed,
        message: 'No se pudo hacer el respaldo del progreso; no se migró nada.',
        wroteNothing: true,
      );
    }
  }

  // 3. Parsear y reparar por campo.
  late final RepairedProgress repaired;
  try {
    repaired = parseAndRepairProgress(raw, nowMs: nowMs);
  } on ProgressUnparseable catch (e) {
    // Cuarentena: copia íntegra + motivo, original intacto, nada escrito.
    try {
      await prefs.write(
        progressQuarantineKey,
        jsonEncode(<String, dynamic>{
          'at': at.toIso8601String(),
          'reason': e.reason,
          'raw': raw,
        }),
      );
      await prefs.write(
        migrationMarkerKey,
        jsonEncode(
          MigrationMarker(
            state: MigrationState.failed,
            at: at,
            reason: e.reason,
          ).toJson(),
        ),
      );
    } catch (_) {
      return const MigrationResult(
        outcome: MigrationOutcome.failed,
        message: 'El progreso guardado está dañado y no se pudo poner en cuarentena; no se escribió nada.',
        wroteNothing: true,
      );
    }
    return const MigrationResult(
      outcome: MigrationOutcome.quarantined,
      message: 'El progreso guardado está dañado y se puso en cuarentena. Puedes intentar repararlo o ver el respaldo; no se perdió nada.',
      quarantined: true,
      wroteNothing: true,
    );
  } on ProgressVersionNotSupported catch (e) {
    // Versión más nueva: no migrar, original íntegro, aviso. Sin cuarentena.
    try {
      await prefs.write(
        migrationMarkerKey,
        jsonEncode(
          MigrationMarker(
            state: MigrationState.failed,
            at: at,
            reason: e.reason,
          ).toJson(),
        ),
      );
    } catch (_) {
      // El marcador es informativo; el rechazo ya es el resultado.
    }
    return MigrationResult(
      outcome: MigrationOutcome.notMigratedNewerVersion,
      message: 'Tu progreso es de una versión más nueva y no se migró. El original queda intacto.',
      wroteNothing: true,
    );
  }

  // 4. Escribir blob verbatim + tablas en UNA sola transacción.
  final checksum = computeChecksum(repaired.parsed);
  final rows = deriveRowsFromParsed(repaired.parsed);
  try {
    // Guarda anti-sobrescritura: si el almacén ya tiene un blob distinto
    // (progreso más nuevo que el de prefs), no se toca.
    final existingBlob = await store.readProgressBlob();
    if (existingBlob != null && existingBlob != raw) {
      return const MigrationResult(
        outcome: MigrationOutcome.failed,
        message: 'El almacén ya tiene un progreso distinto al anterior; no se sobrescribió nada.',
        wroteNothing: true,
      );
    }
    await store.writeProgressInTransaction(
      blob: raw,
      deck: rows.deck,
      done: rows.done,
      days: rows.days,
      rev: 1,
      updatedAt: nowMs,
    );

    // Verificación antes de marcar `done`: blob verbatim + tablas
    // derivadas idénticas a las derivadas de la vista reparada. (El
    // checksum del marcador describe la vista reparada, con sus valores
    // por defecto; el blob raw puede no tener esos campos, así que no se
    // compara el checksum contra el blob raw.)
    final storedBlob = await store.readProgressBlob();
    final storedDeck = await store.readAllDeck();
    final storedDone = await store.readAllDone();
    final storedDays = await store.readAllDays();
    if (storedBlob != raw ||
        !_deepEquals(storedDeck, rows.deck) ||
        !_deepEquals(storedDone, rows.done) ||
        !_deepEquals(storedDays, rows.days)) {
      await prefs.write(
        migrationMarkerKey,
        jsonEncode(
          MigrationMarker(state: MigrationState.pending, at: at).toJson(),
        ),
      );
      return const MigrationResult(
        outcome: MigrationOutcome.failed,
        message: 'La verificación de la migración no coincidió; se reintentará en el próximo arranque.',
        wroteNothing: true,
      );
    }
  } catch (_) {
    // La transacción revierte: nada quedó a medias (PLAN §B.5). El
    // siguiente arranque reintenta.
    return const MigrationResult(
      outcome: MigrationOutcome.failed,
      message: 'La migración se interrumpió; no se escribió nada y se reintentará en el próximo arranque.',
      wroteNothing: true,
    );
  }

  // 5. Marcar hecha con checksum. Si el marcador falla, el almacén ya
  // tiene los datos y el próximo arranque re-ejecuta de forma idempotente.
  try {
    await prefs.write(
      migrationMarkerKey,
      jsonEncode(
        MigrationMarker(
          state: MigrationState.done,
          checksum: checksum,
          at: at,
        ).toJson(),
      ),
    );
  } catch (_) {
    return MigrationResult(
      outcome: MigrationOutcome.failed,
      message: 'El progreso se migró pero no se pudo marcar la migración como hecha; se verificará de nuevo en el próximo arranque.',
      checksum: checksum,
      repairedFields: repaired.repairedFields,
      filledDefaults: repaired.filledDefaults,
      repairedProgress: repaired.parsed,
      backupWritten: backupWritten,
    );
  }

  return MigrationResult(
    outcome: MigrationOutcome.migrated,
    message: repaired.repairedFields.isEmpty
        ? 'Tu progreso se migró sin cambios.'
        : 'Tu progreso se migró; se repararon los campos: ${repaired.repairedFields.join(', ')}.',
    checksum: checksum,
    repairedFields: repaired.repairedFields,
    filledDefaults: repaired.filledDefaults,
    repairedProgress: repaired.parsed,
    backupWritten: backupWritten,
  );
}
