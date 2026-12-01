// Implementación `sqflite` del almacén estructurado de progreso (F2-7).
//
// Fuentes: PLAN-001 §B.5 (esquema v1, reglas de fuente canónica y
// recuperación), ACCEPTANCE-001 §3.3 (F2-T23…F2-T25b), RISKS-001 R-F2-18
// y R-F2-19 (decisión F2-D-04: `sqflite` 2.4.6 por migraciones SQL
// explícitas y consultas por campo).
//
// Reglas (PLAN §B.5):
// - Fuente canónica: la columna `progress.blob` (JSON completo verbatim,
//   incluido `unknownFields`). Las tablas `deck`/`done`/`days` son índices
//   derivados de lectura; el resto de campos vive solo en el blob.
// - Ninguna escritura toca tablas sin tocar el blob en la misma transacción.
// - Ante divergencia blob↔tablas manda el blob y las tablas se reconstruyen.
// - Modo WAL + `synchronous=NORMAL`; toda escritura de progreso es una
//   transacción (blob + tablas + `rev`); ante interrupción SQLite revierte.
// - Al abrir: `integrity_check` + comparar tablas con el blob y reconstruir
//   si divergen. Si el blob es ilegible, [open] lanza [StateError] y el
//   llamador aplica la cuarentena de la migración (nunca vacío silencioso).
// - Migraciones futuras: `onUpgrade` versionado, sin `DROP` (el esqueleto
//   queda listo; no hay v2 todavía).
//
// El camino `sqflite` real necesita platform channel (Android/iOS) y NO se
// puede ejecutar en `flutter test`; se cubre en el integration test
// `migration_flow_test.dart` (I-F2-08, CI/dispositivo). La lógica de
// decisión (derivación de filas, divergencia, checksum) es Dart puro y vive
// en `migrate_prefs_to_sqflite.dart`, testeable sin channels.

import 'dart:convert';

import 'package:sqflite/sqflite.dart';
import 'package:tukispeak/core/storage/migrate_prefs_to_sqflite.dart';

/// `LocalStore` estructurado sobre SQLite (F2-7, PLAN §B.5).
class LocalStoreSqflite implements StructuredProgressStore {
  /// Versión del esquema (`PRAGMA user_version = 1`).
  static const int schemaVersion = 1;

  /// Nombre del archivo de base de datos.
  static const String databaseFileName = 'tuki-speak.db';

  /// Modo de journal (PLAN §B.5: WAL).
  static const String journalMode = 'WAL';

  /// Modo de sincronización (PLAN §B.5: `NORMAL` con WAL).
  static const String synchronousMode = 'NORMAL';

  /// `progress`: una sola fila (`id = 1`) con el blob canónico.
  static const String createProgressTable =
      'CREATE TABLE IF NOT EXISTS progress('
      'id INTEGER PRIMARY KEY CHECK(id=1), '
      'blob TEXT NOT NULL, '
      'rev INTEGER NOT NULL, '
      'updatedAt INTEGER NOT NULL)';

  /// `deck`: índice derivado de lectura por clave de tarjeta.
  static const String createDeckTable =
      'CREATE TABLE IF NOT EXISTS deck('
      'key TEXT PRIMARY KEY, '
      'data TEXT NOT NULL)';

  /// `done`: índice derivado de lectura por lección.
  static const String createDoneTable =
      'CREATE TABLE IF NOT EXISTS done('
      'lessonId TEXT PRIMARY KEY, '
      'data TEXT NOT NULL)';

  /// `days`: índice derivado de lectura por día (`YYYY-MM-DD`).
  static const String createDaysTable =
      'CREATE TABLE IF NOT EXISTS days('
      'dayKey TEXT PRIMARY KEY, '
      'data TEXT NOT NULL)';

  /// Índice por vencimiento de tarjeta (consultas de repaso sin cargar
  /// el blob entero).
  static const String createDeckDueIndex =
      "CREATE INDEX IF NOT EXISTS idx_deck_due "
      "ON deck(json_extract(data,'\$.due'))";

  /// Índice por clave de día.
  static const String createDaysKeyIndex =
      'CREATE INDEX IF NOT EXISTS idx_days_key ON days(dayKey)';

  Database? _db;

  /// Si la base está abierta.
  bool get isOpen => _db != null;

  Database get _database {
    final db = _db;
    if (db == null) {
      throw StateError(
        'LocalStoreSqflite no está abierto; llama a open() primero.',
      );
    }
    return db;
  }

