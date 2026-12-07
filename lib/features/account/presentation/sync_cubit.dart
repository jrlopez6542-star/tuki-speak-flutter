// Cubit de sincronización (F2-4, I-F2-04, D-01: Cubit para estados
// simples).
//
// Estados sellados: sin sesión / sincronizando / al día / sucio / sin
// conexión / error con mensaje es-419. `dirty` no es un estado
// excluyente del todo: vive como estado propio [SyncDirty] (hay
// cambios pendientes) y como flag en [SyncSyncing]/[SyncOffline]/
// [SyncError].
//
// El Cubit escucha al [AuthCubit]: sin sesión emite [SyncNoSession]
// y NO hace lecturas ni escrituras en Firestore (F2-T36); al entrar
// una sesión corre `cloudFirstSync` (con el diálogo de otra cuenta si
// toca). Escucha la conectividad: al volver la red con `dirty`,
// programa un ciclo (debounce/mínimo, nunca inmediato, F2-T37).
// Observa el ciclo de vida: `paused` con `dirty` y >10 s desde la
// última sync programa un ciclo (F2-T31b); `detached` NO se usa.
//
// El cierre de sesión con `dirty` (F2-T54) lo coordina la página:
// llama a [syncBeforeSignOut] (un solo intento con timeout de 5 s)
// ANTES de `AuthCubit.signOut()`; si expira, el cierre procede y
// `dirty` sobrevive hasta el próximo login (`cloudFirstSync`).
//
// El diálogo «Otra cuenta en este dispositivo» (port de `askOtherOwner`)
// lo muestra la página: fija [onOtherOwner] con el `showDialog` de 3
// botones (Combinar / Usar solo mi cuenta / Cancelar). Sin callback,
// la elección segura por defecto es Combinar (nunca `cloud` ni
// cancelación silenciosa).

import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';
import 'package:tukispeak/core/auth/auth_repository.dart';
import 'package:tukispeak/core/sync/sync_firestore.dart'
    show syncHiddenMinSinceLast;
import 'package:tukispeak/core/sync/sync_repository.dart';
import 'package:tukispeak/features/account/presentation/auth_cubit.dart';
import 'package:tukispeak/features/progress/presentation/progress_cubit.dart';
import 'package:tukispeak/l10n/es_419.dart';

/// Estado de sync (sellado).
sealed class SyncState {
  const SyncState();
}

/// Sin sesión: cero lecturas/escrituras en Firestore (F2-T36).
final class SyncNoSession extends SyncState {
  const SyncNoSession();

  @override
  bool operator ==(Object other) => other is SyncNoSession;

  @override
  int get hashCode => 0;
}

/// Al día (sin cambios pendientes).
final class SyncUpToDate extends SyncState {
  const SyncUpToDate({this.lastSyncAt});

  final DateTime? lastSyncAt;

  @override
  bool operator ==(Object other) =>
      other is SyncUpToDate && other.lastSyncAt == lastSyncAt;

  @override
  int get hashCode => lastSyncAt.hashCode;
}

/// Sucio: hay cambios locales pendientes de subir.
final class SyncDirty extends SyncState {
  const SyncDirty({this.lastSyncAt});

  final DateTime? lastSyncAt;

  @override
  bool operator ==(Object other) =>
      other is SyncDirty && other.lastSyncAt == lastSyncAt;

  @override
  int get hashCode => lastSyncAt.hashCode;
}

/// Sincronizando (guard de un solo vuelo).
final class SyncSyncing extends SyncState {
  const SyncSyncing({this.dirty = false});

  final bool dirty;

  @override
  bool operator ==(Object other) =>
      other is SyncSyncing && other.dirty == dirty;

  @override
  int get hashCode => dirty.hashCode;
}

/// Sin conexión (el sync queda pendiente; la app sigue funcionando).
final class SyncOffline extends SyncState {
  const SyncOffline({required this.message, this.dirty = false});

  final String message;
  final bool dirty;

  @override
  bool operator ==(Object other) =>
      other is SyncOffline && other.message == message && other.dirty == dirty;

  @override
  int get hashCode => Object.hash(message, dirty);
}

