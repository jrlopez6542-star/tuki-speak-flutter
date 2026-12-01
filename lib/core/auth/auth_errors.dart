// Mapeo de errores de Auth a mensajes es-419 (F2-3).
//
// Port de `authErr` (PWA `src/account.js:138`) sobre la tabla
// [Es419.authErrors] (`AUTH_ERR`, `account.js:123-137`).
//
// Dart puro y testeable sin Flutter ni Firebase real: recibe la
// excepción y devuelve el texto para la UI. Códigos desconocidos o
// errores sin código caen en [Es419.authErrorFallback] (igual que la
// PWA). Los mensajes de plataforma en inglés nunca se muestran tal
// cual.

import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:tukispeak/core/auth/auth_repository.dart';
import 'package:tukispeak/l10n/es_419.dart';

/// Mensaje es-419 para [error].
///
/// - [FirebaseAuthException]: su `code` viene sin prefijo `auth/`
///   (p. ej. `user-not-found`) según `firebase_auth_platform_interface`;
///   se acepta con y sin prefijo por robustez.
/// - [AuthException]: código estilo Firebase (`auth/...`).
/// - [GoogleSignInException]: `canceled` es el usuario cerrando el
///   selector de cuenta (equivale a `auth/popup-closed-by-user`);
///   `interrupted` equivale a `auth/cancelled-popup-request`; el resto
///   cae en el fallback (sin mensaje técnico al usuario).
String authErrorMessage(Object error) {
  if (error is FirebaseAuthException) {
    final code = error.code.startsWith('auth/')
        ? error.code
        : 'auth/${error.code}';
    return Es419.authErrors[code] ?? Es419.authErrorFallback;
  }
  if (error is AuthException) {
    return Es419.authErrors[error.code] ??
        error.message ??
        Es419.authErrorFallback;
  }
  if (error is GoogleSignInException) {
    switch (error.code) {
      case GoogleSignInExceptionCode.canceled:
        return Es419.authErrors['auth/popup-closed-by-user'] ??
            Es419.authErrorFallback;
      case GoogleSignInExceptionCode.interrupted:
        return Es419.authErrors['auth/cancelled-popup-request'] ??
            Es419.authErrorFallback;
      default:
        return Es419.authErrorFallback;
    }
  }
  return Es419.authErrorFallback;
}
