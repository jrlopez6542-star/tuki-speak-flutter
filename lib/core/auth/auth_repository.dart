// Contrato de autenticación (F2-3, PLAN-001 §B.3).
//
// Port de `src/account.js` (PWA, main 6c96a03c): `fbEmail` (:266-267),
// `fbGoogle` (:257-261), `fbReset`, `fbVerify`, `fbReload`, `fbSignOut`
// (:273-282). Sin login anónimo, teléfono, enlace ni MFA.
//
// Interfaz pura (sin Flutter, sin Firebase directo): los widgets y el
// [AuthCubit] solo conocen [AuthRepository] y [AppUser]. La
// implementación real ([AuthFirebase]) vive aparte; en tests se usa un
// falso de esta interfaz (nunca Firebase real en unit tests).

import 'package:firebase_auth/firebase_auth.dart';

/// Usuario con sesión, con solo los campos que usa la app.
///
/// Port de `src/main.js:2556-2563`: la PWA solo usa `uid`, `email`,
/// `displayName`, `emailVerified` y `providerData[0].providerId`.
class AppUser {
  const AppUser({
    required this.uid,
    required this.email,
    required this.displayName,
    required this.emailVerified,
    required this.providerId,
  });

  /// Construye desde el usuario de Firebase Auth.
  factory AppUser.fromFirebaseUser(User user) {
    final providers = user.providerData;
    return AppUser(
      uid: user.uid,
      email: user.email,
      displayName: user.displayName,
      emailVerified: user.emailVerified,
      providerId: providers.isNotEmpty ? providers.first.providerId : null,
    );
  }

  /// UID de Firebase Auth (distinto por proyecto: dev y prod son dos
  /// cuentas distintas aunque compartan el correo, PLAN-001 §B.3).
  final String uid;

  /// Correo de la cuenta (puede ser `null` en cuentas sin correo).
  final String? email;

  /// Nombre para mostrar (puede ser `null`).
  final String? displayName;

  /// Si el correo está verificado. Se muestra pero NO bloquea la sync
  /// (decisión de port, PLAN-001 §B.3).
  final bool emailVerified;

  /// Proveedor del primer `providerData` (`google.com` o `password`),
  /// o `null` si no hay ninguno.
  final String? providerId;

  /// `true` si la sesión es de Google.
  bool get isGoogle => providerId == 'google.com';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppUser &&
          other.uid == uid &&
          other.email == email &&
          other.displayName == displayName &&
          other.emailVerified == emailVerified &&
          other.providerId == providerId;

  @override
  int get hashCode =>
      Object.hash(uid, email, displayName, emailVerified, providerId);

  @override
  String toString() =>
      'AppUser(uid: $uid, email: $email, providerId: $providerId, '
      'verified: $emailVerified)';
}

/// Error de Auth con código estilo Firebase (`auth/...`).
///
/// Lo usan las validaciones del lado del cliente (port de `fbEmail`:
/// `auth/missing-email`, `auth/missing-password`, `auth/weak-password`)
/// y los casos sin excepción de Firebase (p. ej. `idToken` nulo de
/// Google). El mensaje es-419 lo resuelve [authErrorMessage].
class AuthException implements Exception {
  const AuthException(this.code, [this.message]);

  /// Código estilo Firebase, p. ej. `auth/user-not-found`.
  final String code;

  /// Mensaje técnico opcional (nunca se muestra tal cual al usuario).
  final String? message;

  @override
  String toString() =>
      'AuthException($code${message == null ? '' : ': $message'})';
}

/// Sesión Firebase: correo/contraseña + Google.
///
/// - Correo: crear/entrar (mín. 6 caracteres, si no
///   `auth/weak-password`), reset por correo, verificación por correo
///   + reload.
/// - Google: `GoogleSignIn.instance.authenticate()` → `idToken` →
///   `GoogleAuthProvider.credential` → `signInWithCredential`
///   (ver [AuthFirebase]).
/// - Sin sesión no hay llamadas a Firestore: esta interfaz no conoce
///   Firestore (F2-T41).
abstract class AuthRepository {
  /// Flujo de sesión (`onAuthStateChanged` → `authStateChanges()`).
  Stream<AppUser?> authStateChanges();

  /// Usuario actual, o `null` sin sesión.
  AppUser? get currentUser;

  /// Crea una cuenta con correo/contraseña (PWA `fbEmail('up')`).
  Future<AppUser> signUpWithEmail({
    required String email,
    required String password,
  });

  /// Entra con correo/contraseña (PWA `fbEmail('in')`).
  Future<AppUser> signInWithEmail({
    required String email,
    required String password,
  });

  /// Entra con Google (PWA `fbGoogle`).
  Future<AppUser> signInWithGoogle();

  /// Envía el correo de restablecimiento (PWA `fbReset`).
  Future<void> sendPasswordReset({required String email});

  /// Envía el correo de verificación al usuario actual (PWA `fbVerify`).
  Future<void> sendEmailVerification();

  /// Recarga el usuario actual y devuelve sus datos actualizados
  /// (PWA `fbReload`); `null` si no hay sesión.
  Future<AppUser?> reloadUser();

  /// Cierra la sesión (PWA `fbSignOut` sin wipe: el borrado local lo
  /// coordina la página con [ProgressCubit.wipeLocal], nunca la nube).
  Future<void> signOut();
}