/// Error de sync con mensaje es-419 (el `dirty` sobrevive: el reintento
/// llega por acción manual o por el próximo cambio).
final class SyncError extends SyncState {
  const SyncError({required this.message, this.dirty = false});

  final String message;
  final bool dirty;

  @override
  bool operator ==(Object other) =>
      other is SyncError && other.message == message && other.dirty == dirty;

  @override
  int get hashCode => Object.hash(message, dirty);
}

/// Sincronización en la nube: escucha sesión, conectividad y ciclo de
/// vida; expone «Sincronizar ahora» y el enganche de cierre (F2-T54).
class SyncCubit extends Cubit<SyncState> {
  SyncCubit({
    required this.repository,
    required this.authCubit,
    required this.progressCubit,
    Stream<List<ConnectivityResult>>? connectivityChanges,
    this._signOutTimeout = const Duration(seconds: 5),
  }) : _connectivityChanges =
           connectivityChanges ?? Connectivity().onConnectivityChanged,
       super(const SyncNoSession()) {
    repository.bindLocal(
      readLocal: () => progressCubit.state,
      adoptMerged: progressCubit.adoptMerged,
      adoptCloud: progressCubit.adoptCloud,
    );
    // Cada mutación local marca `dirty` (salvo la adopción de la nube,
    // que nunca lo marca: ver ProgressCubit.adoptMerged).
    progressCubit.onLocalChange = markDirty;
    _authSubscription = authCubit.stream.listen(_onAuthState);
    _connectivitySubscription = _connectivityChanges.listen(_onConnectivity);
    _lifecycleObserver = _SyncLifecycleObserver(this);
    WidgetsBinding.instance.addObserver(_lifecycleObserver);
    // Si el Cubit nace con sesión ya iniciada (reapertura de la app),
    // el `authStateChanges` de Firebase emite al usuario y
    // [_onAuthState] dispara el primer sync.
  }

  final SyncRepository repository;
  final AuthCubit authCubit;
  final ProgressCubit progressCubit;

  /// Diálogo «Otra cuenta en este dispositivo» (lo fija la página con
  /// su `showDialog` de 3 botones). Sin callback, Combinar.
  Future<FirstSyncChoice> Function({
    required String ownerEmail,
    required bool hasRemote,
  })?
  onOtherOwner;

  /// Último mensaje de resultado es-419 («Progreso de la nube
  /// combinado…», «Sincronizado», …). La página lo lee al reconstruir
  /// tras un cambio de estado; `null` si no hay nada que mostrar.
  String? lastMessage;

  final Stream<List<ConnectivityResult>> _connectivityChanges;
  final Duration _signOutTimeout;
  late final StreamSubscription<AuthState> _authSubscription;
  late final StreamSubscription<List<ConnectivityResult>>
  _connectivitySubscription;
  late final _SyncLifecycleObserver _lifecycleObserver;

  /// Marca `dirty` en el repositorio y emite [SyncDirty] (salvo que
  /// esté sincronizando o sin sesión, donde el estado ya lo refleja).
  void markDirty() {
    repository.markDirty();
    final current = state;
    if (current is SyncSyncing || current is SyncNoSession) return;
    emit(SyncDirty(lastSyncAt: repository.lastSyncAt));
  }

  /// Acción manual «Sincronizar ahora» (inmediata: solo el guard de
  /// un solo vuelo, sin debounce ni mínimo).
  Future<void> syncNow() async {
    if (repository.uid == null) return;
    if (repository.busy) return;
    lastMessage = null;
    emit(SyncSyncing(dirty: repository.dirty));
    final outcome = await repository.cloudSync(reason: 'manual');
    if (outcome.offline) {
      emit(
        SyncOffline(
          message: repository.lastError ?? Es419.syncOffline,
          dirty: repository.dirty,
        ),
      );
      return;
    }
    if (outcome.error != null) {
      emit(SyncError(message: outcome.error!.message, dirty: repository.dirty));
      return;
    }
    lastMessage = outcome.message;
    _emitUpToDateOrDirty();
  }

  /// App oculta con `dirty` y >10 s desde la última sync (F2-T31b):
  /// PROGRAMA un ciclo (debounce/mínimo), no sincroniza directo.
  void handleAppPaused() {
    if (repository.uid == null || !repository.dirty) return;
    final last = repository.lastSyncAt;
    if (last != null &&
        DateTime.now().difference(last) <= syncHiddenMinSinceLast) {
      return;
    }
    repository.scheduleCycle();
  }

