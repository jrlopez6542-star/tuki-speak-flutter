// Implementación Firebase de [AuthRepository] (F2-3).
//
// APIs verificadas en los paquetes instalados (no inventadas):
// - `firebase_auth` 7.1.0: `FirebaseAuth.instance`,
//   `createUserWithEmailAndPassword` / `signInWithEmailAndPassword` /
//   `signInWithCredential` / `sendPasswordResetEmail` / `signOut`,
//   `authStateChanges()`, `User.reload()` / `sendEmailVerification()` /
//   `providerData` / `emailVerified`.
// - `google_sign_in` 7.2.0 (breaking release): singleton
//   `GoogleSignIn.instance` con `initialize()` obligatorio y único,
//   `authenticate()` → `GoogleSignInAccount`, `account.authentication`
//   (síncrono, `GoogleSignInAuthentication.idToken`) y `signOut()`.
//   Flujo: `authenticate()` → `idToken` → `GoogleAuthProvider.credential`
//   → `signInWithCredential`.
//
// Divergencia documentada (no fingida): el `prompt: 'select_account'`
// de la PWA (`fbGoogle`, `src/account.js:257-261`) NO tiene equivalente
// directo en `google_sign_in` 7.x — no hay parámetro para pedir el
// selector de cuenta; en Android lo gestiona Credential Manager
// (ACCEPTANCE-001 F2-T28). Sin SHA-1 registrada, Google Sign-In puede
// fallar en silencio (R-4 del preflight); la SHA-1 ya está registrada
// en el proyecto dev (no es trabajo de I-F2-03 verificarlo en consola).
//
// Sin login anónimo, teléfono, enlace ni MFA. Sin llamadas a Firestore
// en ningún camino (F2-T41).

import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:tukispeak/core/auth/auth_repository.dart';

/// [AuthRepository] sobre Firebase Auth + Google Sign-In.
class AuthFirebase implements AuthRepository {
  /// [auth] / [googleSignIn] inyectables para tests (con mocks de
  /// `mocktail`); por defecto, las instancias reales. `FirebaseAuth`
  /// exige `Firebase.initializeApp` previo (lo hace `main.dart`).
  AuthFirebase({FirebaseAuth? auth, GoogleSignIn? googleSignIn})
    : _auth = auth ?? FirebaseAuth.instance,
      _googleSignIn = googleSignIn ?? GoogleSignIn.instance;

  final FirebaseAuth _auth;
  final GoogleSignIn _googleSignIn;

  /// `initialize()` debe llamarse exactamente una vez antes de
  /// `authenticate()`; se hace perezoso en el primer login Google.
  bool _googleInitialized = false;

  @override
  Stream<AppUser?> authStateChanges() => _auth.authStateChanges().map(
    (user) => user == null ? null : AppUser.fromFirebaseUser(user),
  );

  @override
  AppUser? get currentUser {
    final user = _auth.currentUser;
    return user == null ? null : AppUser.fromFirebaseUser(user);
  }

  @override
  Future<AppUser> signUpWithEmail({
    required String email,
    required String password,
  }) async {
    _requireEmailAndPassword(email, password);
    // Port de `fbEmail` (`account.js:267`): mínimo 6 caracteres antes
    // de llamar a Firebase (si no, `auth/weak-password`).
    if (password.length < 6) {
      throw const AuthException('auth/weak-password');
    }
    final credential = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    return _userOrThrow(credential.user);
  }

  @override
  Future<AppUser> signInWithEmail({
    required String email,
    required String password,
  }) async {
    _requireEmailAndPassword(email, password);
    final credential = await _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    return _userOrThrow(credential.user);
  }

  @override
  Future<AppUser> signInWithGoogle() async {
    if (!_googleInitialized) {
      await _googleSignIn.initialize();
      _googleInitialized = true;
    }
    final account = await _googleSignIn.authenticate();
    final idToken = account.authentication.idToken;
    if (idToken == null) {
      throw const AuthException(
        'auth/internal-error',
        'Google no devolvió idToken.',
      );
    }
    final credential = GoogleAuthProvider.credential(idToken: idToken);
    final result = await _auth.signInWithCredential(credential);
    return _userOrThrow(result.user);
  }

  @override
  Future<void> sendPasswordReset({required String email}) async {
    final trimmed = email.trim();
    if (trimmed.isEmpty) {
      throw const AuthException('auth/missing-email');
    }
    await _auth.sendPasswordResetEmail(email: trimmed);
  }

  @override
  Future<void> sendEmailVerification() async {
    final user = _auth.currentUser;
    if (user == null) {
      throw const AuthException('auth/user-token-expired');
    }
    await user.sendEmailVerification();
  }

  @override
  Future<AppUser?> reloadUser() async {
    final user = _auth.currentUser;
    if (user == null) return null;
    await user.reload();
    final current = _auth.currentUser;
    return current == null ? null : AppUser.fromFirebaseUser(current);
  }

  @override
  Future<void> signOut() async {
    await _auth.signOut();
    // Cierra también la sesión de Google para que el próximo login
    // vuelva a mostrar el selector de cuenta. Best-effort y solo si
    // Google se inicializó: un fallo aquí no invalida el cierre de
    // sesión de Firebase, y llamar a `signOut()` sin `initialize()`
    // previo es comportamiento indefinido en google_sign_in 7.x.
    if (_googleInitialized) {
      try {
        await _googleSignIn.signOut();
      } catch (_) {}
    }
  }

  /// Port de `fbEmail` (`account.js:266`): correo y contraseña
  /// obligatorios antes de llamar a Firebase.
  void _requireEmailAndPassword(String email, String password) {
    if (email.trim().isEmpty) {
      throw const AuthException('auth/missing-email');
    }
    if (password.isEmpty) {
      throw const AuthException('auth/missing-password');
    }
  }

  AppUser _userOrThrow(User? user) {
    if (user == null) {
      throw const AuthException('auth/internal-error');
    }
    return AppUser.fromFirebaseUser(user);
  }
}
