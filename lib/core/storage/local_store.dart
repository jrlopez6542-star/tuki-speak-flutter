// Interfaz de persistencia local (PLAN-001 §B.1, D-04).
//
// SOLO INTERFAZ EN F0: la implementación con `shared_preferences`
// (clave `tuki_flutter.v1`) llega en F1. Ningún widget ni repositorio
// toca el almacenamiento directamente: todo pasa por esta interfaz.
//
// La interfaz es clave/valor con strings; los modelos se serializan a
// JSON antes de guardarse (ver `UserProgress.toJson`).

/// Persistencia local clave/valor (implementación en F1).
abstract class LocalStore {
  /// Lee el valor de [key], o `null` si no existe.
  Future<String?> read(String key);

  /// Guarda [value] bajo [key].
  Future<void> write(String key, String value);

  /// Borra [key] si existe.
  Future<void> remove(String key);

  /// Si [key] tiene un valor guardado.
  Future<bool> containsKey(String key);

  /// Borra todo lo guardado por la app.
  Future<void> clear();
}
