// Cubit de progreso (D-01: Cubit para estados simples).
//
// Núcleo de `S` de la PWA (contrato D-05): el estado ES [UserProgress].
// En F1 escribe SOLO local (`LocalStore`, clave `tuki_flutter.v1`):
// carga al arrancar con fallback a estado nuevo y guarda en cada
// mutación (como el `save()` de la PWA, `src/main.js:561`). Nada de
// nube (F2) ni de `mergeStates` en ningún camino (PLAN-001 §E.2).

import 'dart:convert';

import 'package:bloc/bloc.dart';
import 'package:tukispeak/core/storage/local_store.dart';
import 'package:tukispeak/features/lesson/domain/finish_lesson.dart';
import 'package:tukispeak/features/progress/domain/user_progress.dart';

/// Clave del blob de progreso en el almacenamiento local.
///
/// Distinta de `tukiSpeak.v1` de la PWA (PLAN-001 §B.1): la app
/// Flutter y la PWA no comparten el progreso guardado.
const String progressStorageKey = 'tuki_flutter.v1';

/// Progreso del usuario con persistencia local (F1-2).
class ProgressCubit extends Cubit<UserProgress> {
  /// [initial] permite inyectar un progreso en tests; por defecto, el
  /// estado inicial por defecto (`UserProgress()` con valores a cero).
  ///
  /// [store] es la persistencia local; sin él el Cubit solo vive en
  /// memoria (como en F0). Con él, [load] lee el blob guardado al
  /// arrancar y cada mutación ([update]/[save]) lo reescribe.
  ProgressCubit({UserProgress? initial, this.store})
    : super(initial ?? const UserProgress());

  /// Persistencia local, o `null` si el Cubit solo vive en memoria.
  final LocalStore? store;

  /// Carga el progreso guardado y lo emite.
  ///
  /// Sin nada guardado, o con JSON inválido (o que no es un objeto),
  /// emite un estado nuevo (`UserProgress.fresh()`) y no falla.
  /// Sin [LocalStore] no hace nada (el estado inicial queda como está).
  Future<void> load() async {
    final store = this.store;
    if (store == null) return;
    try {
      final raw = await store.read(progressStorageKey);
      if (raw == null) {
        emit(UserProgress.fresh());
        return;
      }
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        emit(UserProgress.fresh());
        return;
      }
      emit(UserProgress.fromJson(decoded));
    } catch (_) {
      emit(UserProgress.fresh());
    }
  }

  /// Emite [next] como estado nuevo y lo persiste.
  ///
  /// El estado en memoria se actualiza aunque el guardado falle: como
  /// la PWA (`save()` traga el error con `console.warn`,
  /// `src/main.js:561`), un fallo de escritura no rompe la sesión.
  Future<void> update(UserProgress next) async {
    emit(next);
    await _persist();
  }

  /// Completa una lección (I-F1-07): aplica `finishLesson` al estado
  /// actual y lo persiste con UN solo [update] (una sola escritura).
  ///
  /// ÚNICO punto de escritura de finalización: el `LessonBloc` la
  /// llama al emitir `LessonComplete`; la página de lección NO escribe
  /// (solo muestra el resultado). Así no hay doble escritura: ni dos
  /// `update()` ni escritura directa al store saltándose el Cubit.
  /// Devuelve el resumen de lo ganado (para la victoria).
  Future<LessonFinishOutcome> completeLesson(
    LessonCompletion completion,
  ) async {
    final outcome = finishLesson(state, completion);
    await update(outcome.progress);
    return outcome;
  }

  /// Persiste el estado actual sin cambiarlo.
  Future<void> save() => _persist();

  Future<void> _persist() async {
    final store = this.store;
    if (store == null) return;
    try {
      await store.write(progressStorageKey, jsonEncode(state.toJson()));
    } catch (_) {
      // Guardado local fallido: el estado en memoria sigue válido
      // (la PWA hace lo mismo: `save()` traga el error).
    }
  }
}
