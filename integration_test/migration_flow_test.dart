// Flujo de migración con el sqflite REAL (I-F2-08, F2-T23…F2-T25).
//
// Camino: blob F1 en `SharedPreferences` (clave `tuki_flutter.v1`) →
// `migratePrefsToSqflite` → `LocalStoreSqflite` (SQLite real) →
// reapertura + `ProgressCubit.load()` con el estado intacto
// (`done`, XP, monedas, racha, mazo).
//
// Decisión de implementación (documentada, I-F2-08 punto 1):
// - Opción (a) elegida: `sqflite_common_ffi` 2.4.7 como dev_dependency
//   (pin exacto, latest verificado en pub.dev 2026-12-01; compatible
//   con `sqflite` 2.4.6). Es la vía recomendada por el propio paquete
//   para «mocking sqflite during regular flutter unit test» y permite
//   usar el MISMO `LocalStoreSqflite` de producción sin tocarlo: tras
//   `sqfliteFfiInit()`, `databaseFactory = databaseFactoryFfiNoIsolate`
//   hace que el `openDatabase()` global (el que usa
//   `LocalStoreSqflite.open()`) abra SQLite por FFI en vez de por
//   platform channel.
// - Por qué no hay otra vía (b): en `flutter test` / flutter-tester
//   NO hay platform channel real de `sqflite` (Android/iOS), así que
//   sin FFI la base no se puede abrir; la alternativa sería un falso
//   en memoria, que es exactamente lo que ya cubren los unit tests de
//   I-F2-07 (`migrate_prefs_to_sqflite_test.dart`) y NO ejercita el
//   SQL real (esquema, transacción, índices `json_extract`, WAL,
//   `integrity_check`). Este test es el único que ejecuta el SQL
//   real antes del dispositivo/CI.
// - `databaseFactoryFfiNoIsolate` (no `databaseFactoryFfi`): el
//   readme de `sqflite_common_ffi` indica la variante sin isolate
//   para widget tests; evita cruzar isolates dentro de flutter-tester.
// - La base vive en `.dart_tool/sqflite_common_ffi/databases/` (lo
//   que devuelve `getDatabasesPath()` con la factory FFI); cada test
//   la borra antes y después para aislarse. Solo tests: el APK sigue
//   usando el plugin nativo `sqflite` (la dev-dep no se empaqueta).
// - El blob F1 de prueba se construye EXACTAMENTE como lo escribe F1
//   (`jsonEncode(UserProgress(...).toJson())`), con los mismos valores
//   del fixture de I-F2-07 (`migrate_prefs_to_sqflite_test.dart`,
//   `realisticF1Blob()`); no se inventa ningún formato.
//
// Se ejecuta con
// `flutter test -d flutter-tester integration_test/migration_flow_test.dart`.
// Sin Firebase real, sin red.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tukispeak/core/storage/local_store_prefs.dart';
import 'package:tukispeak/core/storage/local_store_sqflite.dart';
import 'package:tukispeak/core/storage/migrate_prefs_to_sqflite.dart';
import 'package:tukispeak/features/progress/domain/user_progress.dart';
import 'package:tukispeak/features/progress/presentation/progress_cubit.dart';

/// Hora fija para la migración (determinista, como en I-F2-07).
final DateTime _fixedNow = DateTime(2026, 11, 25, 11, 0);