  @override
  Future<StoreOpenReport> open() async {
    final dir = await getDatabasesPath();
    final path = '$dir/$databaseFileName';
    _db = await openDatabase(
      path,
      version: schemaVersion,
      onConfigure: (db) async {
        await db.execute('PRAGMA journal_mode=$journalMode');
        await db.execute('PRAGMA synchronous=$synchronousMode');
      },
      onCreate: (db, version) async {
        await db.execute(createProgressTable);
        await db.execute(createDeckTable);
        await db.execute(createDoneTable);
        await db.execute(createDaysTable);
        await db.execute(createDeckDueIndex);
        await db.execute(createDaysKeyIndex);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        // Esqueleto versionado (PLAN §B.5): cada cambio de esquema suma
        // +1 versión y migra los datos SIN `DROP`. No hay v2 todavía;
        // cuando la haya, su paso vive aquí con su test con fixture.
        if (oldVersion < 2 && newVersion >= 2) {
          // Paso v1→v2: (pendiente de definir; nunca `DROP TABLE`).
        }
      },
    );

    // Verificación al abrir (PLAN §B.5): `integrity_check` + coherencia
    // blob↔tablas; si divergen, manda el blob y se reconstruye.
    final integrity = await _db!.rawQuery('PRAGMA integrity_check');
    final integrityOk =
        integrity.isNotEmpty && integrity.first.values.first == 'ok';
    if (!integrityOk) {
      throw StateError('La base local no pasó integrity_check al abrir.');
    }
    var rebuilt = <String>[];
    int? rev;
    final blob = await readProgressBlob();
    if (blob != null) {
      rev = await readRevision();
      final dynamic parsed = jsonDecode(blob);
      if (parsed is! Map<String, dynamic>) {
        // Blob ilegible: el llamador aplica la cuarentena de la
        // migración (nunca vacío silencioso).
        throw StateError('El blob de progreso guardado no es un objeto.');
      }
      final diverged = findDivergedTables(
        parsed: parsed,
        deck: await readAllDeck(),
        done: await readAllDone(),
        days: await readAllDays(),
      );
      if (diverged.isNotEmpty) {
        final rows = deriveRowsFromParsed(parsed);
        await writeProgressInTransaction(
          blob: blob,
          deck: rows.deck,
          done: rows.done,
          days: rows.days,
          rev: rev ?? 1,
          updatedAt: DateTime.now().millisecondsSinceEpoch,
        );
        rebuilt = diverged;
      }
    }
    return StoreOpenReport(
      integrityOk: integrityOk,
      rebuiltTables: rebuilt,
      blobRev: rev,
    );
  }

  @override
  Future<void> writeProgressInTransaction({
    required String blob,
    required Map<String, String> deck,
    required Map<String, String> done,
    required Map<String, String> days,
    required int rev,
    required int updatedAt,
  }) async {
    await _database.transaction((txn) async {
      await txn.insert('progress', <String, Object?>{
        'id': 1,
        'blob': blob,
        'rev': rev,
        'updatedAt': updatedAt,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      await _replaceDerivedSet(txn, 'deck', 'key', deck);
      await _replaceDerivedSet(txn, 'done', 'lessonId', done);
      await _replaceDerivedSet(txn, 'days', 'dayKey', days);
    });
  }

  /// Reemplaza un conjunto derivado por clave con `INSERT OR REPLACE` y
  /// borra dentro de la misma transacción las claves que ya no están.
  Future<void> _replaceDerivedSet(
    Transaction txn,
    String table,
    String keyColumn,
    Map<String, String> rows,
  ) async {
    for (final entry in rows.entries) {
      await txn.insert(table, <String, Object?>{
        keyColumn: entry.key,
        'data': entry.value,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    if (rows.isEmpty) {
      await txn.delete(table);
    } else {
      final placeholders = List<String>.filled(rows.length, '?').join(',');
      await txn.delete(
        table,
        where: '$keyColumn NOT IN ($placeholders)',
        whereArgs: rows.keys.toList(),
      );
    }
  }

  @override
  Future<String?> readProgressBlob() async {
    final rows = await _database.query(
      'progress',
      columns: <String>['blob'],
      where: 'id = ?',
      whereArgs: <Object?>[1],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['blob'] as String?;
  }

  @override
  Future<int?> readRevision() async {
    final rows = await _database.query(
      'progress',
      columns: <String>['rev'],
      where: 'id = ?',
      whereArgs: <Object?>[1],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['rev'] as int?;
  }

  @override
  Future<Map<String, String>> readDeckDue(int nowMs) async {
    final rows = await _database.query(
      'deck',
      columns: <String>['key', 'data'],
      where: "json_extract(data,'\$.due') <= ?",
      whereArgs: <Object?>[nowMs],
      orderBy: "json_extract(data,'\$.due') ASC",
    );
    return <String, String>{
      for (final row in rows) row['key'] as String: row['data'] as String,
    };
  }

  @override
  Future<String?> readDeckEntry(String key) async =>
      _readDerivedEntry('deck', 'key', key);

  @override
  Future<String?> readDoneEntry(String lessonId) async =>
      _readDerivedEntry('done', 'lessonId', lessonId);

  @override
  Future<String?> readDayEntry(String dayKey) async =>
      _readDerivedEntry('days', 'dayKey', dayKey);

  Future<String?> _readDerivedEntry(
    String table,
    String keyColumn,
    String key,
  ) async {
    final rows = await _database.query(
      table,
      columns: <String>['data'],
      where: '$keyColumn = ?',
      whereArgs: <Object?>[key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['data'] as String?;
  }

  @override
  Future<Map<String, String>> readAllDeck() async =>
      _readAllDerived('deck', 'key');

  @override
  Future<Map<String, String>> readAllDone() async =>
      _readAllDerived('done', 'lessonId');

  @override
  Future<Map<String, String>> readAllDays() async =>
      _readAllDerived('days', 'dayKey');

  Future<Map<String, String>> _readAllDerived(
    String table,
    String keyColumn,
  ) async {
    final rows = await _database.query(
      table,
      columns: <String>[keyColumn, 'data'],
    );
    return <String, String>{
      for (final row in rows) row[keyColumn] as String: row['data'] as String,
    };
  }

  @override
  Future<void> rebuildDerivedFromBlob() async {
    final blob = await readProgressBlob();
    if (blob == null) return;
    final dynamic parsed = jsonDecode(blob);
    if (parsed is! Map<String, dynamic>) {
      throw StateError('El blob de progreso guardado no es un objeto.');
    }
    final rows = deriveRowsFromParsed(parsed);
    await writeProgressInTransaction(
      blob: blob,
      deck: rows.deck,
      done: rows.done,
      days: rows.days,
      rev: await readRevision() ?? 1,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
  }

  @override
  Future<void> close() async {
    await _db?.close();
    _db = null;
  }
}
