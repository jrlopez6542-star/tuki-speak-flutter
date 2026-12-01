// Tests de la migración `SharedPreferences` → almacén estructurado (F2-7).
//
// Cubre ACCEPTANCE-001 §3.3: F2-T23, F2-T24, F2-T24b, F2-T25 y F2-T25b.
// Toda la lógica de decisión es Dart puro y se prueba con un almacén falso
// en memoria que implementa [StructuredProgressStore] con la misma
// semántica transaccional (escritura atómica: o se aplica todo o nada).
// El camino `sqflite` real necesita platform channel y se cubre en el
// integration test `migration_flow_test.dart` (I-F2-08, CI/dispositivo).

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:tukispeak/core/storage/local_store.dart';
import 'package:tukispeak/core/storage/migrate_prefs_to_sqflite.dart';
import 'package:tukispeak/features/progress/domain/user_progress.dart';

// ---------------------------------------------------------------------------
// Falsos.
// ---------------------------------------------------------------------------

/// `LocalStore` en memoria (origen de la migración).
class FakePrefsStore implements LocalStore {
  final Map<String, String> values = <String, String>{};

  @override
  Future<bool> containsKey(String key) async => values.containsKey(key);

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> remove(String key) async => values.remove(key);

  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<void> clear() async => values.clear();
}

