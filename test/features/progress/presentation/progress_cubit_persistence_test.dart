// Tests de persistencia de `ProgressCubit` (F1-2, F1-T12).
//
// Cubre: carga al arrancar con fallback a estado nuevo (store vacío,
// JSON corrupto, JSON no-objeto), round-trip guardar → cargar =
// idéntico (incluidos campos desconocidos opacos), clave
// `tuki_flutter.v1`, guardar en cada mutación y fallo de escritura
// que no rompe el estado en memoria. `mergeStates` no aparece en
// ningún camino (PLAN-001 §E.2).

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:tukispeak/core/storage/local_store.dart';
import 'package:tukispeak/features/progress/domain/user_progress.dart';
import 'package:tukispeak/features/progress/presentation/progress_cubit.dart';

/// `LocalStore` en memoria con registro de escrituras y fallo
/// inyectable (sin mocktail: el contrato es pequeño).
class FakeLocalStore implements LocalStore {
  final Map<String, String> values = <String, String>{};
  final List<String> writtenKeys = <String>[];
  bool throwOnWrite = false;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    if (throwOnWrite) throw StateError('fallo de escritura');
    writtenKeys.add(key);
    values[key] = value;
  }

  @override
  Future<void> remove(String key) async => values.remove(key);

  @override
  Future<bool> containsKey(String key) async => values.containsKey(key);

  @override
  Future<void> clear() async => values.clear();
}