  /// Cierre de sesión con `dirty` (F2-T54): UN solo intento de sync
  /// con timeout de 5 s (carrera única). Si expira o falla, el cierre
  /// procede igual y `dirty` sobrevive hasta el próximo login.
  /// La página llama a esto ANTES de `AuthCubit.signOut()`.
  ///
  /// El timeout es un [Timer] explícito (no `Future.any` con
  /// `Future.delayed`): al terminar el sync primero, el temporizador
  /// se cancela, así no queda ningún temporizador pendiente tras el
  /// intento. El sync colgado se deja correr en segundo plano sin
  /// esperarlo (su resultado ya no importa para el cierre).
  Future<void> syncBeforeSignOut() async {
    if (repository.uid == null || !repository.dirty) return;
    emit(const SyncSyncing(dirty: true));
    final done = Completer<void>();
    final timer = Timer(_signOutTimeout, () {
      if (!done.isCompleted) done.complete();
    });
    unawaited(
      repository
          .cloudSync(reason: 'signout')
          .then((_) {
            if (!done.isCompleted) done.complete();
          })
          .catchError((_) {
            // El intento falló: el cierre procede y `dirty` sobrevive.
            if (!done.isCompleted) done.complete();
          }),
    );
    try {
      await done.future;
    } finally {
      timer.cancel();
    }
  }

  void _onAuthState(AuthState authState) {
    if (authState is AuthAuthenticated) {
      unawaited(_startSession(authState.user));
    } else if (authState is AuthUnauthenticated) {
      repository.detachSession();
      lastMessage = null;
      emit(const SyncNoSession());
    }
    // AuthLoading / AuthError: no cambia el estado de sync.
  }

  Future<void> _startSession(AppUser user) async {
    await repository.attachSession(uid: user.uid, email: user.email);
    lastMessage = null;
    emit(const SyncSyncing());
    final outcome = await repository.cloudFirstSync(
      askOtherOwner: ({required ownerEmail, required hasRemote}) async {
        final ask = onOtherOwner;
        if (ask == null) return FirstSyncChoice.merge;
        return ask(ownerEmail: ownerEmail, hasRemote: hasRemote);
      },
    );
    if (outcome.cancelled) {
      // «Cancelar y cerrar sesión»: sin tocar lo local.
      await authCubit.signOut();
      emit(const SyncNoSession());
      return;
    }
    if (outcome.skipped) {
      _emitUpToDateOrDirty();
      return;
    }
    if (outcome.error != null) {
      emit(SyncError(message: outcome.error!.message, dirty: repository.dirty));
      return;
    }
    lastMessage = outcome.message.isEmpty ? null : outcome.message;
    _emitUpToDateOrDirty();
  }

  void _onConnectivity(List<ConnectivityResult> results) {
    if (results.contains(ConnectivityResult.none)) return;
    // Recuperación de red: programa UN ciclo (F2-T37), no inmediato.
    if (repository.uid == null || !repository.dirty) return;
    repository.scheduleCycle();
    if (state is SyncOffline) {
      emit(SyncDirty(lastSyncAt: repository.lastSyncAt));
    }
  }

  void _emitUpToDateOrDirty() {
    if (repository.uid == null) {
      emit(const SyncNoSession());
      return;
    }
    if (repository.dirty) {
      emit(SyncDirty(lastSyncAt: repository.lastSyncAt));
    } else {
      emit(SyncUpToDate(lastSyncAt: repository.lastSyncAt));
    }
  }

  @override
  Future<void> close() async {
    await _authSubscription.cancel();
    await _connectivitySubscription.cancel();
    WidgetsBinding.instance.removeObserver(_lifecycleObserver);
    await super.close();
  }
}

/// Observador de ciclo de vida: solo `paused` programa un ciclo
/// (F2-T31b). `detached` NO se usa.
class _SyncLifecycleObserver extends WidgetsBindingObserver {
  _SyncLifecycleObserver(this.cubit);

  final SyncCubit cubit;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      cubit.handleAppPaused();
    }
  }
}
