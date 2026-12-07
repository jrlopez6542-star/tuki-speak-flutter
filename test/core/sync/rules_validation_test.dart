// Validación estática de las reglas Firestore dev (F2-T40).
//
// Contra el ARCHIVO REAL (`firestore.rules`), no un fake: se verifica
// su SHA-256 canónico (`ee152131…`, byte-idéntico al `main` remoto de
// GitHub, verificado 2026-11-24) y la presencia de cada regla listada
// en ACCEPTANCE-001 §3.4 (F2-T40). Si el archivo no está presente
// (p. ej. en CI, donde no existe `tuki-temas-globales`), el test se
// salta con el motivo: NO se finge.
//
// F2-T55 (motor real de reglas `@firebase/rules-unit-testing` + 2
// cuentas reales en el HONOR) NO se hace aquí: es un PROCEDIMIENTO
// físico para Jonathan (ver informe de I-F2-04).

import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

/// SHA-256 canónico de `firestore.rules` (158 líneas).
const String _expectedSha256 =
    'ee15213184be29d176c144e8ad3ce9068aee0c02f7aa69a2520397e5a6fcbee9';

/// Cada caso de decisión: fragmento de la regla real → decisión que
/// impone (ACCEPTANCE-001 §3.4, F2-T40).
const List<(String, String)> _decisionCases = [
  ('match /users/{uid}', 'users/{uid} propios'),
  ('allow get: if signedInAs(uid)', 'get propio'),
  ('allow list: if false', 'list denegado en users'),
  ('validMeta(request.resource.data)', 'create/update con validMeta'),
  ('allow delete: if signedInAs(uid)', 'delete propio'),
  ("docId in ['progress', 'settings']", 'data/{docId} solo progress/settings'),
  (
    "(docId == 'progress' && validProgress(request.resource.data))",
    'progress con validProgress',
  ),
  (
    "(docId == 'settings' && validSettings(request.resource.data))",
    'settings con validSettings',
  ),
  ("d.enc in ['TK1', 'TK0']", 'enc solo TK0/TK1'),
  ('d.z.size() <= 1000000', 'z ≤ 1 000 000 caracteres'),
  ('d.s.size() <= 200', 'settings.s ≤ 200 claves'),
  (
    "!d.s.keys().hasAny(['geminiKey', 'openaiKey', 'azureKey', 'apiKey', 'token'])",
    'settings sin claves API',
  ),
  (
    "request.auth.uid == 'R9hBV7CgH1geEUyZZT7wBkrIoE92'",
    'quota/* solo UID servidor prod',
  ),
  ('allow delete: if false', 'quota nunca borrable'),
  ('match /profiles/{uid}', 'profiles por UID'),
  ('match /feedback/{id}', 'feedback por id'),
  ('allow update: if false', 'feedback nunca actualizable'),
  ('match /{document=**}', 'todo lo demás denegado (catch-all)'),
  ('allow read, write: if false', 'catch-all deniega lectura y escritura'),
];

void main() {
  test('F2-T40 reglas dev: archivo real + casos de decisión', () {
    final file = File('../tuki-temas-globales/firestore.rules');
    if (!file.existsSync()) {
      markTestSkipped(
        'Sin acceso al archivo real de reglas '
        '(../tuki-temas-globales/firestore.rules ausente): F2-T40 solo '
        'corre con el repo local; F2-T55 es el procedimiento físico.',
      );
      return;
    }
    final content = file.readAsStringSync();
    // 158 líneas, SHA-256 canónico (sobre los bytes del archivo).
    expect(content.split('\n').length, greaterThanOrEqualTo(150));
    expect(sha256.convert(file.readAsBytesSync()).toString(), _expectedSha256);
    // Cada regla listada en ACCEPTANCE está en el archivo real.
    for (final (fragment, decision) in _decisionCases) {
      expect(content, contains(fragment), reason: decision);
    }
    // El `validMeta` no admite claves fuera de la lista.
    expect(
      content,
      contains(
        "d.keys().hasOnly(['schemaVersion', 'updatedAt', 'keysEnc', 'device', 'progressSize', 'app'])",
      ),
    );
    // `profiles` solo lo lee el dueño; `feedback` solo lo lee/borra el dueño.
    expect(content, contains('allow read: if isOwner();'));
  });
}
