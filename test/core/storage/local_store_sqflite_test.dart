// Tests del almacén estructurado `sqflite` (F2-7, I-F2-07).
//
// `sqflite` necesita platform channel (Android/iOS) y NO se puede abrir en
// `flutter test` (sin `sqflite_common_ffi`, que no se añade como
// dependencia). Por eso este archivo prueba dos cosas sin channels:
//
// 1. La superficie real de [LocalStoreSqflite]: constantes del esquema v1
//    (PLAN §B.5), construcción e `isOpen` inicial.
// 2. El contrato de [StructuredProgressStore] con un falso en memoria que
//    replica la semántica del real: escritura transaccional atómica,
//    `INSERT OR REPLACE` por clave, lectura por `due`/`dayKey` y
//    reconstrucción desde el blob ante divergencia (el blob manda).
//
// El camino `sqflite` real se cubre en el integration test
// `migration_flow_test.dart` (I-F2-08, CI/dispositivo).

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:tukispeak/core/storage/local_store_sqflite.dart';
import 'package:tukispeak/core/storage/migrate_prefs_to_sqflite.dart';

/// Falso en memoria de [StructuredProgressStore] con la semántica del
/// [LocalStoreSqflite] real: escritura atómica por transacción (se prepara
/// el estado nuevo y se aplica de una vez), `INSERT OR REPLACE` por clave
/// con borrado de claves ausentes, y reconstrucción desde el blob.
class InMemoryStructuredStore implements StructuredProgressStore {
  String? blob;
  int? rev;
  int? updatedAt;
  Map<String, String> deck = <String, String>{};
  Map<String, String> done = <String, String>{};
  Map<String, String> days = <String, String>{};
  bool failNextWrite = false;
  bool opened = false;

