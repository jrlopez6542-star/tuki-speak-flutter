// Tests de SyncFirestore con fakes (F2-T31…F2-T38). Nunca Firebase
// real ni red: el gateway es en memoria y la conectividad y el reloj
// son controlables. Los tests del Cubit (F2-T31b, F2-T36, F2-T54)
// viven en `sync_cubit_test.dart`.

import 'package:flutter_test/flutter_test.dart';
import 'package:tukispeak/core/sync/cloud_codec.dart';
import 'package:tukispeak/core/sync/sync_firestore.dart';
import 'package:tukispeak/core/sync/sync_meta_store.dart';
import 'package:tukispeak/core/sync/sync_repository.dart';
import 'package:tukispeak/features/progress/domain/user_progress.dart';

import 'fakes.dart';

const String _uid = 'uid-1';

UserProgress _localWith({
  int xp = 100,
  int coins = 50,
  Map<String, dynamic>? settings,
}) => UserProgress(
  xp: xp,
  coins: coins,
  sessions: 1,
  done: <String, dynamic>{
    'novice-greetings': <String, dynamic>{'times': 1, 'best': 80, 'last': 1000},
  },
  deck: <String, dynamic>{
    'w:hello': <String, dynamic>{
      'en': 'hello',
      'es': 'hola',
      'ef': 2.5,
      'int': 1,
      'reps': 1,
      'due': 1000,
      'lapses': 0,
    },
  },
  settings:
      settings ??
      <String, dynamic>{...defaultProgressSettings, 'theme': 'light'},
);

class _Harness {
  final gateway = FakeFirestoreGateway();
  final metaStore = FakeSyncMetaStore();
  final connectivity = FakeConnectivityChecker();
  final scheduler = FakeSyncScheduler();
  final clock = FakeClock(DateTime.fromMillisecondsSinceEpoch(1796000000000));

  late final SyncFirestore repo;
  UserProgress local = _localWith();

  _Harness() {
    repo = SyncFirestore(
      gateway: gateway,
      metaStore: metaStore,
      connectivity: connectivity,
      scheduler: scheduler,
      now: clock.call,
    );
    repo.bindLocal(
      readLocal: () => local,
      adoptMerged: (merged) async {
        local = merged;
      },
      adoptCloud: (replacement) async {
        local = replacement;
      },
    );
  }

  Future<void> attach() =>
      repo.attachSession(uid: _uid, email: 'ana@example.com');

  /// Siembra un remoto completo (meta + progress + settings).
  void seedRemote({
    required UserProgress remote,
    int updatedAt = 2000,
    Map<String, dynamic>? settingsDoc,
  }) {
    final packed = encodeState(remote.toJson());
    gateway.docs['users/$_uid/data/progress'] = <String, dynamic>{
      'z': packed.z,
      'enc': packed.enc,
      'n': packed.n,
      'updatedAt': updatedAt,
    };
    gateway.docs['users/$_uid/data/settings'] = <String, dynamic>{
      's': settingsDoc ?? settingsForCloud(remote.settings),
      'updatedAt': updatedAt,
    };
    gateway.docs['users/$_uid'] = <String, dynamic>{
      'schemaVersion': 1,
      'updatedAt': updatedAt,
      'device': 'Web',
      'progressSize': packed.n,
      'app': 'tuki-speak',
    };
  }

  /// Decodifica el progreso que quedó en el gateway.
  UserProgress remoteProgressInGateway() {
    final doc = gateway.docs['users/$_uid/data/progress']!;
    return UserProgress.fromJson(
      decodeState('${doc['enc'] as String}${doc['z'] as String}'),
    );
  }
}

