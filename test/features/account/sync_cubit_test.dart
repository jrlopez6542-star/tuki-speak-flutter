// Tests del SyncCubit (F2-T31b, F2-T36, F2-T54, sync manual,
// primer sync con diálogo). Con [FakeSyncRepository] y
// [FakeAuthRepository]: nunca Firebase real ni red.
//
// El observador de ciclo de vida (`paused` programa un ciclo,
// `detached` no se usa) se prueba vía [SyncCubit.handleAppPaused];
// el observador en sí solo reenvía `paused` (5 líneas, ver
// `sync_cubit.dart`).

import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tukispeak/core/auth/auth_repository.dart';
import 'package:tukispeak/core/sync/sync_repository.dart';
import 'package:tukispeak/features/account/presentation/auth_cubit.dart';
import 'package:tukispeak/features/account/presentation/sync_cubit.dart';
import 'package:tukispeak/features/progress/presentation/progress_cubit.dart';
import 'package:tukispeak/l10n/es_419.dart';

import '../../core/sync/fakes.dart';
import '../../test_helpers.dart';

const _user = AppUser(
  uid: 'uid-1',
  email: 'ana@example.com',
  displayName: 'Ana',
  emailVerified: true,
  providerId: 'password',
);

({
  AuthCubit auth,
  ProgressCubit progress,
  FakeSyncRepository repo,
  SyncCubit sync,
})
_makeSyncCubit({
  Stream<List<ConnectivityResult>>? connectivityChanges,
  Duration signOutTimeout = const Duration(seconds: 5),
}) {
  final authRepo = FakeAuthRepository();
  final auth = AuthCubit(repository: authRepo);
  final progress = ProgressCubit();
  final repo = FakeSyncRepository();
  final sync = SyncCubit(
    repository: repo,
    authCubit: auth,
    progressCubit: progress,
    connectivityChanges:
        connectivityChanges ?? const Stream<List<ConnectivityResult>>.empty(),
    signOutTimeout: signOutTimeout,
  );
  return (auth: auth, progress: progress, repo: repo, sync: sync);
}

