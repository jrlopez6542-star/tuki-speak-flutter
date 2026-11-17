// La única lección jugable en F1 (D-03, PLAN-001 §D.3; F1-D-07).
//
// `novice-greetings` es la única lección que Aprender puede abrir en
// F1. `novice-courtesy` y `novice-survival` se muestran pero no se
// abren (aunque `courtesy` se desbloquee al completar `greetings`),
// y ninguna lección de u1–u16 se abre. Función pura: sin Flutter.

/// ID de la única lección jugable en F1.
const String playableLessonId = 'novice-greetings';

/// ¿Puede abrirse la lección [lessonId] en F1?
///
/// Solo `novice-greetings` y solo si está desbloqueada ([unlocked]
/// viene de `isUnlocked`, `unlock.dart`). Cualquier otra lección es
/// visible pero no jugable en F1, esté bloqueada o no.
bool isLessonPlayable({required String lessonId, required bool unlocked}) =>
    lessonId == playableLessonId && unlocked;