/// `StructuredProgressStore` en memoria con semántica transaccional.
///
/// La escritura prepara el estado nuevo y lo aplica de una vez; si
/// [failNextWrite] está activo, lanza antes de aplicar nada (como el
/// rollback de SQLite ante una interrupción). [open] espeja el `open()`
/// real: verifica blob↔tablas y reconstruye si divergen.
class FakeStructuredStore implements StructuredProgressStore {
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

// ---------------------------------------------------------------------------
// Fixtures.
// ---------------------------------------------------------------------------

/// Hora fija para los tests (determinista).
final DateTime fixedNow = DateTime(2026, 11, 25, 11, 0);

/// Blob F1 realista construido como lo escribe F1
/// (`jsonEncode(state.toJson())`): `done`, `xp`, `coins`, `deck`,
/// `snd`/`ear`/`wd`, `days`, `sessions`, `streak` y `unknownFields`.
String realisticF1Blob() {
  final progress = UserProgress(
    xp: 120,
    coins: 320,
    streak: 3,
    bestStreak: 5,
    sessions: 4,
    lastDay: '2026-11-24',
    done: <String, dynamic>{
      'novice-greetings': <String, dynamic>{
        'times': 2,
        'best': 92,
        'last': 1795000000000,
      },
    },
    deck: <String, dynamic>{
      'w:hello': <String, dynamic>{
        'en': 'hello',
        'es': 'hola',
        'kind': 'word',
        'lesson': 'novice-greetings',
        'ef': 2.5,
        'int': 1,
        'reps': 1,
        'due': 1795000000000,
        'lapses': 0,
        'added': 1794900000000,
      },
      's:good morning': <String, dynamic>{
        'en': 'good morning',
        'es': 'buenos días',
        'kind': 'sentence',
        'lesson': 'novice-greetings',
        'ef': 2.5,
        'int': 0,
        'reps': 0,
        'due': 1796000000000,
        'lapses': 0,
        'added': 1794900000000,
      },
    },
    days: <String, dynamic>{
      '2026-11-24': <String, dynamic>{'xp': 40, 'n': 2, 'sum': 180},
    },
    snd: <String, dynamic>{
      'h': <dynamic>[
        <String, dynamic>{'t': 1794900000000, 's': 88},
      ],
    },
    ear: <String, dynamic>{
      'h': <String, dynamic>{'r': 3, 'w': 1},
    },
    wd: <String, dynamic>{
      'hello': <String, dynamic>{
        'n': 2,
        'sum': 170,
        'last': 85,
        't': 1794900000000,
        'disp': 'hello',
      },
    },
    unknownFields: <String, dynamic>{
      'futureFlag': true,
      'customNote': 'nota del futuro',
    },
  );
  return jsonEncode(progress.toJson());
}

/// El mismo blob F1 como mapa, para construir variantes por test.
Map<String, dynamic> realisticF1Json() =>
    jsonDecode(realisticF1Blob()) as Map<String, dynamic>;

void main() {
  late FakePrefsStore prefs;
  late FakeStructuredStore store;

  setUp(() async {
    prefs = FakePrefsStore();
    store = FakeStructuredStore();
    await store.open();
  });

  Future<MigrationResult> runMigration() =>
      migratePrefsToSqflite(prefs: prefs, store: store, now: () => fixedNow);

  Future<MigrationMarker?> readMarker() async {
    final raw = await prefs.read(migrationMarkerKey);
    if (raw == null) return null;
    return MigrationMarker.tryParse(raw);
  }

  group('F2-T23: migración F1 → F2 íntegra', () {
    test('migración íntegra con blob F1 realista', () async {
      final raw = realisticF1Blob();
      await prefs.write(progressPrefsKey, raw);

      final result = await runMigration();

      expect(result.outcome, MigrationOutcome.migrated);
      expect(
        result.checksum,
        const ProgressChecksum(done: 1, deck: 2, days: 1, xp: 120, coins: 320),
      );
      expect(result.repairedFields, isEmpty);
      expect(result.backupWritten, isTrue);
      expect(result.quarantined, isFalse);

      // Blob verbatim: la columna guarda el string raw F1 sin re-serializar.
      expect(await store.readProgressBlob(), raw);
      // Equivalencia semántica: JSON parseado igual + unknownFields idénticos.
      final storedParsed =
          jsonDecode((await store.readProgressBlob())!) as Map<String, dynamic>;
      expect(storedParsed, jsonDecode(raw));
      final storedProgress = UserProgress.fromJson(storedParsed);
      expect(storedProgress.unknownFields, <String, dynamic>{
        'futureFlag': true,
        'customNote': 'nota del futuro',
      });
      expect(storedProgress.xp, 120);
      expect(storedProgress.coins, 320);
      expect(storedProgress.streak, 3);
      expect(storedProgress.sessions, 4);

      // Tablas derivadas completas.
      expect((await store.readAllDeck()).keys, <String>{
        'w:hello',
        's:good morning',
      });
      expect((await store.readAllDone()).keys, <String>{'novice-greetings'});
      expect((await store.readAllDays()).keys, <String>{'2026-11-24'});
      expect(await store.readRevision(), 1);

      // Marcador `done` con el checksum.
      final marker = await readMarker();
      expect(marker?.state, MigrationState.done);
      expect(marker?.checksum, result.checksum);

      // Respaldo con fecha y raw verbatim; original intacto.
      final backupRaw = await prefs.read(progressBackupKey);
      expect(backupRaw, isNotNull);
      expect(decodeBackupEnvelope(backupRaw!).raw, raw);
      expect(decodeBackupEnvelope(backupRaw).at, fixedNow);
      expect(await prefs.read(progressPrefsKey), raw);
    });

    test(
      'la migración es idempotente (segunda ejecución no duplica)',
      () async {
        final raw = realisticF1Blob();
        await prefs.write(progressPrefsKey, raw);

        final first = await runMigration();
        expect(first.outcome, MigrationOutcome.migrated);

        final second = await runMigration();
        expect(second.outcome, MigrationOutcome.alreadyDone);
        expect(second.checksum, first.checksum);

        // Ni una fila duplicada: los conteos son los mismos.
        expect((await store.readAllDeck()).length, 2);
        expect((await store.readAllDone()).length, 1);
        expect((await store.readAllDays()).length, 1);
        expect(await store.readProgressBlob(), raw);
        expect(await store.readRevision(), 1);

        // El respaldo no se reescribió.
        final backupRaw = await prefs.read(progressBackupKey);
        expect(decodeBackupEnvelope(backupRaw!).at, fixedNow);
      },
    );

    test(
      'la migración es reanudable (marcador pending + base parcial)',
      () async {
        final raw = realisticF1Blob();
        await prefs.write(progressPrefsKey, raw);
        // Interrupción simulada: el blob ya está pero las tablas están a
        // medias y el marcador quedó en `pending`.
        store.blob = raw;
        store.rev = 1;
        store.deck = <String, String>{
          'w:hello': jsonEncode(
            (jsonDecode(raw) as Map<String, dynamic>)['deck']['w:hello'],
          ),
        };
        await prefs.write(
          migrationMarkerKey,
          jsonEncode(
            MigrationMarker(
              state: MigrationState.pending,
              at: fixedNow,
            ).toJson(),
          ),
        );

        final result = await runMigration();

        expect(result.outcome, MigrationOutcome.migrated);
        expect((await store.readAllDeck()).length, 2);
        expect((await store.readAllDone()).length, 1);
        expect((await store.readAllDays()).length, 1);
        expect(await store.readProgressBlob(), raw);
        final marker = await readMarker();
        expect(marker?.state, MigrationState.done);
        expect(marker?.checksum, result.checksum);
      },
    );
  });

  group('F2-T24: migración con datos parciales', () {
    test('blob sin deck migra con deck vacío y valores por defecto', () async {
      final json = realisticF1Json()..remove('deck');
      await prefs.write(progressPrefsKey, jsonEncode(json));

      final result = await runMigration();

      expect(result.outcome, MigrationOutcome.migrated);
      expect(result.checksum?.deck, 0);
      expect(result.checksum?.done, 1);
      expect(result.filledDefaults, contains('deck'));
      expect(await store.readAllDeck(), isEmpty);
      expect(await store.readProgressBlob(), jsonEncode(json));
    });

    test('blob con done vacío y xp 0 migra sin crash', () async {
      final json = realisticF1Json()
        ..['done'] = <String, dynamic>{}
        ..['xp'] = 0
        ..['deck'] = <String, dynamic>{};
      await prefs.write(progressPrefsKey, jsonEncode(json));

      final result = await runMigration();

      expect(result.outcome, MigrationOutcome.migrated);
      expect(
        result.checksum,
        const ProgressChecksum(done: 0, deck: 0, days: 1, xp: 0, coins: 320),
      );
      expect(await store.readAllDone(), isEmpty);
      expect(await store.readProgressBlob(), jsonEncode(json));
    });

    test('blob v=1 migra con placement legacy y respaldo', () async {
      final json = realisticF1Json()
        ..['v'] = 1
        ..['placement'] = null;
      final raw = jsonEncode(json);
      await prefs.write(progressPrefsKey, raw);

      final result = await runMigration();

      expect(result.outcome, MigrationOutcome.migrated);
      // La vista reparada aplica la migración PWA v1→v2 (state.js:44).
      expect(result.repairedProgress?['v'], 2);
      expect(result.repairedProgress?['placement'], 'legacy');
      // El blob guardado sigue siendo el raw verbatim (v=1 intacto).
      expect(await store.readProgressBlob(), raw);
      expect(
        (jsonDecode((await store.readProgressBlob())!)
            as Map<String, dynamic>)['v'],
        1,
      );
      // Respaldo previo a la migración v1.
      expect(await prefs.containsKey(progressBackupKey), isTrue);
      expect(
        decodeBackupEnvelope((await prefs.read(progressBackupKey))!).raw,
        raw,
      );
    });

    test(
      'blob mínimo {"v":2} migra con todos los valores por defecto',
      () async {
        await prefs.write(progressPrefsKey, '{"v":2}');

        final result = await runMigration();

        expect(result.outcome, MigrationOutcome.migrated);
        expect(
          result.checksum,
          const ProgressChecksum(done: 0, deck: 0, days: 0, xp: 0, coins: 50),
        );
        expect(result.repairedProgress?['hearts'], 5);
        expect(result.repairedProgress?['coins'], 50);
        expect(result.repairedProgress?['deck'], isEmpty);
        expect(result.repairedProgress?['settings']['goal'], 20);
        expect(await store.readProgressBlob(), '{"v":2}');
      },
    );
  });

  group('F2-T24b: versión desconocida y campo incompatible', () {
    test('blob v=3 no migra, original intacto, aviso', () async {
      final json = realisticF1Json()..['v'] = 3;
      final raw = jsonEncode(json);
      await prefs.write(progressPrefsKey, raw);

      final result = await runMigration();

      expect(result.outcome, MigrationOutcome.notMigratedNewerVersion);
      expect(result.message, isNotEmpty);
      expect(result.wroteNothing, isTrue);
      expect(result.quarantined, isFalse);
      // Original íntegro y nada escrito en el almacén.
      expect(await prefs.read(progressPrefsKey), raw);
      expect(await store.readProgressBlob(), isNull);
      expect(await store.readAllDeck(), isEmpty);
      // Sin marcador `done`; el rechazo quedó registrado como `failed`.
      final marker = await readMarker();
      expect(marker?.state, MigrationState.failed);
      expect(marker?.reason, contains('v3'));
      // El respaldo sí se hizo antes de rechazar (paso 1 del plan).
      expect(await prefs.containsKey(progressBackupKey), isTrue);
    });

    test('done como lista se repara solo ese campo', () async {
      final json = realisticF1Json()..['done'] = <dynamic>['novice-greetings'];
      await prefs.write(progressPrefsKey, jsonEncode(json));

      final result = await runMigration();

      expect(result.outcome, MigrationOutcome.migrated);
      expect(result.repairedFields, contains('done'));
      expect(result.repairedProgress?['done'], isEmpty);
      // El resto del progreso sobrevive.
      expect(result.repairedProgress?['xp'], 120);
      expect(result.repairedProgress?['deck'], isNotEmpty);
      expect(result.checksum?.xp, 120);
      expect(result.checksum?.deck, 2);
      expect(await store.readAllDone(), isEmpty);
    });

    test('lastDay numérico se repara solo ese campo', () async {
      final json = realisticF1Json()..['lastDay'] = 20261124;
      await prefs.write(progressPrefsKey, jsonEncode(json));

      final result = await runMigration();

      expect(result.outcome, MigrationOutcome.migrated);
      expect(result.repairedFields, contains('lastDay'));
      expect(result.repairedProgress?['lastDay'], isNull);
      expect(result.repairedProgress?['xp'], 120);
      expect(result.repairedProgress?['done'], isNotEmpty);
    });

    test('v con tipo incompatible no migra', () async {
      final json = realisticF1Json()..['v'] = 'tres';
      final raw = jsonEncode(json);
      await prefs.write(progressPrefsKey, raw);

      final result = await runMigration();

      expect(result.outcome, MigrationOutcome.notMigratedNewerVersion);
      expect(await prefs.read(progressPrefsKey), raw);
      expect(await store.readProgressBlob(), isNull);
      expect(await readMarker(), isNotNull);
    });
  });

  group('F2-T25: persistencia corrupta', () {
    test(
      'JSON corrupto va a cuarentena, original intacto, nada escrito',
      () async {
        const raw = '{"v":2,"xp":120,"done":{"novice-greetings":';
        await prefs.write(progressPrefsKey, raw);

        final result = await runMigration();

        expect(result.outcome, MigrationOutcome.quarantined);
        expect(result.quarantined, isTrue);
        expect(result.wroteNothing, isTrue);
        expect(result.message, isNotEmpty);
        // Cuarentena con el raw íntegro + motivo.
        final quarantineRaw = await prefs.read(progressQuarantineKey);
        expect(quarantineRaw, isNotNull);
        final quarantine = jsonDecode(quarantineRaw!) as Map<String, dynamic>;
        expect(quarantine['raw'], raw);
        expect(quarantine['reason'], isNotEmpty);
        // Original intacto, respaldo hecho, nada en el almacén.
        expect(await prefs.read(progressPrefsKey), raw);
        expect(await prefs.containsKey(progressBackupKey), isTrue);
        expect(await store.readProgressBlob(), isNull);
        expect(await store.readAllDeck(), isEmpty);
        expect(await store.readAllDone(), isEmpty);
        expect(await store.readAllDays(), isEmpty);
        // Marcador `failed`: no hay progreso vacío persistido.
        final marker = await readMarker();
        expect(marker?.state, MigrationState.failed);
      },
    );

    test('JSON válido pero no-objeto va a cuarentena', () async {
      const raw = '["v", 2]';
      await prefs.write(progressPrefsKey, raw);

      final result = await runMigration();

      expect(result.outcome, MigrationOutcome.quarantined);
      expect(await prefs.read(progressPrefsKey), raw);
      expect(await store.readProgressBlob(), isNull);
      final quarantine = jsonDecode(
        (await prefs.read(progressQuarantineKey))!,
      ) as Map<String, dynamic>;
      expect(quarantine['raw'], raw);
    });

    test('la cuarentena no toca el resto de claves', () async {
      await prefs.write(progressPrefsKey, '{"v":2,');
      await prefs.write('otra_clave', 'valor-intacto');
      await prefs.write('tuki_flutter.v1.backup-f2', 'respaldo-previo');

      final result = await runMigration();

      expect(result.outcome, MigrationOutcome.quarantined);
      expect(await prefs.read('otra_clave'), 'valor-intacto');
      // Un respaldo previo jamás se sobrescribe.
      expect(await prefs.read('tuki_flutter.v1.backup-f2'), 'respaldo-previo');
    });
  });

  group('F2-T25b: matriz de fallo de migración', () {
    test('(1) JSON corrupto (truncado / carácter malo)', () async {
      for (final raw in <String>[
        '{"v":2,"xp":120,',
        '{"v":2,"xp":} ',
        'no-json',
        '',
      ]) {
        prefs = FakePrefsStore();
        store = FakeStructuredStore();
        await store.open();
        await prefs.write(progressPrefsKey, raw);

        final result = await runMigration();

        expect(result.outcome, MigrationOutcome.quarantined, reason: raw);
        expect(await prefs.read(progressPrefsKey), raw);
        expect(
          await store.readProgressBlob(),
          isNull,
          reason: 'ningún progreso vacío persistido: $raw',
        );
      }
    });

    test('(2) migración interrumpida (base parcial) reanuda', () async {
      final raw = realisticF1Blob();
      await prefs.write(progressPrefsKey, raw);
      store.blob = raw;
      store.rev = 1;
      store.deck = <String, String>{};
      store.done = <String, String>{};
      store.days = <String, String>{};
      await prefs.write(
        migrationMarkerKey,
        jsonEncode(
          MigrationMarker(state: MigrationState.pending, at: fixedNow).toJson(),
        ),
      );

      final result = await runMigration();

      expect(result.outcome, MigrationOutcome.migrated);
      expect((await store.readAllDeck()).length, 2);
      expect((await store.readAllDone()).length, 1);
      expect((await store.readAllDays()).length, 1);
      expect((await readMarker())?.state, MigrationState.done);
    });

    test(
      '(3) escritura parcial (transacción revertida) no deja nada a medias',
      () async {
        final raw = realisticF1Blob();
        await prefs.write(progressPrefsKey, raw);
        store.failNextWrite = true;

        final first = await runMigration();

        expect(first.outcome, MigrationOutcome.failed);
        expect(await store.readProgressBlob(), isNull);
        expect(await store.readAllDeck(), isEmpty);
        expect(await store.readAllDone(), isEmpty);
        expect(await store.readAllDays(), isEmpty);
        expect(await prefs.read(progressPrefsKey), raw);
        expect(await readMarker(), isNull);

        // Reintento en el próximo arranque: completa.
        final second = await runMigration();
        expect(second.outcome, MigrationOutcome.migrated);
        expect(await store.readProgressBlob(), raw);
        expect((await readMarker())?.state, MigrationState.done);
      },
    );

    test(
      '(4) versión desconocida v=3 no migra; v=1 sí migra con legacy',
      () async {
        final rawV3 = jsonEncode(realisticF1Json()..['v'] = 3);
        await prefs.write(progressPrefsKey, rawV3);
        final refused = await runMigration();
        expect(refused.outcome, MigrationOutcome.notMigratedNewerVersion);
        expect(await store.readProgressBlob(), isNull);

        final rawV1 = jsonEncode(
          realisticF1Json()
            ..['v'] = 1
            ..['placement'] = null,
        );
        prefs = FakePrefsStore();
        store = FakeStructuredStore();
        await store.open();
        await prefs.write(progressPrefsKey, rawV1);
        final migrated = await runMigration();
        expect(migrated.outcome, MigrationOutcome.migrated);
        expect(migrated.repairedProgress?['placement'], 'legacy');
        expect(await store.readProgressBlob(), rawV1);
      },
    );

    test('(5) campo desconocido sobrevive verbatim', () async {
      const raw =
          '{"v":2,"xp":45,"coins":100,"futureThing":{"a":1},"done":{},'
          '"deck":{},"days":{}}';
      await prefs.write(progressPrefsKey, raw);

      final result = await runMigration();

      expect(result.outcome, MigrationOutcome.migrated);
      final stored = await store.readProgressBlob();
      expect(stored, raw);
      expect(stored, contains('"futureThing":{"a":1}'));
      final parsed = jsonDecode(stored!) as Map<String, dynamic>;
      expect(parsed['futureThing'], <String, dynamic>{'a': 1});
      expect(
        UserProgress.fromJson(parsed).unknownFields['futureThing'],
        <String, dynamic>{'a': 1},
      );
    });

    test('(6) datos incompatibles: un campo malo no pierde el blob', () async {
      final json = realisticF1Json()
        ..['deck'] = 'no-es-un-mapa'
        ..['coins'] = 'trescientas';
      final raw = jsonEncode(json);
      await prefs.write(progressPrefsKey, raw);

      final result = await runMigration();

      expect(result.outcome, MigrationOutcome.migrated);
      expect(result.repairedFields, contains('deck'));
      expect(result.repairedFields, contains('coins'));
      expect(result.repairedProgress?['deck'], isEmpty);
      expect(result.repairedProgress?['coins'], 0);
      // El resto sobrevive y el blob guardado es el raw verbatim.
      expect(result.repairedProgress?['xp'], 120);
      expect(result.repairedProgress?['done'], isNotEmpty);
      expect(await store.readProgressBlob(), raw);
    });

    test(
      '(7) reapertura tras fallo: reintento explícito tras corregir el raw',
      () async {
        await prefs.write(progressPrefsKey, '{"v":2,"xp":');

        final failed = await runMigration();
        expect(failed.outcome, MigrationOutcome.quarantined);
        expect((await readMarker())?.state, MigrationState.failed);
        // Nada persistido: ni blob ni progreso vacío.
        expect(await store.readProgressBlob(), isNull);
        expect(await store.readAllDeck(), isEmpty);

        // El usuario corrige el raw (p. ej. desde el respaldo) y reintenta.
        final fixed = realisticF1Blob();
        await prefs.write(progressPrefsKey, fixed);
        final retried = await runMigration();
        expect(retried.outcome, MigrationOutcome.migrated);
        expect(await store.readProgressBlob(), fixed);
        expect((await readMarker())?.state, MigrationState.done);
      },
    );
  });

  group('parseAndRepairProgress (puro)', () {
    test('checksum: conteos done/deck/days + xp + monedas', () {
      final parsed = realisticF1Json();
      expect(
        computeChecksum(parsed),
        const ProgressChecksum(done: 1, deck: 2, days: 1, xp: 120, coins: 320),
      );
      expect(
        computeChecksum(<String, dynamic>{}),
        const ProgressChecksum(done: 0, deck: 0, days: 0, xp: 0, coins: 0),
      );
    });

    test('deriveRows: un JSON por entrada; omite valores no-mapa', () {
      final rows = deriveRowsFromParsed(<String, dynamic>{
        'deck': <String, dynamic>{
          'w:a': <String, dynamic>{'en': 'a', 'due': 1},
          'w:b': 'no-es-mapa',
        },
        'done': <String, dynamic>{
          'l1': <String, dynamic>{'times': 1},
        },
        'days': <String, dynamic>{},
      });
      expect(rows.deck.keys, <String>{'w:a'});
      expect(jsonDecode(rows.deck['w:a']!), <String, dynamic>{
        'en': 'a',
        'due': 1,
      });
      expect(rows.done.keys, <String>{'l1'});
      expect(rows.days, isEmpty);
    });

    test('findDivergedTables detecta la tabla manipulada', () {
      final parsed = realisticF1Json();
      final rows = deriveRowsFromParsed(parsed);
      expect(
        findDivergedTables(
          parsed: parsed,
          deck: rows.deck,
          done: rows.done,
          days: rows.days,
        ),
        isEmpty,
      );
      final tamperedDeck = Map<String, String>.of(rows.deck)
        ..['w:hello'] = '{"en":"tampered"}';
      expect(
        findDivergedTables(
          parsed: parsed,
          deck: tamperedDeck,
          done: rows.done,
          days: rows.days,
        ),
        <String>['deck'],
      );
    });

    test('marcador: round-trip y tryParse tolerante', () {
      const checksum = ProgressChecksum(
        done: 1,
        deck: 2,
        days: 1,
        xp: 120,
        coins: 320,
      );
      final marker = MigrationMarker(
        state: MigrationState.done,
        checksum: checksum,
        at: fixedNow,
      );
      final parsed = MigrationMarker.tryParse(jsonEncode(marker.toJson()));
      expect(parsed?.state, MigrationState.done);
      expect(parsed?.checksum, checksum);
      expect(parsed?.at, fixedNow);
      expect(MigrationMarker.tryParse('no-json'), isNull);
      expect(MigrationMarker.tryParse('{"state":"raro"}'), isNull);
      expect(MigrationMarker.tryParse('[]'), isNull);
    });

    test('sobre de respaldo: round-trip y rechazo de valores inválidos', () {
      const raw = '{"v":2}';
      final encoded = encodeBackupEnvelope(raw: raw, at: fixedNow);
      final decoded = decodeBackupEnvelope(encoded);
      expect(decoded.raw, raw);
      expect(decoded.at, fixedNow);
      expect(() => decodeBackupEnvelope('no-json'), throwsFormatException);
      expect(
        () => decodeBackupEnvelope('{"at":"2026-11-25"}'),
        throwsFormatException,
      );
    });

    test('deepClean elimina __proto__ y conserva campos desconocidos', () {
      final repaired = parseAndRepairProgress(
        '{"v":2,"xp":5,"__proto__":{"x":1},"futureField":true}',
        nowMs: fixedNow.millisecondsSinceEpoch,
      );
      expect(repaired.parsed.containsKey('__proto__'), isFalse);
      expect(repaired.parsed['futureField'], isTrue);
      expect(repaired.repairedFields, contains('__proto__'));
    });

    test('settings: claves secretas eliminadas y tipos reparados', () {
      final json = realisticF1Json()
        ..['settings'] = <String, dynamic>{
          'goal': 30,
          'geminiKey': 'secreta',
          'azureKey': 'secreta',
          'sound': 'sí',
        };
      final repaired = parseAndRepairProgress(
        jsonEncode(json),
        nowMs: fixedNow.millisecondsSinceEpoch,
      );
      final settings = repaired.parsed['settings'] as Map<String, dynamic>;
      expect(settings['goal'], 30);
      expect(settings.containsKey('geminiKey'), isFalse);
      expect(settings.containsKey('azureKey'), isFalse);
      expect(settings['sound'], isTrue);
      expect(repaired.repairedFields, contains('settings'));
    });

    test('entradas de deck que no son mapas se eliminan', () {
      final json = realisticF1Json()
        ..['deck'] = <String, dynamic>{
          'w:ok': <String, dynamic>{'en': 'ok', 'due': 1},
          'w:bad': 'texto',
        };
      final repaired = parseAndRepairProgress(
        jsonEncode(json),
        nowMs: fixedNow.millisecondsSinceEpoch,
      );
      final deck = repaired.parsed['deck'] as Map<String, dynamic>;
      expect(deck.keys, <String>{'w:ok'});
      expect(repaired.repairedFields, contains('deck'));
    });
  });
}