void main() {
  group('F2-T36 sync sin sesión', () {
    testWidgets('sin sesión: estado «sin sesión», cero llamadas', (
      tester,
    ) async {
      final c = _makeSyncCubit();
      addTearDown(c.sync.close);
      addTearDown(c.auth.close);
      await tester.pumpWidget(const SizedBox());
      expect(c.sync.state, isA<SyncNoSession>());
      // Ni manual ni dirty llegan a la nube sin sesión.
      await c.sync.syncNow();
      c.sync.markDirty();
      expect(c.repo.calls.where((call) => call.startsWith('cloud')), isEmpty);
      expect(c.sync.state, isA<SyncNoSession>());
    });

    testWidgets('al cerrar sesión: detach + «sin sesión»', (tester) async {
      final authRepo = FakeAuthRepository();
      final auth = AuthCubit(repository: authRepo);
      final progress = ProgressCubit();
      final repo = FakeSyncRepository();
      final sync = SyncCubit(
        repository: repo,
        authCubit: auth,
        progressCubit: progress,
        connectivityChanges: const Stream<List<ConnectivityResult>>.empty(),
      );
      addTearDown(sync.close);
      addTearDown(auth.close);
      await tester.pumpWidget(const SizedBox());
      authRepo.signInAs(_user);
      await tester.pumpAndSettle();
      expect(repo.calls, contains('attachSession'));
      authRepo.signOutAs();
      await tester.pumpAndSettle();
      expect(repo.calls, contains('detachSession'));
      expect(sync.state, isA<SyncNoSession>());
    });
  });

  group('primer sync al entrar la sesión', () {
    testWidgets('login → cloudFirstSync → al día con mensaje', (tester) async {
      final authRepo = FakeAuthRepository();
      final auth = AuthCubit(repository: authRepo);
      final progress = ProgressCubit();
      final repo = FakeSyncRepository();
      final sync = SyncCubit(
        repository: repo,
        authCubit: auth,
        progressCubit: progress,
        connectivityChanges: const Stream<List<ConnectivityResult>>.empty(),
      );
      addTearDown(sync.close);
      addTearDown(auth.close);
      await tester.pumpWidget(const SizedBox());
      authRepo.signInAs(_user);
      await tester.pumpAndSettle();
      expect(repo.calls, contains('cloudFirstSync'));
      expect(sync.state, isA<SyncUpToDate>());
      expect(sync.lastMessage, 'Tu progreso se subió a la nube');
    });

    testWidgets('otra cuenta: el diálogo decide (cloud)', (tester) async {
      final authRepo = FakeAuthRepository();
      final auth = AuthCubit(repository: authRepo);
      final progress = ProgressCubit();
      final repo = FakeSyncRepository()..simulateOtherOwner = true;
      final sync = SyncCubit(
        repository: repo,
        authCubit: auth,
        progressCubit: progress,
        connectivityChanges: const Stream<List<ConnectivityResult>>.empty(),
      );
      // Sin `expect` dentro del callback: corre DURANTE `pumpAndSettle`
      // y flutter_test prohíbe llamar a `expect` (guardado) mientras
      // otra API guardada no terminó. Se capturan los valores y se
      // afirman después del pump.
      String? askedEmail;
      bool? askedHasRemote;
      sync.onOtherOwner = ({required ownerEmail, required hasRemote}) async {
        askedEmail = ownerEmail;
        askedHasRemote = hasRemote;
        return FirstSyncChoice.cloud;
      };
      addTearDown(sync.close);
      addTearDown(auth.close);
      await tester.pumpWidget(const SizedBox());
      authRepo.signInAs(_user);
      await tester.pumpAndSettle();
      expect(askedEmail, 'otra@example.com');
      expect(askedHasRemote, isTrue);
      expect(repo.askedChoice, FirstSyncChoice.cloud);
      expect(sync.state, isA<SyncUpToDate>());
    });

    testWidgets('otra cuenta + Cancelar: cierra sesión sin tocar local', (
      tester,
    ) async {
      final authRepo = FakeAuthRepository();
      final auth = AuthCubit(repository: authRepo);
      final progress = ProgressCubit();
      final repo = FakeSyncRepository()..simulateOtherOwner = true;
      final sync = SyncCubit(
        repository: repo,
        authCubit: auth,
        progressCubit: progress,
        connectivityChanges: const Stream<List<ConnectivityResult>>.empty(),
      );
      sync.onOtherOwner = ({required ownerEmail, required hasRemote}) async =>
          FirstSyncChoice.cancel;
      addTearDown(sync.close);
      addTearDown(auth.close);
      await tester.pumpWidget(const SizedBox());
      authRepo.signInAs(_user);
      await tester.pumpAndSettle();
      expect(authRepo.calls, contains('signOut'));
      expect(sync.state, isA<SyncNoSession>());
    });
  });

  group('sync manual «Sincronizar ahora»', () {
    testWidgets('éxito con escrituras: «Sincronizado» + al día', (
      tester,
    ) async {
      final c = _makeSyncCubit();
      addTearDown(c.sync.close);
      addTearDown(c.auth.close);
      await tester.pumpWidget(const SizedBox());
      c.repo.cloudSyncOutcome = const CloudSyncOutcome(
        writes: 2,
        pulled: false,
        message: 'Sincronizado',
      );
      // Sesión simulada: attach directo en el falso.
      await c.repo.attachSession(uid: _user.uid, email: _user.email);
      await c.sync.syncNow();
      expect(c.sync.state, isA<SyncUpToDate>());
      expect(c.sync.lastMessage, 'Sincronizado');
    });

    testWidgets('sin cambios: «Todo al día»', (tester) async {
      final c = _makeSyncCubit();
      addTearDown(c.sync.close);
      addTearDown(c.auth.close);
      await tester.pumpWidget(const SizedBox());
      c.repo.cloudSyncOutcome = const CloudSyncOutcome(
        writes: 0,
        pulled: false,
        message: 'Todo al día',
      );
      await c.repo.attachSession(uid: _user.uid, email: _user.email);
      await c.sync.syncNow();
      expect(c.sync.lastMessage, 'Todo al día');
    });

    testWidgets('fallo: error es-419 con dirty', (tester) async {
      final c = _makeSyncCubit();
      addTearDown(c.sync.close);
      addTearDown(c.auth.close);
      await tester.pumpWidget(const SizedBox());
      c.repo.cloudSyncOutcome = const CloudSyncOutcome(
        writes: 0,
        pulled: false,
        error: SyncFailure.permanent(
          'La nube rechazó el acceso (reglas de seguridad).',
        ),
      );
      c.repo.dirty = true;
      await c.repo.attachSession(uid: _user.uid, email: _user.email);
      await c.sync.syncNow();
      final state = c.sync.state;
      expect(state, isA<SyncError>());
      expect(
        (state as SyncError).message,
        'La nube rechazó el acceso (reglas de seguridad).',
      );
      expect(state.dirty, isTrue);
    });

    testWidgets('sin conexión: estado offline', (tester) async {
      final c = _makeSyncCubit();
      addTearDown(c.sync.close);
      addTearDown(c.auth.close);
      await tester.pumpWidget(const SizedBox());
      c.repo.cloudSyncOutcome = const CloudSyncOutcome(
        writes: 0,
        pulled: false,
        offline: true,
      );
      c.repo.lastError = Es419.syncOffline;
      await c.repo.attachSession(uid: _user.uid, email: _user.email);
      await c.sync.syncNow();
      expect(c.sync.state, isA<SyncOffline>());
    });
  });

  group('F2-T31b sync al ocultar la app', () {
    testWidgets('paused con dirty y >10 s: programa un ciclo', (tester) async {
      final c = _makeSyncCubit();
      addTearDown(c.sync.close);
      addTearDown(c.auth.close);
      await tester.pumpWidget(const SizedBox());
      await c.repo.attachSession(uid: _user.uid, email: _user.email);
      c.repo.dirty = true;
      c.repo.lastSyncAt = DateTime.now().subtract(const Duration(seconds: 30));
      c.sync.handleAppPaused();
      expect(c.repo.scheduleCycleCalls, 1);
    });

    testWidgets('paused con última sync reciente (<10 s): no programa', (
      tester,
    ) async {
      final c = _makeSyncCubit();
      addTearDown(c.sync.close);
      addTearDown(c.auth.close);
      await tester.pumpWidget(const SizedBox());
      await c.repo.attachSession(uid: _user.uid, email: _user.email);
      c.repo.dirty = true;
      c.repo.lastSyncAt = DateTime.now();
      c.sync.handleAppPaused();
      expect(c.repo.scheduleCycleCalls, 0);
    });

    testWidgets('paused sin dirty o sin sesión: no programa', (tester) async {
      final c = _makeSyncCubit();
      addTearDown(c.sync.close);
      addTearDown(c.auth.close);
      await tester.pumpWidget(const SizedBox());
      await c.repo.attachSession(uid: _user.uid, email: _user.email);
      c.repo.dirty = false;
      c.sync.handleAppPaused();
      expect(c.repo.scheduleCycleCalls, 0);
    });
  });

  group('F2-T54 cierre de sesión con dirty', () {
    testWidgets('sync rápido: dirty limpio antes de cerrar', (tester) async {
      final c = _makeSyncCubit();
      addTearDown(c.sync.close);
      addTearDown(c.auth.close);
      await tester.pumpWidget(const SizedBox());
      await c.repo.attachSession(uid: _user.uid, email: _user.email);
      c.repo.dirty = true;
      final stopwatch = Stopwatch()..start();
      await c.sync.syncBeforeSignOut();
      stopwatch.stop();
      expect(stopwatch.elapsed, lessThan(const Duration(seconds: 2)));
      expect(c.repo.dirty, isFalse);
    });

    testWidgets('sync que no termina: expira a los 5 s y dirty sobrevive', (
      tester,
    ) async {
      final c = _makeSyncCubit(
        signOutTimeout: const Duration(milliseconds: 50),
      );
      addTearDown(c.sync.close);
      addTearDown(c.auth.close);
      await tester.pumpWidget(const SizedBox());
      await c.repo.attachSession(uid: _user.uid, email: _user.email);
      c.repo.dirty = true;
      c.repo.cloudSyncHangs = true;
      final stopwatch = Stopwatch()..start();
      // El temporizador es de la zona FakeAsync: hay que avanzar el
      // reloj falso para que dispare (50 ms en test; 5 s en prod).
      final future = c.sync.syncBeforeSignOut();
      await tester.pump(const Duration(milliseconds: 100));
      await future;
      stopwatch.stop();
      expect(stopwatch.elapsed, lessThan(const Duration(seconds: 2)));
      expect(c.repo.dirty, isTrue);
      expect(c.repo.calls, contains('cloudSync:signout'));
      // Liberar el sync colgado: sin esto el framework esperaría el
      // futuro pendiente hasta el timeout del test (10 min).
      c.repo.releaseHungSync();
      await tester.pump();
    });

    testWidgets('sin dirty: no intenta nada', (tester) async {
      final c = _makeSyncCubit();
      addTearDown(c.sync.close);
      addTearDown(c.auth.close);
      await tester.pumpWidget(const SizedBox());
      await c.repo.attachSession(uid: _user.uid, email: _user.email);
      c.repo.dirty = false;
      await c.sync.syncBeforeSignOut();
      expect(c.repo.calls, isNot(contains('cloudSync:signout')));
    });
  });

  group('recuperación de red', () {
    testWidgets('al volver la red con dirty: programa un ciclo', (
      tester,
    ) async {
      final controller = StreamController<List<ConnectivityResult>>.broadcast();
      addTearDown(controller.close);
      final authRepo = FakeAuthRepository();
      final auth = AuthCubit(repository: authRepo);
      final progress = ProgressCubit();
      final repo = FakeSyncRepository();
      final sync = SyncCubit(
        repository: repo,
        authCubit: auth,
        progressCubit: progress,
        connectivityChanges: controller.stream,
      );
      addTearDown(sync.close);
      addTearDown(auth.close);
      await tester.pumpWidget(const SizedBox());
      await repo.attachSession(uid: _user.uid, email: _user.email);
      repo.dirty = true;
      controller.add([ConnectivityResult.wifi]);
      await tester.pump();
      expect(repo.scheduleCycleCalls, 1);
    });
  });
}