  @override
  Future<StoreOpenReport> open() async {
    opened = true;
    final rebuilt = <String>[];
    if (blob != null) {
      final parsed = jsonDecode(blob!) as Map<String, dynamic>;
      final diverged = findDivergedTables(
        parsed: parsed,
        deck: deck,
        done: done,
        days: days,
      );
      if (diverged.isNotEmpty) {
        await rebuildDerivedFromBlob();
        rebuilt.addAll(diverged);
      }
    }
    return StoreOpenReport(
      integrityOk: true,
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
    if (failNextWrite) {
      failNextWrite = false;
      throw StateError('Fallo simulado de escritura.');
    }
    this.blob = blob;
    this.deck = Map<String, String>.of(deck);
    this.done = Map<String, String>.of(done);
    this.days = Map<String, String>.of(days);
    this.rev = rev;
    this.updatedAt = updatedAt;
  }

  @override
  Future<String?> readProgressBlob() async => blob;

  @override
  Future<int?> readRevision() async => rev;

  @override
  Future<Map<String, String>> readDeckDue(int nowMs) async {
    final dueEntries = <MapEntry<String, int>>[];
    for (final entry in deck.entries) {
      final parsed = jsonDecode(entry.value) as Map<String, dynamic>;
      final due = parsed['due'];
      if (due is num && due <= nowMs) {
        dueEntries.add(MapEntry(entry.key, due.toInt()));
      }
    }
    dueEntries.sort((a, b) => a.value.compareTo(b.value));
    return <String, String>{
      for (final entry in dueEntries) entry.key: deck[entry.key]!,
    };
  }

  @override
  Future<String?> readDeckEntry(String key) async => deck[key];

  @override
  Future<String?> readDoneEntry(String lessonId) async => done[lessonId];

  @override
  Future<String?> readDayEntry(String dayKey) async => days[dayKey];

  @override
  Future<Map<String, String>> readAllDeck() async =>
      Map<String, String>.of(deck);

  @override
  Future<Map<String, String>> readAllDone() async =>
      Map<String, String>.of(done);

  @override
  Future<Map<String, String>> readAllDays() async =>
      Map<String, String>.of(days);

  @override
  Future<void> rebuildDerivedFromBlob() async {
    final current = blob;
    if (current == null) return;
    final parsed = jsonDecode(current) as Map<String, dynamic>;
    final rows = deriveRowsFromParsed(parsed);
    await writeProgressInTransaction(
      blob: current,
      deck: rows.deck,
      done: rows.done,
      days: rows.days,
      rev: rev ?? 1,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
  }

  @override
  Future<void> close() async {}
}

/// Blob de ejemplo con mazo, `done` y `days` para las lecturas.
const String sampleBlob =
    '{"v":2,"xp":60,"coins":120,'
    '"done":{"novice-greetings":{"times":1,"best":80,"last":1000}},'
    '"deck":{'
    '"w:hello":{"en":"hello","due":1000},'
    '"w:bye":{"en":"bye","due":3000},'
    '"w:thanks":{"en":"thanks","due":2000}},'
    '"days":{"2026-11-24":{"xp":20,"n":1}}}';

void main() {
  group('LocalStoreSqflite: esquema v1 (PLAN §B.5)', () {
    test('versión del esquema y nombre de la base', () {
      expect(LocalStoreSqflite.schemaVersion, 1);
      expect(LocalStoreSqflite.databaseFileName, 'tuki-speak.db');
    });

    test('modo WAL + synchronous NORMAL', () {
      expect(LocalStoreSqflite.journalMode, 'WAL');
      expect(LocalStoreSqflite.synchronousMode, 'NORMAL');
    });

    test('tabla progress: una fila (id=1) con blob, rev y updatedAt', () {
      expect(
        LocalStoreSqflite.createProgressTable,
        contains('CREATE TABLE IF NOT EXISTS progress('),
      );
      expect(
        LocalStoreSqflite.createProgressTable,
        contains('id INTEGER PRIMARY KEY CHECK(id=1)'),
      );
      expect(
        LocalStoreSqflite.createProgressTable,
        contains('blob TEXT NOT NULL'),
      );
      expect(
        LocalStoreSqflite.createProgressTable,
        contains('rev INTEGER NOT NULL'),
      );
      expect(
        LocalStoreSqflite.createProgressTable,
        contains('updatedAt INTEGER NOT NULL'),
      );
    });

    test('tablas derivadas deck/done/days con clave primaria de texto', () {
      expect(
        LocalStoreSqflite.createDeckTable,
        contains('CREATE TABLE IF NOT EXISTS deck('),
      );
      expect(
        LocalStoreSqflite.createDeckTable,
        contains('key TEXT PRIMARY KEY'),
      );
      expect(
        LocalStoreSqflite.createDoneTable,
        contains('CREATE TABLE IF NOT EXISTS done('),
      );
      expect(
        LocalStoreSqflite.createDoneTable,
        contains('lessonId TEXT PRIMARY KEY'),
      );
      expect(
        LocalStoreSqflite.createDaysTable,
        contains('CREATE TABLE IF NOT EXISTS days('),
      );
      expect(
        LocalStoreSqflite.createDaysTable,
        contains('dayKey TEXT PRIMARY KEY'),
      );
    });

    test('índices idx_deck_due (json_extract due) e idx_days_key', () {
      expect(
        LocalStoreSqflite.createDeckDueIndex,
        contains('CREATE INDEX IF NOT EXISTS idx_deck_due'),
      );
      expect(
        LocalStoreSqflite.createDeckDueIndex,
        contains("json_extract(data,'\$.due')"),
      );
      expect(
        LocalStoreSqflite.createDaysKeyIndex,
        contains('CREATE INDEX IF NOT EXISTS idx_days_key'),
      );
      expect(LocalStoreSqflite.createDaysKeyIndex, contains('days(dayKey)'));
    });

    test('la instancia real se construye cerrada (sin abrir channels)', () {
      final store = LocalStoreSqflite();
      expect(store.isOpen, isFalse);
    });
  });

  group('StructuredProgressStore: contrato (falso en memoria)', () {
    late InMemoryStructuredStore store;

    setUp(() async {
      store = InMemoryStructuredStore();
      await store.open();
    });

    Future<void> seedSample() async {
      final parsed = jsonDecode(sampleBlob) as Map<String, dynamic>;
      final rows = deriveRowsFromParsed(parsed);
      await store.writeProgressInTransaction(
        blob: sampleBlob,
        deck: rows.deck,
        done: rows.done,
        days: rows.days,
        rev: 1,
        updatedAt: 1000,
      );
    }

    test('apertura: informe con integrityOk y rev null sin datos', () async {
      final fresh = InMemoryStructuredStore();
      final report = await fresh.open();
      expect(report.integrityOk, isTrue);
      expect(report.rebuiltTables, isEmpty);
      expect(report.blobRev, isNull);
    });

    test(
      'escritura transaccional: blob + tablas en una sola operación',
      () async {
        await seedSample();

        expect(await store.readProgressBlob(), sampleBlob);
        expect(await store.readRevision(), 1);
        expect((await store.readAllDeck()).keys, <String>{
          'w:hello',
          'w:bye',
          'w:thanks',
        });
        expect((await store.readAllDone()).keys, <String>{'novice-greetings'});
        expect((await store.readAllDays()).keys, <String>{'2026-11-24'});
      },
    );

    test(
      'lectura por due: solo vencidas, ordenadas por due ascendente',
      () async {
        await seedSample();

        final dueAt2000 = await store.readDeckDue(2000);
        expect(dueAt2000.keys.toList(), <String>['w:hello', 'w:thanks']);

        final dueAt500 = await store.readDeckDue(500);
        expect(dueAt500, isEmpty);

        final dueAt3000 = await store.readDeckDue(3000);
        expect(dueAt3000.keys.toList(), <String>[
          'w:hello',
          'w:thanks',
          'w:bye',
        ]);
      },
    );

    test('lectura por dayKey y por lessonId', () async {
      await seedSample();

      final day = await store.readDayEntry('2026-11-24');
      expect(jsonDecode(day!), <String, dynamic>{'xp': 20, 'n': 1});
      expect(await store.readDayEntry('2026-11-25'), isNull);

      final done = await store.readDoneEntry('novice-greetings');
      expect(jsonDecode(done!), <String, dynamic>{
        'times': 1,
        'best': 80,
        'last': 1000,
      });
      expect(await store.readDoneEntry('otra-leccion'), isNull);

      final card = await store.readDeckEntry('w:hello');
      expect(jsonDecode(card!), <String, dynamic>{'en': 'hello', 'due': 1000});
      expect(await store.readDeckEntry('w:ausente'), isNull);
    });

    test('escritura fallida no aplica nada (atomicidad)', () async {
      await seedSample();
      store.failNextWrite = true;

      await expectLater(
        store.writeProgressInTransaction(
          blob: '{"v":2,"xp":999}',
          deck: <String, String>{},
          done: <String, String>{},
          days: <String, String>{},
          rev: 2,
          updatedAt: 2000,
        ),
        throwsStateError,
      );

      // Nada cambió: ni blob, ni tablas, ni rev.
      expect(await store.readProgressBlob(), sampleBlob);
      expect(await store.readRevision(), 1);
      expect((await store.readAllDeck()).length, 3);
      expect((await store.readAllDone()).length, 1);
    });

    test('divergencia: el blob manda y las tablas se reconstruyen', () async {
      await seedSample();
      // Manipulación de la tabla derivada (simula corrupción parcial).
      store.deck['w:hello'] = '{"en":"tampered","due":1000}';
      store.deck.remove('w:thanks');
      store.done.clear();

      final report = await store.open();

      expect(report.rebuiltTables, unorderedEquals(<String>['deck', 'done']));
      expect(await store.readProgressBlob(), sampleBlob);
      expect((await store.readAllDeck()).keys, <String>{
        'w:hello',
        'w:bye',
        'w:thanks',
      });
      expect(
        jsonDecode((await store.readDeckEntry('w:hello'))!),
        <String, dynamic>{'en': 'hello', 'due': 1000},
      );
      expect((await store.readAllDone()).keys, <String>{'novice-greetings'});
    });

    test('re-escritura idempotente (INSERT OR REPLACE por clave)', () async {
      await seedSample();
      final parsed = jsonDecode(sampleBlob) as Map<String, dynamic>;
      final rows = deriveRowsFromParsed(parsed);

      await store.writeProgressInTransaction(
        blob: sampleBlob,
        deck: rows.deck,
        done: rows.done,
        days: rows.days,
        rev: 1,
        updatedAt: 1000,
      );

      expect((await store.readAllDeck()).length, 3);
      expect((await store.readAllDone()).length, 1);
      expect((await store.readAllDays()).length, 1);
      expect(await store.readProgressBlob(), sampleBlob);
    });

    test('la re-escritura borra las claves que ya no están', () async {
      await seedSample();
      const smallerBlob =
          '{"v":2,"xp":60,"coins":120,'
          '"done":{},"deck":{"w:hello":{"en":"hello","due":1000}},"days":{}}';
      final parsed = jsonDecode(smallerBlob) as Map<String, dynamic>;
      final rows = deriveRowsFromParsed(parsed);

      await store.writeProgressInTransaction(
        blob: smallerBlob,
        deck: rows.deck,
        done: rows.done,
        days: rows.days,
        rev: 2,
        updatedAt: 2000,
      );

      expect((await store.readAllDeck()).keys, <String>{'w:hello'});
      expect(await store.readAllDone(), isEmpty);
      expect(await store.readAllDays(), isEmpty);
      expect(await store.readRevision(), 2);
      expect(await store.readProgressBlob(), smallerBlob);
    });
  });
}
