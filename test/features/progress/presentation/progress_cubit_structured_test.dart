// Tests de integración I-F2-07: [ProgressCubit] contra el almacén
// estructurado (`StructuredProgressStore`, `sqflite`, PLAN-001 §B.5).
//
// El almacén real necesita platform channel y no se abre en
// `flutter test` (sin `sqflite_common_ffi`); aquí se usa un falso en
// memoria con la misma semántica de escritura (blob + tablas derivadas
// en una transacción, `rev` incremental). El camino real se cubre en
// el integration test `migration_flow_test.dart` (I-F2-08).

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:tukispeak/core/storage/local_store.dart';
import 'package:tukispeak/core/storage/migrate_prefs_to_sqflite.dart';
import 'package:tukispeak/features/progress/domain/user_progress.dart';
import 'package:tukispeak/features/progress/presentation/progress_cubit.dart';

/// Falso mínimo en memoria de [StructuredProgressStore]: guarda el blob,
/// las tablas derivadas y el `rev` de la última transacción.
class MemoryStructuredStore implements StructuredProgressStore {
  String? blob;
  int? rev;
  int? updatedAt;
  Map<String, String> deck = <String, String>{};
  Map<String, String> done = <String, String>{};
  Map<String, String> days = <String, String>{};
  int writeCount = 0;

  @override
  Future<StoreOpenReport> open() async => const StoreOpenReport(
    integrityOk: true,
    rebuiltTables: <String>[],
    blobRev: null,
  );

  @override
  Future<void> writeProgressInTransaction({
    required String blob,
    required Map<String, String> deck,
    required Map<String, String> done,
    required Map<String, String> days,
    required int rev,
    required int updatedAt,
  }) async {
    writeCount++;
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
  Future<Map<String, String>> readDeckDue(int nowMs) async =>
      <String, String>{};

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
  Future<void> rebuildDerivedFromBlob() async {}

  @override
  Future<void> close() async {}
}

/// Falso clave/valor en memoria (ruta F1) para el test de precedencia.
class MemoryLocalStore implements LocalStore {
  final Map<String, String> values = <String, String>{};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<bool> containsKey(String key) async => values.containsKey(key);

  @override
  Future<void> remove(String key) async {
    values.remove(key);
  }

  @override
  Future<void> clear() async {
    values.clear();
  }
}

void main() {
  group('ProgressCubit con almacén estructurado (F2-T56…T60)', () {
    test('F2-T56: load() lee el blob y update() escribe blob + tablas '
        'con rev incremental', () async {
      final store = MemoryStructuredStore();
      store.blob = jsonEncode(<String, dynamic>{
        'v': 2,
        'xp': 120,
        'coins': 320,
        'done': {
          'novice-greetings': {'xp': 15, 'coins': 15},
        },
        'deck': {
          'hello': {'due': 1000, 'ef': 2.5, 'reps': 1, 'int': 1},
        },
        'days': {
          '2026-11-25': {'xp': 15},
        },
      });
      store.rev = 1;

      final cubit = ProgressCubit(structuredStore: store);
      await cubit.load();
      expect(cubit.state.xp, 120);
      expect(cubit.state.coins, 320);

      await cubit.update(cubit.state.copyWith(xp: 135));
      expect(store.writeCount, 1);
      expect(store.rev, 2);
      final saved = jsonDecode(store.blob!) as Map<String, dynamic>;
      expect(saved['xp'], 135);
      expect(store.done, contains('novice-greetings'));
      expect(store.deck, contains('hello'));
      expect(store.days, contains('2026-11-25'));

      await cubit.update(cubit.state.copyWith(xp: 140));
      expect(store.rev, 3);
    });

    test('F2-T57: load() re-aplica la reparación por campo (Q1): '
        'blob v=1 con progreso carga placement=legacy', () async {
      final store = MemoryStructuredStore();
      store.blob = jsonEncode(<String, dynamic>{
        'v': 1,
        'xp': 50,
        'coins': 100,
        'done': {'novice-greetings': <String, dynamic>{}},
      });
      store.rev = 1;

      final cubit = ProgressCubit(structuredStore: store);
      await cubit.load();
      expect(cubit.state.xp, 50);
      expect(cubit.state.placement, 'legacy');
    });

    test('F2-T58: load() con almacén vacío o blob corrupto emite '
        'estado nuevo sin fallar', () async {
      final empty = MemoryStructuredStore();
      final cubitEmpty = ProgressCubit(structuredStore: empty);
      await cubitEmpty.load();
      expect(cubitEmpty.state.xp, 0);

      final corrupt = MemoryStructuredStore();
      corrupt.blob = '{no es json';
      final cubitCorrupt = ProgressCubit(structuredStore: corrupt);
      await cubitCorrupt.load();
      expect(cubitCorrupt.state.xp, 0);
      expect(cubitCorrupt.state, isA<UserProgress>());
    });

    test('F2-T59: writesSuspended bloquea escrituras y resumeWrites '
        'las levanta (cuarentena, PLAN §B.5)', () async {
      final store = MemoryStructuredStore();
      store.blob = jsonEncode(<String, dynamic>{'v': 2, 'xp': 10});
      store.rev = 1;

      final cubit = ProgressCubit(
        structuredStore: store,
        writesSuspended: true,
      );
      await cubit.load();
      expect(cubit.state.xp, 10);

      await cubit.update(cubit.state.copyWith(xp: 20));
      expect(cubit.state.xp, 20);
      expect(store.writeCount, 0);
      expect(store.blob, contains('"xp":10'));

      cubit.resumeWrites();
      await cubit.update(cubit.state.copyWith(xp: 30));
      expect(store.writeCount, 1);
      expect(store.rev, 2);
      expect(store.blob, contains('"xp":30'));
    });

    test('F2-T60: el almacén estructurado manda sobre el store '
        'clave/valor cuando ambos están presentes', () async {
      final prefs = MemoryLocalStore();
      prefs.values[progressStorageKey] = jsonEncode(<String, dynamic>{
        'v': 2,
        'xp': 999,
      });
      final store = MemoryStructuredStore();
      store.blob = jsonEncode(<String, dynamic>{'v': 2, 'xp': 42});
      store.rev = 1;

      final cubit = ProgressCubit(store: prefs, structuredStore: store);
      await cubit.load();
      expect(cubit.state.xp, 42);

      await cubit.update(cubit.state.copyWith(xp: 43));
      expect(store.blob, contains('"xp":43'));
      expect(prefs.values[progressStorageKey], contains('"xp":999'));
    });
  });
}
