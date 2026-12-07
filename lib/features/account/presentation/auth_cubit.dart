// Cubit de sesión (F2-3, D-01: Cubit para estados simples).
//
// Estados sellados: sin sesión / cargando / con sesión / error con
// mensaje es-419 (mapeado con `AUTH_ERR` de la PWA). El Cubit escucha
// `authStateChanges()` del repositorio: la sesión persistente al
// reabrir la app llega por ese stream.
//
// Punto de enganche para I-F2-04 (SyncCubit, F2-T43): tras un login
// exitoso, `cloudFirstSync` corre en el [SyncCubit] (que escucha este
// stream) y muestra el diálogo de otra cuenta (Combinar / Usar solo mi
// cuenta / Cancelar) — este Cubit NO construye ese diálogo. Tampoco
// reintenta nada automáticamente (F2-D-11): un fallo de Auth se
// muestra y se queda en [AuthError] hasta la próxima acción del usuario.
// Punto de enganche para F2-T54 (I-F2-04, cableado): al cerrar sesión
// con `dirty` pendiente, la página llama a
// `SyncCubit.syncBeforeSignOut()` (un intento con timeout de 5 s)
// ANTES de `signOut()` aquí.

import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:tukispeak/core/auth/auth_errors.dart';
import 'package:tukispeak/core/auth/auth_repository.dart';

/// Estado de sesión (sellado).
sealed class AuthState {
  const AuthState();
}

/// Sin sesión.
final class AuthUnauthenticated extends AuthState {
  const AuthUnauthenticated();

  @override
  bool operator ==(Object other) => other is AuthUnauthenticated;

  @override
  int get hashCode => 0;
}

/// Operación de Auth en curso.
final class AuthLoading extends AuthState {
  const AuthLoading();

  @override
  bool operator ==(Object other) => other is AuthLoading;

  @override
  int get hashCode => 1;
}

/// Con sesión.
final class AuthAuthenticated extends AuthState {
  const AuthAuthenticated(this.user);

  final AppUser user;

  @override
  bool operator ==(Object other) =>
      other is AuthAuthenticated && other.user == user;

  @override
  int get hashCode => user.hashCode;
}

/// Error de Auth con mensaje es-419 para la UI.
///
/// [user] conserva la sesión si el error ocurrió con sesión iniciada
/// (p. ej. falló el envío de verificación); `null` si no había sesión.
final class AuthError extends AuthState {
  const AuthError(this.message, {this.user});

  final String message;
  final AppUser? user;

  @override
  bool operator ==(Object other) =>
      other is AuthError && other.message == message && other.user == user;

  @override
  int get hashCode => Object.hash(message, user);
}

/// Sesión Firebase: correo/contraseña + Google.
///
/// Cada acción devuelve `true` si completó y `false` si falló (en ese
/// caso el estado es [AuthError] con el mensaje es-419). Los
/// logins emiten [AuthLoading] → [AuthAuthenticated]/[AuthError];
/// `sendPasswordReset` / `sendEmailVerification` no cambian de estado
/// en éxito (la página muestra el aviso) y emiten [AuthError] si
/// fallan.
class AuthCubit extends Cubit<AuthState> {
  AuthCubit({required this.repository}) : super(const AuthUnauthenticated()) {
    _subscription = repository.authStateChanges().listen((user) {
      emit(
        user == null ? const AuthUnauthenticated() : AuthAuthenticated(user),
      );
    });
  }

  final AuthRepository repository;
  late final StreamSubscription<AppUser?> _subscription;

  /// Usuario actual según el estado, o `null` sin sesión.
  AppUser? get currentUser {
    final state = this.state;
    if (state is AuthAuthenticated) return state.user;
    if (state is AuthError) return state.user;
    return null;
  }

  /// Crea una cuenta con correo/contraseña.
  Future<bool> signUpWithEmail(String email, String password) async {
    emit(const AuthLoading());
    try {
      final user = await repository.signUpWithEmail(
        email: email,
        password: password,
      );
      emit(AuthAuthenticated(user));
      return true;
    } catch (e) {
      emit(AuthError(authErrorMessage(e)));
      return false;
    }
  }

  /// Entra con correo/contraseña.
  Future<bool> signInWithEmail(String email, String password) async {
    emit(const AuthLoading());
    try {
      final user = await repository.signInWithEmail(
        email: email,
        password: password,
      );
      emit(AuthAuthenticated(user));
      return true;
    } catch (e) {
      emit(AuthError(authErrorMessage(e)));
      return false;
    }
  }

  /// Entra con Google.
  Future<bool> signInWithGoogle() async {
    emit(const AuthLoading());
    try {
      final user = await repository.signInWithGoogle();
      emit(AuthAuthenticated(user));
      return true;
    } catch (e) {
      emit(AuthError(authErrorMessage(e)));
      return false;
    }
  }

  /// Envía el correo de restablecimiento.
  Future<bool> sendPasswordReset(String email) async {
    try {
      await repository.sendPasswordReset(email: email);
      return true;
    } catch (e) {
      emit(AuthError(authErrorMessage(e)));
      return false;
    }
  }

  /// Envía el correo de verificación al usuario actual.
  Future<bool> sendEmailVerification() async {
    try {
      await repository.sendEmailVerification();
      return true;
    } catch (e) {
      emit(AuthError(authErrorMessage(e), user: currentUser));
      return false;
    }
  }

  /// Recarga el usuario actual (tras abrir el enlace de verificación).
  Future<bool> reloadUser() async {
    try {
      final user = await repository.reloadUser();
      emit(
        user == null ? const AuthUnauthenticated() : AuthAuthenticated(user),
      );
      return true;
    } catch (e) {
      emit(AuthError(authErrorMessage(e), user: currentUser));
      return false;
    }
  }

  /// Cierra la sesión.
  ///
  /// El borrado local (wipe) NO vive aquí: lo coordina la página con
  /// `ProgressCubit.wipeLocal()` solo si este método devuelve `true`
  /// (el wipe nunca toca la nube).
  Future<bool> signOut() async {
    final user = currentUser;
    try {
      await repository.signOut();
      emit(const AuthUnauthenticated());
      return true;
    } catch (e) {
      emit(AuthError(authErrorMessage(e), user: user));
      return false;
    }
  }

  @override
  Future<void> close() async {
    await _subscription.cancel();
    await super.close();
  }
}