/// Blob F1 construido como lo escribe F1 (`jsonEncode(state.toJson())`):
/// `done`, `xp`, `coins`, `deck`, `snd`/`ear`/`wd`, `days`, `sessions`,
/// `streak` y `unknownFields`. Mismos valores que el fixture
/// `realisticF1Blob()` de I-F2-07 (no es un formato inventado).
String _realisticF1Blob() {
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

/// Ruta del archivo de base de datos con la factory FFI activa.
Future<String> _dbPath() async {
  final dir = await getDatabasesPath();
  return '$dir/${LocalStoreSqflite.databaseFileName}';
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  // Una sola vez: el loader FFI + la factory global que usa el
  // `openDatabase()` de `LocalStoreSqflite`.
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfiNoIsolate;

  late LocalStoreSqflite store;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await deleteDatabase(await _dbPath());
    store = LocalStoreSqflite();
    await store.open();
  });

  tearDown(() async {
    await store.close();
    await deleteDatabase(await _dbPath());
  });

  Future<MigrationResult> runMigration() => migratePrefsToSqflite(
    prefs: LocalStorePrefs(),
    store: store,
    now: () => _fixedNow,
  );

  group('F2-T23: migración F1 → sqflite real, estado intacto', () {
    testWidgets('blob F1 → migrar → reapertura con done/XP/monedas/'
        'racha/mazo intactos', (tester) async {
      final raw = _realisticF1Blob();
      SharedPreferences.setMockInitialValues({progressPrefsKey: raw});
      final prefs = LocalStorePrefs();

      final result = await migratePrefsToSqflite(
        prefs: prefs,
        store: store,
        now: () => _fixedNow,
      );

      expect(result.outcome, MigrationOutcome.migrated);
      expect(
        result.checksum,
        const ProgressChecksum(done: 1, deck: 2, days: 1, xp: 120, coins: 320),
      );
      expect(result.backupWritten, isTrue);
      expect(result.quarantined, isFalse);

      // La columna blob guarda el string raw F1 verbatim (SQL real).
      expect(await store.readProgressBlob(), raw);
      expect(await store.readRevision(), 1);

      // Tablas derivadas reales (SQL, no falso en memoria).
      expect((await store.readAllDeck()).keys, <String>{
        'w:hello',
        's:good morning',
      });
      expect((await store.readAllDone()).keys, <String>{'novice-greetings'});
      expect((await store.readAllDays()).keys, <String>{'2026-11-24'});
      // Consulta por vencimiento (índice `json_extract(due)`).
      expect((await store.readDeckDue(1796000000000)).keys, <String>{
        'w:hello',
        's:good morning',
      });
      expect((await store.readDeckDue(1794999999999)).keys, isEmpty);

      // Marcador `done` + respaldo + original intacto.
      final markerRaw = await prefs.read(migrationMarkerKey);
      expect(MigrationMarker.tryParse(markerRaw!)?.state, MigrationState.done);
      expect(
        decodeBackupEnvelope((await prefs.read(progressBackupKey))!).raw,
        raw,
      );
      expect(await prefs.read(progressPrefsKey), raw);

      // Reapertura real: cerrar, abrir una instancia nueva y cargar
      // con el `ProgressCubit` (el camino de arranque de `main.dart`).
      await store.close();
      final reopened = LocalStoreSqflite();
      final report = await reopened.open();
      expect(report.integrityOk, isTrue);
      expect(report.blobRev, 1);
      final cubit = ProgressCubit(structuredStore: reopened);
      addTearDown(cubit.close);
      addTearDown(reopened.close);
      await cubit.load();

      final state = cubit.state;
      expect(state.xp, 120);
      expect(state.coins, 320);
      expect(state.streak, 3);
      expect(state.bestStreak, 5);
      expect(state.sessions, 4);
      expect(state.lastDay, '2026-11-24');
      expect((state.done['novice-greetings'] as Map)['times'], 2);
      expect((state.done['novice-greetings'] as Map)['best'], 92);
      expect(state.deck.length, 2);
      expect((state.deck['w:hello'] as Map)['reps'], 1);
      expect((state.deck['s:good morning'] as Map)['due'], 1796000000000);
      // `unknownFields` opacos sobreviven a la migración real.
      expect(state.unknownFields, <String, dynamic>{
        'futureFlag': true,
        'customNote': 'nota del futuro',
      });
      // Equivalencia semántica: JSON parseado igual al blob F1.
      expect(jsonDecode((await reopened.readProgressBlob())!), jsonDecode(raw));
    });

    testWidgets('la migración es idempotente en sqflite real', (tester) async {
      final raw = _realisticF1Blob();
      SharedPreferences.setMockInitialValues({progressPrefsKey: raw});

      final first = await runMigration();
      expect(first.outcome, MigrationOutcome.migrated);

      final second = await runMigration();
      expect(second.outcome, MigrationOutcome.alreadyDone);
      expect(second.checksum, first.checksum);
      expect((await store.readAllDeck()).length, 2);
      expect((await store.readAllDone()).length, 1);
      expect((await store.readAllDays()).length, 1);
      expect(await store.readProgressBlob(), raw);
      expect(await store.readRevision(), 1);
    });
  });

  group('F2-T25: blob corrupto en sqflite real', () {
    testWidgets('JSON inválido → cuarentena, nada escrito, original '
        'intacto', (tester) async {
      const raw = '{esto no es json';
      SharedPreferences.setMockInitialValues({progressPrefsKey: raw});
      final prefs = LocalStorePrefs();

      final result = await runMigration();

      expect(result.outcome, MigrationOutcome.quarantined);
      expect(result.quarantined, isTrue);
      // Nada en la base real: ni blob ni tablas.
      expect(await store.readProgressBlob(), isNull);
      expect(await store.readAllDeck(), isEmpty);
      expect(await store.readAllDone(), isEmpty);
      // Original intacto + copia íntegra en cuarentena.
      expect(await prefs.read(progressPrefsKey), raw);
      final quarantine = await prefs.read(progressQuarantineKey);
      expect(quarantine, contains(raw));
      final markerRaw = await prefs.read(migrationMarkerKey);
      expect(
        MigrationMarker.tryParse(markerRaw!)?.state,
        MigrationState.failed,
      );
    });
  });

  group('F2-T24b: versión más nueva en sqflite real', () {
    testWidgets('blob v=3 → no migra, original intacto, base vacía', (
      tester,
    ) async {
      final json = jsonDecode(_realisticF1Blob()) as Map<String, dynamic>;
      json['v'] = 3;
      final raw = jsonEncode(json);
      SharedPreferences.setMockInitialValues({progressPrefsKey: raw});
      final prefs = LocalStorePrefs();

      final result = await runMigration();

      expect(result.outcome, MigrationOutcome.notMigratedNewerVersion);
      expect(await store.readProgressBlob(), isNull);
      expect(await prefs.read(progressPrefsKey), raw);
    });
  });
}