void main() {
  group('F2-T31 cloudPush con fakes', () {
    test('primer push: batch con progress + settings + meta', () async {
      final h = _Harness();
      await h.attach();
      final writes = await h.repo.cloudPush();
      expect(writes, 3);
      expect(h.gateway.commits, hasLength(1));
      final paths = h.gateway.commits.single.map((w) => w.path).toSet();
      expect(paths, <String>{
        'users/$_uid/data/progress',
        'users/$_uid/data/settings',
        'users/$_uid',
      });
      final meta = h.gateway.docs['users/$_uid']!;
      expect(meta['schemaVersion'], 1);
      expect(meta['app'], 'tuki-speak');
      expect(meta['progressSize'], greaterThan(0));
      expect(meta['device'], 'Android · Flutter');
      final progress = h.gateway.docs['users/$_uid/data/progress']!;
      expect(progress['enc'], 'TK1');
      expect(progress['n'], greaterThan(0));
      // La meta se escribe con merge (no pisa otros campos).
      expect(
        h.gateway.commits.single
            .firstWhere((w) => w.path == 'users/$_uid')
            .merge,
        isTrue,
      );
      expect(h.repo.cloudMeta.p, isNotNull);
      expect(h.repo.cloudMeta.s, isNotNull);
      expect(h.repo.cloudMeta.progressSize, greaterThan(0));
      expect(h.repo.dirty, isFalse);
    });

    test('segundo push sin cambios: 0 escrituras', () async {
      final h = _Harness();
      await h.attach();
      expect(await h.repo.cloudPush(), 3);
      expect(await h.repo.cloudPush(), 0);
      expect(h.gateway.commits, hasLength(1));
    });

    test('solo cambia settings: solo settings + meta (no progress)', () async {
      final h = _Harness();
      await h.attach();
      await h.repo.cloudPush();
      final zBefore =
          h.gateway.docs['users/$_uid/data/progress']!['z'] as String;
      h.local = _localWith(
        settings: <String, dynamic>{
          ...defaultProgressSettings,
          'theme': 'dark',
        },
      );
      final writes = await h.repo.cloudPush();
      expect(writes, 2);
      final paths = h.gateway.commits.last.map((w) => w.path).toSet();
      expect(paths, <String>{'users/$_uid/data/settings', 'users/$_uid'});
      expect(h.gateway.docs['users/$_uid/data/progress']!['z'], zBefore);
      final settingsDoc = h.gateway.docs['users/$_uid/data/settings']!;
      expect((settingsDoc['s'] as Map)['theme'], 'dark');
    });

    test('solo cambia el progreso: solo progress + meta', () async {
      final h = _Harness();
      await h.attach();
      await h.repo.cloudPush();
      h.local = _localWith(xp: 150);
      expect(await h.repo.cloudPush(), 2);
      final paths = h.gateway.commits.last.map((w) => w.path).toSet();
      expect(paths, <String>{'users/$_uid/data/progress', 'users/$_uid'});
    });

    test('settings en la nube: sin claves API y sin azureRegion', () async {
      final h = _Harness();
      await h.attach();
      h.local = _localWith(
        settings: <String, dynamic>{
          ...defaultProgressSettings,
          'theme': 'dark',
          'azureRegion': 'eastus',
          'geminiKey': 'SECRETO',
        },
      );
      await h.repo.cloudPush();
      final s =
          h.gateway.docs['users/$_uid/data/settings']!['s']
              as Map<String, dynamic>;
      expect(s.containsKey('geminiKey'), isFalse);
      expect(s.containsKey('azureRegion'), isFalse);
      expect(s['theme'], 'dark');
      // En local, en cambio, azureRegion SE PRESERVA (H01-09).
      expect(h.local.settings['azureRegion'], 'eastus');
    });

    test('debounce 8 s / mínimo 45 s: wait = max, no suma', () async {
      final h = _Harness();
      await h.attach();
      // Sin última sync: debounce (8 s).
      h.repo.markDirty();
      expect(h.scheduler.scheduledWaits, <Duration>[
        const Duration(milliseconds: 8000),
      ]);
      h.scheduler.cancel();
      h.scheduler.scheduledWaits.clear();
      // Push a T; cambio a T+10 s: mínimo 45 s → espera 35 s.
      await h.repo.cloudPush();
      h.clock.now = h.clock.now.add(const Duration(seconds: 10));
      h.repo.markDirty();
      expect(h.scheduler.scheduledWaits, <Duration>[
        const Duration(milliseconds: 35000),
      ]);
      // Un segundo markDirty no programa otro ciclo.
      h.repo.markDirty();
      expect(h.scheduler.scheduledWaits, hasLength(1));
    });
  });

  group('F2-T32 cloudFirstSync modo merge', () {
    test('con remoto: fusiona, sube y avisa «combinado»', () async {
      final h = _Harness();
      await h.attach();
      h.seedRemote(remote: _localWith(xp: 250, coins: 999));
      final outcome = await h.repo.cloudFirstSync(
        askOtherOwner: ({required ownerEmail, required hasRemote}) async =>
            FirstSyncChoice.merge,
      );
      expect(outcome.mode, FirstSyncMode.merge);
      expect(
        outcome.message,
        'Progreso de la nube combinado con este dispositivo',
      );
      expect(outcome.cancelled, isFalse);
      // Fusión: xp máx. (250) y coins máx. por regla por campo (999).
      expect(h.local.xp, 250);
      expect(h.local.coins, 999);
      // Después del merge sube (force: false, firmas distintas).
      expect(h.gateway.commits, hasLength(1));
      expect(h.remoteProgressInGateway().xp, 250);
      // El dueño queda guardado y `seen` es la hora del push: la PWA
      // pone `seen: now` en `cloudPush` (`account.js:197`), no el
      // `updatedAt` remoto previo.
      expect(h.metaStore.owner?.uid, _uid);
      expect(h.repo.cloudMeta.seen, 1796000000000);
    });
  });

  group('F2-T33 cloudFirstSync modo upload', () {
    test('sin remoto: sube el progreso local', () async {
      final h = _Harness();
      await h.attach();
      final outcome = await h.repo.cloudFirstSync(
        askOtherOwner: ({required ownerEmail, required hasRemote}) async =>
            FirstSyncChoice.merge,
      );
      expect(outcome.mode, FirstSyncMode.upload);
      expect(outcome.message, 'Tu progreso se subió a la nube');
      expect(h.gateway.commits, hasLength(1));
      expect(h.remoteProgressInGateway().xp, 100);
    });
  });

  group('F2-T34 cloudFirstSync modo cloud y cancelación', () {
    test('otra cuenta + «Usar solo mi cuenta»: reemplaza lo local', () async {
      final h = _Harness();
      await h.attach();
      h.metaStore.owner = const CloudOwner(
        uid: 'uid-otra',
        email: 'otra@example.com',
      );
      h.seedRemote(remote: _localWith(xp: 250, coins: 999));
      var asked = false;
      final outcome = await h.repo.cloudFirstSync(
        askOtherOwner: ({required ownerEmail, required hasRemote}) async {
          asked = true;
          expect(ownerEmail, 'otra@example.com');
          expect(hasRemote, isTrue);
          return FirstSyncChoice.cloud;
        },
      );
      expect(asked, isTrue);
      expect(outcome.mode, FirstSyncMode.cloud);
      expect(outcome.message, 'Usando el progreso de esta cuenta.');
      expect(h.local.xp, 250);
      expect(h.local.coins, 999);
    });

    test('otra cuenta + Cancelar: cierra sesión sin tocar lo local', () async {
      final h = _Harness();
      await h.attach();
      h.metaStore.owner = const CloudOwner(
        uid: 'uid-otra',
        email: 'otra@example.com',
      );
      h.seedRemote(remote: _localWith(xp: 250, coins: 999));
      final outcome = await h.repo.cloudFirstSync(
        askOtherOwner: ({required ownerEmail, required hasRemote}) async =>
            FirstSyncChoice.cancel,
      );
      expect(outcome.cancelled, isTrue);
      expect(h.local.xp, 100);
      expect(h.local.coins, 50);
      expect(h.gateway.commits, isEmpty);
    });

    test('sin otra cuenta no pregunta (sin diálogo)', () async {
      final h = _Harness();
      await h.attach();
      var asked = false;
      await h.repo.cloudFirstSync(
        askOtherOwner: ({required ownerEmail, required hasRemote}) async {
          asked = true;
          return FirstSyncChoice.merge;
        },
      );
      expect(asked, isFalse);
    });
  });

  group('F2-T35 descarga (pull)', () {
    test('enc inválido: error explícito, sin adopción parcial', () async {
      final h = _Harness();
      await h.attach();
      h.seedRemote(remote: _localWith(xp: 250));
      h.gateway.docs['users/$_uid/data/progress']!['enc'] = 'TK9';
      final outcome = await h.repo.cloudSync(reason: 'manual');
      expect(outcome.error?.kind, SyncFailureKind.invalidRemote);
      expect(h.local.xp, 100);
      expect(h.gateway.commits, isEmpty);
    });

    test('z no-string: error explícito, sin adopción parcial', () async {
      final h = _Harness();
      await h.attach();
      h.seedRemote(remote: _localWith(xp: 250));
      h.gateway.docs['users/$_uid/data/progress']!['z'] = 123;
      final outcome = await h.repo.cloudSync(reason: 'manual');
      expect(outcome.error?.kind, SyncFailureKind.invalidRemote);
      expect(h.local.xp, 100);
    });

    test('settings remoto sin claves en claro', () async {
      final h = _Harness();
      await h.attach();
      // `mt` remoto mayor que el local: en la PWA los ajustes remotos
      // ganan solo si `mt` remoto > local (`mergeStates`, regla de
      // settings; el doc `data/settings` entra vía `readData` y luego
      // pasa por esa regla, `account.js:167`). Sin `mt` mayor, los
      // ajustes locales mandarían y el tema quedaría 'light'.
      h.seedRemote(
        remote: _localWith(xp: 250).copyWith(mt: 999999),
        settingsDoc: <String, dynamic>{
          'theme': 'dark',
          'geminiKey': 'SECRETO',
          'openaiKey': 'SECRETO',
          'azureKey': 'SECRETO',
          'apiKey': 'SECRETO',
          'token': 'SECRETO',
        },
      );
      final outcome = await h.repo.cloudSync(reason: 'manual');
      expect(outcome.error, isNull);
      expect(outcome.pulled, isTrue);
      expect(h.local.settings['theme'], 'dark');
      expect(h.local.settings.containsKey('geminiKey'), isFalse);
      expect(h.local.settings.containsKey('openaiKey'), isFalse);
      expect(h.local.settings.containsKey('azureKey'), isFalse);
    });
  });

  group('F2-T37 sync sin conexión', () {
    test(
      'sin red: dirty, sin llamadas, sin ciclo; al volver, programa',
      () async {
        final h = _Harness();
        await h.attach();
        h.repo.markDirty();
        expect(h.repo.dirty, isTrue);
        h.connectivity.online = false;
        final outcome = await h.repo.cloudSync(reason: 'auto');
        expect(outcome.offline, isTrue);
        expect(outcome.error, isNull);
        expect(h.gateway.reads, isEmpty);
        expect(h.gateway.commits, isEmpty);
        expect(h.repo.dirty, isTrue);
        expect(h.local.xp, 100);
        // Sin ciclo programado por el sync sin conexión (lo programa el
        // listener de conectividad al volver la red, no el sync).
        h.scheduler.cancel();
        h.scheduler.scheduledWaits.clear();
        h.connectivity.online = true;
        h.repo.scheduleCycle();
        expect(h.scheduler.scheduledWaits, <Duration>[
          const Duration(milliseconds: 8000),
        ]);
        await h.scheduler.fire();
        expect(h.gateway.commits, hasLength(1));
        expect(h.repo.dirty, isFalse);
      },
    );
  });

  group('F2-T37b guarda anti-vacío', () {
    test(
      'local vaciado tras sync: pull + merge, el remoto sobrevive',
      () async {
        final h = _Harness();
        await h.attach();
        await h.repo.cloudPush();
        expect(h.repo.cloudMeta.progressSize, greaterThan(0));
        // El usuario vacía lo local (p. ej. borrado accidental) pero
        // conserva 75 monedas: el vacío NUNCA se sube sobre el remoto.
        h.local = const UserProgress(coins: 75);
        final writes = await h.repo.cloudPush();
        // Pull + merge primero (xp 100 del remoto, coins máx. 75) y solo
        // entonces se sube el fusionado.
        expect(h.local.xp, 100);
        expect(h.local.coins, 75);
        expect(writes, 3);
        expect(h.remoteProgressInGateway().xp, 100);
        expect(h.remoteProgressInGateway().coins, 75);
      },
    );

    test('local vaciado sin nada nuevo: el merge sube el fusionado, el vacío nunca pisa el remoto', () async {
      final h = _Harness();
      await h.attach();
      await h.repo.cloudPush();
      h.local = const UserProgress(coins: 50);
      final writes = await h.repo.cloudPush();
      // El pull + merge restaura lo local (xp 100) y el push sube el
      // fusionado: son 3 escrituras, no 0, porque el merge normaliza
      // el estado (números int → double vía `sanitizeState` y
      // `fix251` 0 → 1, quirk de la PWA): el blob fusionado difiere
      // del primer push aunque los valores sean los mismos. Es UNA
      // subida redundante tras el primer merge; después se estabiliza
      // (lo local ya queda normalizado). Lo que el guard garantiza es
      // que el vacío NUNCA sobrescribe el remoto.
      expect(writes, 3);
      expect(h.local.xp, 100);
      expect(h.remoteProgressInGateway().xp, 100);
      expect(h.remoteProgressInGateway().coins, 50);
    });

    test('remoto también vacío: el push procede normal', () async {
      final h = _Harness();
      // Simula un sync previo no vacío en la meta persistida.
      h.metaStore.metas[_uid] = const CloudMeta(
        p: 'x',
        s: 'y',
        seen: 1000,
        last: 1000,
        progressSize: 500,
      );
      await h.attach();
      h.seedRemote(remote: const UserProgress());
      h.local = const UserProgress();
      final writes = await h.repo.cloudPush();
      expect(writes, 3);
      expect(h.remoteProgressInGateway().xp, 0);
    });
  });

  group('F2-T38 no-reintento en escrituras', () {
    test(
      '(a)+(c) transitorio: sin inmediato; UN ciclo; el ciclo reintenta',
      () async {
        final h = _Harness();
        await h.attach();
        h.repo.markDirty();
        h.scheduler.cancel();
        h.scheduler.scheduledWaits.clear();
        h.gateway.errorToThrow = firestoreError('unavailable');
        final outcome = await h.repo.cloudSync(reason: 'manual');
        expect(outcome.error?.kind, SyncFailureKind.transient);
        expect(h.gateway.commits, isEmpty);
        // (a) ningún reintento inmediato: solo 1 intento (0 commits por
        // el fallo) y UN ciclo programado.
        expect(h.scheduler.scheduledWaits, hasLength(1));
        // (c) el ciclo programado es el reintento: ahora sano, sube.
        await h.scheduler.fire();
        expect(h.gateway.commits, hasLength(1));
        expect(h.repo.dirty, isFalse);
        expect(h.scheduler.hasScheduled, isFalse);
      },
    );

    test('(d) permanente: ningún ciclo', () async {
      final h = _Harness();
      await h.attach();
      h.repo.markDirty();
      h.scheduler.cancel();
      h.scheduler.scheduledWaits.clear();
      h.gateway.errorToThrow = firestoreError('permission-denied');
      final outcome = await h.repo.cloudSync(reason: 'manual');
      expect(outcome.error?.kind, SyncFailureKind.permanent);
      expect(h.scheduler.scheduledWaits, isEmpty);
      expect(h.scheduler.hasScheduled, isFalse);
    });

    test('429/resource-exhausted: nunca automático, ningún ciclo', () async {
      final h = _Harness();
      await h.attach();
      h.repo.markDirty();
      h.scheduler.cancel();
      h.scheduler.scheduledWaits.clear();
      h.gateway.errorToThrow = firestoreError('resource-exhausted');
      final outcome = await h.repo.cloudSync(reason: 'manual');
      expect(outcome.error?.kind, SyncFailureKind.quota);
      expect(h.scheduler.scheduledWaits, isEmpty);
      // Solo hubo el intento manual: sin reintento automático.
      expect(h.gateway.totalWrites, 0);
    });

    test('manual tras permanente: el usuario sí puede reintentar', () async {
      final h = _Harness();
      await h.attach();
      h.gateway.errorToThrow = firestoreError('permission-denied');
      final first = await h.repo.cloudSync(reason: 'manual');
      expect(first.error?.kind, SyncFailureKind.permanent);
      final second = await h.repo.cloudSync(reason: 'manual');
      expect(second.error, isNull);
      expect(second.writes, 3);
    });
  });
}
