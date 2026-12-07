// Tests de [ProgressCubit.wipeLocal] (F2-3, wipe de `fbSignOut`).
//
// El wipe adopta un estado nuevo y borra las copias locales del
// progreso (blob sqflite + claves prefs); nunca toca la nube (no hay
// nube en este Cubit). Falsos en memoria con la semántica del almacén
// estructurado (una transacción reemplaza blob + tablas).

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:tukispeak/core/storage/local_store.dart';
import 'package:tukispeak/core/storage/migrate_prefs_to_sqflite.dart';
import 'package:tukispeak/features/progress/domain/user_progress.dart';
import 'package:tukispeak/features/progress/presentation/progress_cubit.dart';

/// Almacén estructurado en memoria (como el de
/// `progress_cubit_structured_test.dart`).
class MemoryStore implements StructuredProgressStore {
  String? blob;
  int? rev;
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

/// Prefs en memoria.
class MemoryPrefs implements LocalStore {
  final Map<String, String> values = <String, String>{};
  final List<String> removed = <String>[];

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<void> remove(String key) async {
    removed.add(key);
    values.remove(key);
  }

  @override
  Future<bool> containsKey(String key) async => values.containsKey(key);

  @override
  Future<void> clear() async => values.clear();
}

void main() {
  group('ProgressCubit.wipeLocal (F2-3)', () {
    test(
      'wipe adopta estado nuevo y borra blob, tablas y claves prefs',
      () async {
        final store = MemoryStore();
        final prefs = MemoryPrefs();
        final cubit = ProgressCubit(store: prefs, structuredStore: store);
        // Progreso con datos: 100 XP, una lección hecha y una tarjeta.
        final progress = UserProgress.fresh().copyWith(
          xp: 100,
          coins: 75,
          done: <String, dynamic>{
            'novice-greetings': <String, dynamic>{'times': 1, 'best': 90},
          },
          deck: <String, dynamic>{
            'w:hello': <String, dynamic>{'reps': 2},
          },
        );
        await cubit.update(progress);
        expect(store.blob, isNotNull);
        expect(jsonDecode(store.blob!)['xp'], 100);
        expect(store.done.containsKey('novice-greetings'), isTrue);
        // Copias prefs del progreso (origen F1 + respaldo F2).
        await prefs.write(progressStorageKey, '{"xp":100}');
        await prefs.write(progressBackupKey, '{"xp":100}');

        await cubit.wipeLocal();

        // Estado en memoria: nuevo (XP 0, sin lecciones, sin mazo).
        expect(cubit.state.xp, 0);
        expect(cubit.state.done, isEmpty);
        expect(cubit.state.deck, isEmpty);
        // Blob reescrito con el estado nuevo y tablas vacías.
        final wiped = jsonDecode(store.blob!) as Map<String, dynamic>;
        expect(wiped['xp'], 0);
        expect(store.done, isEmpty);
        expect(store.deck, isEmpty);
        expect(store.days, isEmpty);
        // Claves prefs borradas (origen, respaldo y cuarentena).
        expect(prefs.removed, contains(progressStorageKey));
        expect(prefs.removed, contains(progressBackupKey));
        expect(prefs.removed, contains(progressQuarantineKey));
        expect(await prefs.containsKey(progressStorageKey), isFalse);
        expect(await prefs.containsKey(progressBackupKey), isFalse);
      },
    );

    test('wipe funciona aunque las escrituras estén suspendidas', () async {
      final store = MemoryStore();
      final prefs = MemoryPrefs();
      final cubit = ProgressCubit(
        store: prefs,
        structuredStore: store,
        writesSuspended: true,
      );
      await cubit.update(UserProgress.fresh().copyWith(xp: 50));
      // Con escrituras suspendidas, update no persistió.
      expect(store.blob, isNull);

      await cubit.wipeLocal();

      expect(cubit.state.xp, 0);
      expect(store.blob, isNotNull);
      expect(jsonDecode(store.blob!)['xp'], 0);
    });

    test('wipe sin stores solo emite el estado nuevo', () async {
      final cubit = ProgressCubit(
        initial: UserProgress.fresh().copyWith(xp: 30),
      );

      await cubit.wipeLocal();

      expect(cubit.state.xp, 0);
      expect(cubit.state.done, isEmpty);
    });
  });
}
