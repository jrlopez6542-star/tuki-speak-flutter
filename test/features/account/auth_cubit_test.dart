// Tests de [AuthCubit] con [FakeAuthRepository] (F2-3,
// ACCEPTANCE-001 §3.3: F2-T27/T28/T29 a nivel Cubit).
//
// Estados sellados, mensajes es-419 y sin reintento: cada fallo llama
// UNA sola vez al repositorio.

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tukispeak/core/auth/auth_repository.dart';
import 'package:tukispeak/features/account/presentation/auth_cubit.dart';

import '../../test_helpers.dart';

const _passwordUser = AppUser(
  uid: 'fake-ana@example.com',
  email: 'ana@example.com',
  displayName: null,
  emailVerified: false,
  providerId: 'password',
);

const _verifiedUser = AppUser(
  uid: 'fake-ana@example.com',
  email: 'ana@example.com',
  displayName: 'Ana',
  emailVerified: true,
  providerId: 'password',
);

const _googleUser = AppUser(
  uid: 'fake-google-1',
  email: 'google@example.com',
  displayName: 'Google User',
  emailVerified: true,
  providerId: 'google.com',
);

void main() {
  group('F2-T27 AuthCubit (correo)', () {
    blocTest<AuthCubit, AuthState>(
      'registro con correo: cargando -> con sesión',
      build: () => AuthCubit(repository: FakeAuthRepository()),
      act: (cubit) => cubit.signUpWithEmail('ana@example.com', 'secreta123'),
      expect: () => <AuthState>[
        const AuthLoading(),
        const AuthAuthenticated(_passwordUser),
      ],
    );

    blocTest<AuthCubit, AuthState>(
      'login con correo: cargando -> con sesión',
      build: () => AuthCubit(repository: FakeAuthRepository()),
      act: (cubit) => cubit.signInWithEmail('ana@example.com', 'secreta123'),
      expect: () => <AuthState>[
        const AuthLoading(),
        const AuthAuthenticated(_passwordUser),
      ],
    );

    blocTest<AuthCubit, AuthState>(
      'cerrar sesión desde con sesión: sin sesión',
      build: () => AuthCubit(repository: FakeAuthRepository()),
      seed: () => const AuthAuthenticated(_passwordUser),
      act: (cubit) => cubit.signOut(),
      expect: () => const <AuthState>[AuthUnauthenticated()],
    );

    blocTest<AuthCubit, AuthState>(
      'reset de contraseña en éxito no cambia el estado',
      build: () => AuthCubit(repository: FakeAuthRepository()),
      act: (cubit) async {
        final ok = await cubit.sendPasswordReset('ana@example.com');
        expect(ok, isTrue);
      },
      expect: () => const <AuthState>[],
    );
  });

  group('F2-T28 AuthCubit (Google)', () {
    blocTest<AuthCubit, AuthState>(
      'login Google: cargando -> con sesión verificada',
      build: () => AuthCubit(repository: FakeAuthRepository()),
      act: (cubit) => cubit.signInWithGoogle(),
      expect: () => <AuthState>[
        const AuthLoading(),
        const AuthAuthenticated(_googleUser),
      ],
    );

    // Los tests de stream usan un repositorio declarado fuera del
    // blocTest (el `build` es un closure y no expone la instancia).
    final streamRepository = FakeAuthRepository();
    blocTest<AuthCubit, AuthState>(
      'authStateChanges emite el usuario: con sesión',
      build: () => AuthCubit(repository: streamRepository),
      act: (_) => streamRepository.signInAs(_googleUser),
      wait: const Duration(milliseconds: 50),
      expect: () => const <AuthState>[AuthAuthenticated(_googleUser)],
    );

    final streamRepository2 = FakeAuthRepository();
    blocTest<AuthCubit, AuthState>(
      'authStateChanges emite null: sin sesión',
      build: () => AuthCubit(repository: streamRepository2),
      seed: () => const AuthAuthenticated(_googleUser),
      act: (_) => streamRepository2.signOutAs(),
      wait: const Duration(milliseconds: 50),
      expect: () => const <AuthState>[AuthUnauthenticated()],
    );
  });

  group('F2-T29 AuthCubit: errores y estados', () {
    final notFoundRepository = FakeAuthRepository()
      ..errorToThrow = const AuthException('auth/user-not-found');
    blocTest<AuthCubit, AuthState>(
      'cuenta inexistente: cargando -> error es-419, sin reintento',
      build: () => AuthCubit(repository: notFoundRepository),
      act: (cubit) => cubit.signInWithEmail('nadie@example.com', 'secreta123'),
      expect: () => const <AuthState>[
        AuthLoading(),
        AuthError('No hay ninguna cuenta con ese correo. ¿Quieres crearla?'),
      ],
      verify: (_) => expect(
        notFoundRepository.calls.where((c) => c == 'signInWithEmail').length,
        1,
      ),
    );

    blocTest<AuthCubit, AuthState>(
      'contraseña débil: error es-419',
      build: () => AuthCubit(repository: FakeAuthRepository()),
      act: (cubit) => cubit.signUpWithEmail('ana@example.com', 'corta'),
      expect: () => const <AuthState>[
        AuthLoading(),
        AuthError(
          'La contraseña es muy débil: usa al menos 6 caracteres (mejor '
          '10 o más).',
        ),
      ],
    );

    blocTest<AuthCubit, AuthState>(
      'red caída: error es-419 de red, sin crash',
      build: () => AuthCubit(
        repository: FakeAuthRepository()
          ..errorToThrow = const AuthException('auth/network-request-failed'),
      ),
      act: (cubit) => cubit.signInWithEmail('ana@example.com', 'secreta123'),
      expect: () => const <AuthState>[
        AuthLoading(),
        AuthError(
          'Sin conexión a internet. Revisa tu red e inténtalo otra vez.',
        ),
      ],
    );

    blocTest<AuthCubit, AuthState>(
      'cuenta deshabilitada: error es-419',
      build: () => AuthCubit(
        repository: FakeAuthRepository()
          ..errorToThrow = const AuthException('auth/user-disabled'),
      ),
      act: (cubit) => cubit.signInWithEmail('ana@example.com', 'secreta123'),
      expect: () => const <AuthState>[
        AuthLoading(),
        AuthError('Esta cuenta está desactivada.'),
      ],
    );

    blocTest<AuthCubit, AuthState>(
      'reset con error: estado error, devuelve false',
      build: () => AuthCubit(
        repository: FakeAuthRepository()
          ..errorToThrow = const AuthException('auth/user-not-found'),
      ),
      act: (cubit) async {
        final ok = await cubit.sendPasswordReset('nadie@example.com');
        expect(ok, isFalse);
      },
      expect: () => const <AuthState>[
        AuthError('No hay ninguna cuenta con ese correo. ¿Quieres crearla?'),
      ],
    );

    blocTest<AuthCubit, AuthState>(
      'reload actualiza la verificación: sin verificar -> verificado',
      build: () =>
          AuthCubit(repository: FakeAuthRepository(initialUser: _verifiedUser)),
      seed: () => const AuthAuthenticated(_passwordUser),
      act: (cubit) async {
        final ok = await cubit.reloadUser();
        expect(ok, isTrue);
      },
      expect: () => const <AuthState>[AuthAuthenticated(_verifiedUser)],
    );

    blocTest<AuthCubit, AuthState>(
      'cerrar sesión con error conserva la sesión en el estado',
      build: () => AuthCubit(
        repository: FakeAuthRepository()
          ..errorToThrow = const AuthException('auth/network-request-failed'),
      ),
      seed: () => const AuthAuthenticated(_passwordUser),
      act: (cubit) async {
        final ok = await cubit.signOut();
        expect(ok, isFalse);
      },
      expect: () => const <AuthState>[
        AuthError(
          'Sin conexión a internet. Revisa tu red e inténtalo otra vez.',
          user: _passwordUser,
        ),
      ],
    );
  });
}
