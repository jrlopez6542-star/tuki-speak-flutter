// Cubit de progreso (D-01: Cubit para estados simples).
//
// Núcleo de `S` de la PWA (contrato D-05): el estado ES [UserProgress].
// En F1 escribía SOLO local (`LocalStore`, clave `tuki_flutter.v1`).
// En F2 escribe en el almacén estructurado (`StructuredProgressStore`,
// `sqflite`, PLAN-001 §B.5): blob + tablas derivadas en UNA transacción
// por mutación, con `rev` incremental. La carga re-aplica la reparación
// por campo (`parseAndRepairProgress`, Q1 de I-F2-07) para que el
// `placement='legacy'` de blobs v=1 materialice. Nada de nube ni de
// `mergeStates` en ningún camino salvo [adoptMerged] / [adoptCloud]
// (I-F2-04): son los únicos puntos de entrada de la nube — adoptan un
// estado fusionado o de reemplazo y NUNCA marcan `dirty` (la adopción
// no es un cambio local pendiente de subir).

import 'dart:convert';

import 'package:bloc/bloc.dart';
import 'package:tukispeak/core/storage/local_store.dart';
import 'package:tukispeak/core/storage/migrate_prefs_to_sqflite.dart';
import 'package:tukispeak/features/lesson/domain/finish_lesson.dart';
import 'package:tukispeak/features/progress/domain/badges.dart';
import 'package:tukispeak/features/progress/domain/streak.dart' as streak;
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
  /// [store] es la persistencia local clave/valor (F1); sin él el Cubit
  /// solo vive en memoria (como en F0). Con él, [load] lee el blob
  /// guardado al arrancar y cada mutación ([update]/[save]) lo
  /// reescribe.
  ///
  /// [structuredStore] es el almacén estructurado F2 (`sqflite`); cuando
  /// está presente, Manda sobre [store]: [load] lee el blob desde él y
  /// [_persist] escribe blob + tablas derivadas en una transacción.
  /// [writesSuspended] bloquea las escrituras (migración en cuarentena
  /// o fallida: vacío solo en memoria hasta decisión del usuario,
  /// PLAN-001 §B.5); [resumeWrites] lo levanta tras una migración
  /// exitosa.
  ProgressCubit({
    UserProgress? initial,
    this.store,
    this.structuredStore,
    this.writesSuspended = false,
  }) : super(initial ?? const UserProgress());

  /// Persistencia local clave/valor (F1), o `null` si el Cubit solo
  /// vive en memoria.
  final LocalStore? store;

  /// Almacén estructurado F2 (`sqflite`), o `null` (ruta F1).
  final StructuredProgressStore? structuredStore;

  /// Escrituras bloqueadas (migración sin completar). El estado en
  /// memoria sigue actualizándose; solo se suspende la persistencia.
  bool writesSuspended;

  /// Se llama tras cada mutación local persistida por [update], salvo
  /// las aplicadas por [adoptMerged] / [adoptCloud] (adopción de la
  /// nube: nunca es un cambio local pendiente de subir).
  ///
  /// La fija el [SyncCubit] al construirse (I-F2-04): marca `dirty` y
  /// programa el push (debounce 8 s / mínimo 45 s). `null` sin sync.
  void Function()? onLocalChange;

  /// `true` mientras [adoptMerged] / [adoptCloud] aplican un estado de
  /// la nube (suprime [onLocalChange] en ese [update]).
  bool _adoptingFromCloud = false;

  /// Bloquea las escrituras (cuarentena / fallo de migración).
  void suspendWrites() => writesSuspended = true;

  /// Levanta el bloqueo de escrituras (migración completada).
  void resumeWrites() => writesSuspended = false;

  /// Carga el progreso guardado y lo emite.
  ///
  /// Con [structuredStore]: lee el blob y re-aplica la reparación por
  /// campo (Q1 de I-F2-07). Sin blob, o con blob inválido (o que no es
  /// un objeto), emite un estado nuevo (`UserProgress.fresh()`) y no
  /// falla. Sin ningún store no hace nada (el estado inicial queda
  /// como está).
  Future<void> load() async {
    final structured = structuredStore;
    if (structured != null) {
      try {
        final blob = await structured.readProgressBlob();
        if (blob == null) {
          emit(UserProgress.fresh());
          return;
        }
        final repaired = parseAndRepairProgress(blob);
        emit(UserProgress.fromJson(repaired.parsed));
      } catch (_) {
        emit(UserProgress.fresh());
      }
      return;
    }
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
  ///
  /// Tras persistir, avisa a [onLocalChange] (el sync marca `dirty`),
  /// salvo durante [adoptMerged] / [adoptCloud].
  Future<void> update(UserProgress next) async {
    emit(next);
    await _persist();
    if (!_adoptingFromCloud) onLocalChange?.call();
  }

  /// Completa una lección (I-F1-07): aplica `finishLesson` al estado
  /// actual y lo persiste con UN solo [updateWithBadges] (una sola
  /// escritura, con `checkBadges` encima: completar una lección
  /// puede desbloquear insignias — primera lección, unidad, racha,
  /// meta — y el trofeo de unidad ya viene en el `outcome`).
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
    // La insignia se marca con el instante de finalización de la
    // lección (`completion.nowMs`), no con la hora de persistir.
    await updateWithBadges(outcome.progress, nowMs: completion.nowMs);
    return outcome;
  }

  /// Emite [next] como estado nuevo, con las insignias recién
  /// ganadas fundidas (`checkBadges`, `src/main.js:1736-1740`), y lo
  /// persiste con UN solo [update] (una sola escritura).
  ///
  /// Punto único de entrada de insignias: TODA mutación que pueda
  /// desbloquear (completar lección, repaso, cofre, reto, racha)
  /// pasa por aquí — una sola llamada a `checkBadges` por mutación,
  /// sin doble escritura. Devuelve los ids recién desbloqueados
  /// (para avisar en la UI; hoy solo se muestran en la pantalla de
  /// insignias).
  ///
  /// [nowMs] fija el instante (tests); por defecto, la hora actual.
  /// Es el mismo instante que marca `badges[id] = timestamp`.
  Future<List<String>> updateWithBadges(UserProgress next, {int? nowMs}) async {
    final instant = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    final fresh = checkBadges(next, nowMs: instant);
    final merged = fresh.isEmpty
        ? next
        : next.copyWith(badges: <String, dynamic>{...next.badges, ...fresh});
    await update(merged);
    return fresh.keys.toList();
  }

  /// Suma [amount] XP vía `addXP` ([streak.applyAddXp], racha +
  /// `days[hoy]` + protectores) y aplica insignias, en UN solo
  /// `update`.
  ///
  /// Es la vía que usa el repaso para su +5 XP al terminar la sesión
  /// (`src/main.js:1634`): antes el `ReviewCubit` sumaba solo
  /// `xp`/`reviewed`, sin días ni racha (divergencia de I-F2-05,
  /// resuelta aquí). [base] es el progreso sobre el que se suma
  /// (por defecto, el estado actual); [nowMs] fija el instante.
  /// Devuelve el resultado de `addXP` (racha, protectores).
  Future<streak.AddXpOutcome> addXp(
    int amount, {
    UserProgress? base,
    int? nowMs,
  }) async {
    final instant = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    final outcome = streak.applyAddXp(base ?? state, amount, nowMs: instant);
    await updateWithBadges(outcome.progress, nowMs: instant);
    return outcome;
  }

  /// Reclama el cofre diario ([streak.claimDailyChest]: +15 XP /
  /// +45 🪙) en UN solo `update` (con insignias). Devuelve el
  /// resultado, o `null` si hoy no se puede reclamar (meta sin
  /// cumplir o ya reclamado).
  Future<streak.RewardOutcome?> claimDailyChest({int? nowMs}) async {
    final instant = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    final outcome = streak.claimDailyChest(state, nowMs: instant);
    if (outcome == null) return null;
    await updateWithBadges(outcome.progress, nowMs: instant);
    return outcome;
  }

  /// Reclama el reto [questId] (`q1`/`q2`/`q3`,
  /// [streak.claimQuest]: +10 XP y monedas) en UN solo `update`
  /// (con insignias). Devuelve el resultado, o `null` si el reto no
  /// está cumplido o ya se reclamó hoy.
  Future<streak.RewardOutcome?> claimQuest(String questId, {int? nowMs}) async {
    final instant = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    final outcome = streak.claimQuest(state, questId, nowMs: instant);
    if (outcome == null) return null;
    await updateWithBadges(outcome.progress, nowMs: instant);
    return outcome;
  }

  /// Canjea un protector de racha ([streak.redeemFreeze]: −100 XP →
  /// +1, máx. 2) en UN solo `update`. Devuelve `true` si se canjeó,
  /// `false` si no se puede (menos de 100 XP o ya 2 protectores).
  /// El canje no toca racha ni días, así que no pasa por `addXP`.
  Future<bool> redeemFreeze() async {
    final next = streak.redeemFreeze(state);
    if (next == null) return false;
    await update(next);
    return true;
  }

  /// Adopta un estado fusionado con la nube (I-F2-04, port de
  /// `adoptMerged`, PWA `src/account.js:199-202`): `mergeStates` +
  /// regla por campo (F2-D-08) + `checkBadges`, en UN solo `update`.
  ///
  /// Único punto de entrada del progreso fusionado: NUNCA marca
  /// `dirty` (la adopción no es un cambio local pendiente de subir) y
  /// conserva el `mt` del resultado del merge (no inventa uno nuevo).
  /// Devuelve los ids de insignias recién desbloqueadas.
  Future<List<String>> adoptMerged(UserProgress merged, {int? nowMs}) async {
    _adoptingFromCloud = true;
    try {
      return await updateWithBadges(merged, nowMs: nowMs);
    } finally {
      _adoptingFromCloud = false;
    }
  }

  /// Adopta un estado de reemplazo de la nube (I-F2-04, modo `cloud`
  /// de `cloudFirstSync`, PWA `src/account.js:218` + `_adopt28FromCloud`):
  /// reemplaza lo local por el remoto (o por un estado nuevo si no hay
  /// remoto), con `checkBadges`, en UN solo `update`.
  ///
  /// Como [adoptMerged]: NUNCA marca `dirty`. En F2 no hay claves que
  /// borrar (sin sobre, F2-D-07): solo se reemplaza el progreso.
  /// Devuelve los ids de insignias recién desbloqueadas.
  Future<List<String>> adoptCloud(
    UserProgress replacement, {
    int? nowMs,
  }) async {
    _adoptingFromCloud = true;
    try {
      return await updateWithBadges(replacement, nowMs: nowMs);
    } finally {
      _adoptingFromCloud = false;
    }
  }

  /// Persiste el estado actual sin cambiarlo.
  Future<void> save() => _persist();

  /// Borra los datos locales de este dispositivo (wipe, F2-3).
  ///
  /// Port de `fbSignOut(wipe: true)` (PWA `src/account.js:280-282`):
  /// adopta un estado nuevo y borra las copias locales del progreso.
  /// Escribe el estado nuevo en el almacén estructurado (el blob +
  /// las tablas derivadas se reemplazan en una transacción: el progreso
  /// anterior desaparece) y borra las claves prefs que guardan copias
  /// del progreso (`tuki_flutter.v1`, su respaldo `backup-f2` y la
  /// cuarentena, si existe). NUNCA toca la nube.
  ///
  /// Sigue siendo el único punto de escritura: la página de cuenta lo
  /// llama solo después de un cierre de sesión exitoso. Escribe aunque
  /// [writesSuspended] esté activo (el wipe es la decisión del usuario
  /// de descartar lo local, no un guardado normal).
  Future<void> wipeLocal() async {
    emit(UserProgress.fresh());
    await _persist(force: true);
    final prefs = store;
    if (prefs != null) {
      for (final key in <String>[
        progressStorageKey,
        progressBackupKey,
        progressQuarantineKey,
      ]) {
        try {
          await prefs.remove(key);
        } catch (_) {
          // El borrado local fallido no rompe el cierre de sesión.
        }
      }
    }
  }

  Future<void> _persist({bool force = false}) async {
    if (writesSuspended && !force) return;
    final structured = structuredStore;
    if (structured != null) {
      try {
        final json = state.toJson();
        final rows = deriveRowsFromParsed(json);
        final rev = (await structured.readRevision() ?? 0) + 1;
        await structured.writeProgressInTransaction(
          blob: jsonEncode(json),
          deck: rows.deck,
          done: rows.done,
          days: rows.days,
          rev: rev,
          updatedAt: DateTime.now().millisecondsSinceEpoch,
        );
      } catch (_) {
        // Guardado local fallido: el estado en memoria sigue válido
        // (la PWA hace lo mismo: `save()` traga el error).
      }
      return;
    }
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
