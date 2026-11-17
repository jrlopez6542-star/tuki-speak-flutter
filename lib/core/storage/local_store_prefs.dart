// Implementación `SharedPreferences` de `LocalStore` (F1-2, D-04).
//
// Solo local, sin nube (F2). Este store es clave/valor genérico y no
// conoce el modelo: la clave del blob de progreso (`tuki_flutter.v1`,
// distinta de `tukiSpeak.v1` de la PWA) la define el consumidor
// (`ProgressCubit.progressStorageKey`, PLAN-001 §B.1).

import 'package:shared_preferences/shared_preferences.dart';
import 'package:tukispeak/core/storage/local_store.dart';

/// `LocalStore` sobre `SharedPreferences`.
class LocalStorePrefs implements LocalStore {
  @override
  Future<String?> read(String key) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(key);
  }

  @override
  Future<void> write(String key, String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, value);
  }

  @override
  Future<void> remove(String key) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(key);
  }

  @override
  Future<bool> containsKey(String key) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.containsKey(key);
  }

  @override
  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
  }
}
