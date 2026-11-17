// Tests de `LocalStorePrefs` (F1-2, F1-T12 parcial): SharedPreferences
// con valores mock; cubre el contrato clave/valor de `LocalStore`.

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tukispeak/core/storage/local_store_prefs.dart';

void main() {
  late LocalStorePrefs store;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    store = LocalStorePrefs();
  });

  test('write + read: round-trip de un string', () async {
    await store.write('k', 'v');
    expect(await store.read('k'), 'v');
  });

  test('read de clave ausente devuelve null', () async {
    expect(await store.read('no-existe'), isNull);
  });

  test('write sobrescribe el valor anterior', () async {
    await store.write('k', 'uno');
    await store.write('k', 'dos');
    expect(await store.read('k'), 'dos');
  });

  test('containsKey: true solo si hay valor', () async {
    expect(await store.containsKey('k'), isFalse);
    await store.write('k', 'v');
    expect(await store.containsKey('k'), isTrue);
  });

  test('remove borra la clave', () async {
    await store.write('k', 'v');
    await store.remove('k');
    expect(await store.read('k'), isNull);
    expect(await store.containsKey('k'), isFalse);
  });

  test('clear borra todo lo guardado', () async {
    await store.write('a', '1');
    await store.write('b', '2');
    await store.clear();
    expect(await store.read('a'), isNull);
    expect(await store.read('b'), isNull);
  });

  test('el blob de progreso vive bajo la clave tuki_flutter.v1', () async {
    const blob = '{"v":2,"xp":10}';
    await store.write('tuki_flutter.v1', blob);
    expect(await store.read('tuki_flutter.v1'), blob);
    // La clave de la PWA (`tukiSpeak.v1`) no se toca.
    expect(await store.containsKey('tukiSpeak.v1'), isFalse);
  });
}
