// Desbloqueo secuencial de lecciones.
//
// Port EXACTO de la PWA (`src/main.js:568`):
// ```js
// export const isUnlocked = l => S.settings.freeMode
//   || l.idx === 0
//   || isDone(LESSONS[l.idx - 1].id)
//   || isDone(l.id);
// ```
// Regla: modo libre, o primera lección, o la lección anterior está hecha,
// o esta misma lección ya está hecha. Función pura: sin estado global, sin
// Flutter; el llamador aporta `isDone` y los IDs (el índice global `idx`
// viene del JSON, derivado como en `src/main.js:565-567`).

/// ¿Está desbloqueada la lección [id]?
///
/// - [freeMode]: `S.settings.freeMode` (todo desbloqueado).
/// - [idx]: índice global de la lección (0..49).
/// - [isDone]: si la lección con ese ID está completada.
/// - [id]: ID de la lección a comprobar.
/// - [previousId]: ID de la lección anterior (`LESSONS[idx - 1]`), o
///   `null` cuando [idx] es 0 (no hay anterior).
bool isUnlocked({
  required bool freeMode,
  required int idx,
  required bool Function(String id) isDone,
  required String id,
  required String? previousId,
}) {
  if (freeMode) return true;
  if (idx == 0) return true;
  if (previousId != null && isDone(previousId)) return true;
  return isDone(id);
}