void main() {
  group('load()', () {
    test('store vacío → estado nuevo (fresh)', () async {
      final cubit = ProgressCubit(store: FakeLocalStore());
      await cubit.load();
      expect(cubit.state.xp, 0);
      expect(cubit.state.coins, 50);
      expect(cubit.state.hearts, 5);
      expect(cubit.state.done, isEmpty);
      expect(cubit.state.heartTs, greaterThan(0));
      expect(cubit.state.mt, greaterThan(0));
    });

    test('sin store → no hace nada (estado inicial intacto)', () async {
      const initial = UserProgress(xp: 42);
      final cubit = ProgressCubit(initial: initial);
      await cubit.load();
      expect(cubit.state, initial);
    });

    test('JSON válido guardado → restaura el progreso', () async {
      final store = FakeLocalStore();
      store.values[progressStorageKey] = jsonEncode(
        const UserProgress(
          xp: 123,
          coins: 77,
          streak: 4,
          lastDay: '2026-11-16',
          done: <String, dynamic>{
            'novice-greetings': <String, dynamic>{
              'times': 2,
              'best': 88,
              'last': 123456,
            },
          },
        ).toJson(),
      );
      final cubit = ProgressCubit(store: store);
      await cubit.load();
      expect(cubit.state.xp, 123);
      expect(cubit.state.coins, 77);
      expect(cubit.state.streak, 4);
      expect(cubit.state.lastDay, '2026-11-16');
      expect(cubit.state.done['novice-greetings'], <String, dynamic>{
        'times': 2,
        'best': 88,
        'last': 123456,
      });
    });

    test('JSON corrupto → estado nuevo, sin lanzar', () async {
      final store = FakeLocalStore();
      store.values[progressStorageKey] = '{"v":2,"xp":';
      final cubit = ProgressCubit(store: store);
      await cubit.load();
      expect(cubit.state.xp, 0);
      expect(cubit.state.done, isEmpty);
      expect(cubit.state.heartTs, greaterThan(0));
    });

    test('JSON válido pero no-objeto → estado nuevo, sin lanzar', () async {
      for (final raw in <String>['[1,2,3]', '"texto"', '42', 'null']) {
        final store = FakeLocalStore();
        store.values[progressStorageKey] = raw;
        final cubit = ProgressCubit(store: store);
        await cubit.load();
        expect(cubit.state.xp, 0, reason: raw);
        expect(cubit.state.done, isEmpty, reason: raw);
      }
    });

    test('campos desconocidos se restauran opacos', () async {
      final store = FakeLocalStore();
      store.values[progressStorageKey] = jsonEncode(<String, dynamic>{
        'xp': 10,
        'campoFuturo': <String, dynamic>{'x': 1},
        'otroCampo': 'valor',
      });
      final cubit = ProgressCubit(store: store);
      await cubit.load();
      expect(cubit.state.xp, 10);
      expect(cubit.state.unknownFields['campoFuturo'], <String, dynamic>{
        'x': 1,
      });
      expect(cubit.state.unknownFields['otroCampo'], 'valor');
    });
  });

  group('update() / save()', () {
    test('update emite y persiste bajo tuki_flutter.v1', () async {
      final store = FakeLocalStore();
      final cubit = ProgressCubit(store: store);
      await cubit.update(const UserProgress(xp: 55, coins: 60));
      expect(cubit.state.xp, 55);
      expect(store.writtenKeys, <String>[progressStorageKey]);
      expect(progressStorageKey, 'tuki_flutter.v1');
      final saved =
          jsonDecode(store.values[progressStorageKey]!) as Map<String, dynamic>;
      expect(saved['xp'], 55);
      expect(saved['coins'], 60);
      expect(saved['v'], 2);
    });

    test('save persiste el estado actual sin cambiarlo', () async {
      final store = FakeLocalStore();
      final cubit = ProgressCubit(
        store: store,
        initial: const UserProgress(xp: 30),
      );
      await cubit.save();
      final saved =
          jsonDecode(store.values[progressStorageKey]!) as Map<String, dynamic>;
      expect(saved['xp'], 30);
      expect(cubit.state.xp, 30);
    });

    test('guardar en cada mutación: dos updates → dos escrituras', () async {
      final store = FakeLocalStore();
      final cubit = ProgressCubit(store: store);
      await cubit.update(const UserProgress(xp: 10));
      await cubit.update(const UserProgress(xp: 20));
      expect(store.writtenKeys, <String>[
        progressStorageKey,
        progressStorageKey,
      ]);
      final saved =
          jsonDecode(store.values[progressStorageKey]!) as Map<String, dynamic>;
      expect(saved['xp'], 20);
    });

    test('sin store, update solo vive en memoria y no falla', () async {
      final cubit = ProgressCubit();
      await cubit.update(const UserProgress(xp: 99));
      expect(cubit.state.xp, 99);
    });

    test('fallo al guardar no rompe el estado en memoria', () async {
      final store = FakeLocalStore()..throwOnWrite = true;
      final cubit = ProgressCubit(store: store);
      await cubit.update(const UserProgress(xp: 7));
      expect(cubit.state.xp, 7);
      expect(store.values, isEmpty);
    });
  });

  group('round-trip (F1-T12)', () {
    test('guardar → cargar = idéntico, con campos desconocidos', () async {
      final store = FakeLocalStore();
      final saved = UserProgress.fromJson(<String, dynamic>{
        'xp': 123,
        'coins': 77,
        'streak': 4,
        'lastDay': '2026-11-16',
        'done': <String, dynamic>{
          'novice-greetings': <String, dynamic>{
            'times': 2,
            'best': 88,
            'last': 123456,
          },
        },
        'settings': <String, dynamic>{'theme': 'dark', 'goal': 30},
        'campoFuturo': <String, dynamic>{'x': 1},
      });
      final writer = ProgressCubit(store: store);
      await writer.update(saved);
      final raw = store.values[progressStorageKey]!;

      final reader = ProgressCubit(store: store);
      await reader.load();
      expect(reader.state.xp, 123);
      expect(reader.state.done['novice-greetings']['times'], 2);
      expect(reader.state.settings['theme'], 'dark');
      expect(reader.state.settings['goal'], 30);
      expect(reader.state.unknownFields['campoFuturo'], <String, dynamic>{
        'x': 1,
      });
      // Re-escritura byte-idéntica: nada se pierde ni se reordena.
      await reader.save();
      expect(store.values[progressStorageKey], raw);
    });

    test(
      'mutar tras cargar re-emite los campos desconocidos intactos',
      () async {
        final store = FakeLocalStore();
        store.values[progressStorageKey] = jsonEncode(<String, dynamic>{
          'xp': 10,
          'campoFuturo': <String, dynamic>{'x': 1},
        });
        final cubit = ProgressCubit(store: store);
        await cubit.load();
        await cubit.update(cubit.state.copyWith(xp: 25));
        final saved = jsonDecode(
          store.values[progressStorageKey]!,
        ) as Map<String, dynamic>;
        expect(saved['xp'], 25);
        expect(saved['campoFuturo'], <String, dynamic>{'x': 1});
      },
    );
  });
}
