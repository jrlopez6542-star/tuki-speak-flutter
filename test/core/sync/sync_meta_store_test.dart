// Tests de SharedPrefsSyncMetaStore (persistencia local de dueño +
// cloudMeta). Sin Firebase real: `SharedPreferences` mockeado con
// valores iniciales vacíos.

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tukispeak/core/sync/sync_meta_store.dart';
import 'package:tukispeak/core/sync/sync_repository.dart';

void main() {
  late SharedPrefsSyncMetaStore store;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    store = SharedPrefsSyncMetaStore();
  });

  group('dueño del dispositivo (FB_OWNER)', () {
    test('vacío al inicio; save/read round-trip; clear lo borra', () async {
      expect(await store.readOwner(), isNull);
      await store.saveOwner(
        const CloudOwner(uid: 'uid-1', email: 'ana@example.com'),
      );
      final owner = await store.readOwner();
      expect(owner?.uid, 'uid-1');
      expect(owner?.email, 'ana@example.com');
      await store.clearOwner();
      expect(await store.readOwner(), isNull);
    });

    test('JSON corrupto: readOwner devuelve null sin lanzar', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        SharedPrefsSyncMetaStore.ownerKey: 'esto no es json',
      });
      expect(await store.readOwner(), isNull);
    });

    test('JSON no-mapa: readOwner devuelve null sin lanzar', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        SharedPrefsSyncMetaStore.ownerKey: '[1, 2, 3]',
      });
      expect(await store.readOwner(), isNull);
    });
  });

  group('cloudMeta por UID (CLOUD_META)', () {
    const meta = CloudMeta(
      p: '111',
      s: '222',
      seen: 2000,
      last: 3000,
      progressSize: 512,
    );

    test('vacío al inicio; save/read round-trip por UID', () async {
      expect(await store.readCloudMeta('uid-1'), isNull);
      await store.saveCloudMeta('uid-1', meta);
      final read = await store.readCloudMeta('uid-1');
      expect(read?.p, '111');
      expect(read?.s, '222');
      expect(read?.seen, 2000);
      expect(read?.last, 3000);
      expect(read?.progressSize, 512);
      // Otro UID no ve la meta de este.
      expect(await store.readCloudMeta('uid-2'), isNull);
    });

    test('dos UIDs conviven en el mismo mapa', () async {
      await store.saveCloudMeta('uid-1', meta);
      await store.saveCloudMeta(
        'uid-2',
        const CloudMeta(p: '9', s: '8', seen: 1, last: 1, progressSize: 1),
      );
      expect((await store.readCloudMeta('uid-1'))?.p, '111');
      expect((await store.readCloudMeta('uid-2'))?.p, '9');
    });

    test('mapa corrupto: save lo re-escribe solo con esta entrada', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        SharedPrefsSyncMetaStore.cloudMetaKey: 'esto no es json',
      });
      await store.saveCloudMeta('uid-1', meta);
      expect((await store.readCloudMeta('uid-1'))?.p, '111');
    });

    test('entrada corrupta de otro UID no rompe la lectura', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        SharedPrefsSyncMetaStore.cloudMetaKey: '{"uid-2": "basura"}',
      });
      expect(await store.readCloudMeta('uid-2'), isNull);
      expect(await store.readCloudMeta('uid-1'), isNull);
    });
  });
}
