// Codec TK0/TK1 de la nube (F2-4, I-F2-04).
//
// Port de `packProgress` / `decodeState` (`src/account.js:171-176` y
// `src/main.js:2289-2300` + envoltorio `_decode28`).
//
// - TK1 preferido: JSON → deflate-raw → base64url (sin padding).
//   En Dart: `ZLibCodec(raw: true)` (verificado contra vectores reales
//   de node, T-COMP-09: el TK1 de node decodifica aquí y el TK1 de aquí
//   decodifica en node con `zlib.inflateRawSync`).
// - TK0 de reserva: JSON plano → base64url (si la compresión falla).
// - `n` = bytes sin comprimir del JSON.
// - Como `packProgress`, el blob lleva `settings: {}`: los ajustes
//   viajan aparte en `users/{uid}/data/settings` (el `decodeState` de
//   la PWA también los deja vacíos y `readData` los rellena desde ese
//   documento). El round-trip del codec preserva todo el estado
//   SALVO `settings`.
// - `decodeState` aplica `sanitizeState` al remoto (como `_decode28`):
//   solo el lado remoto se sanitiza, nunca el local.
// - Blob mayor que [cloudMaxChars] → [CloudBlobTooLargeException]
//   explícito, sin subida parcial.
//
// Dominio puro salvo `dart:io` (`ZLibCodec`): sin Flutter, sin Firebase.

import 'dart:convert';
import 'dart:io';

import 'package:tukispeak/features/progress/domain/merge_states.dart'
    show sanitizeStateMap;

/// Tope `CLOUD_MAX` (`src/account.js:120`): 950 000 caracteres del blob `z`.
const int cloudMaxChars = 950000;

/// Error explícito del codec TK0/TK1 (mensaje es-419 para la UI).
class CloudCodecException implements Exception {
  const CloudCodecException(this.message);

  final String message;

  @override
  String toString() => 'CloudCodecException: $message';
}

/// El blob supera [cloudMaxChars]: no se sube nada (sin subida parcial).
class CloudBlobTooLargeException extends CloudCodecException {
  CloudBlobTooLargeException(this.length)
    : super(
        'Tu progreso es demasiado grande para la nube '
        '(${(length / 1024).round()} KB).',
      );

  /// Longitud del blob `z` en caracteres.
  final int length;
}

/// `numHash` (`src/chat.js:1274`): FNV-1a de 32 bits sobre las unidades
/// UTF-16 de la cadena (como `charCodeAt` en JS).
int numHash(String s) {
  var h = 2166136261;
  for (var i = 0; i < s.length; i++) {
    h ^= s.codeUnitAt(i);
    h = (h * 16777619) & 0xFFFFFFFF;
  }
  return h;
}

/// base64url sin padding (port de `b64u`, `src/account.js:12`).
String _b64u(List<int> bytes) => base64Url.encode(bytes).replaceAll('=', '');

/// base64url con padding repuesto (port de `unb64u`, `src/account.js:13`).
List<int> _unb64u(String s) {
  final padded = s + '=' * ((4 - s.length % 4) % 4);
  return base64Url.decode(padded);
}

/// Codifica [state] (mapa JSON del progreso) en TK1 (o TK0 si la
/// compresión falla), como `packProgress` (`src/account.js:171-176`).
///
/// El mapa de entrada no se muta. Lanza [CloudBlobTooLargeException]
/// si el blob supera [cloudMaxChars].
({String z, String enc, int n}) encodeState(Map<String, dynamic> state) {
  final copy = Map<String, dynamic>.from(state);
  // `packProgress`: el blob lleva `settings: {}`; los ajustes viajan
  // en el documento `data/settings` (ver cabecera).
  copy['settings'] = <String, dynamic>{};
  final bytes = utf8.encode(jsonEncode(copy));
  final n = bytes.length;
  String z;
  String enc;
  try {
    z = _b64u(ZLibCodec(raw: true).encode(bytes));
    enc = 'TK1';
  } catch (_) {
    z = _b64u(bytes);
    enc = 'TK0';
  }
  if (z.length > cloudMaxChars) {
    throw CloudBlobTooLargeException(z.length);
  }
  return (z: z, enc: enc, n: n);
}

/// Decodifica un código `TK1…` o `TK0…` (port de `decodeState`,
/// `src/main.js:2289-2300` + `_decode28`).
///
/// Valida los caracteres base64url, exige `settings` y `v >= 1`, y
/// aplica `sanitizeState` al resultado. Lanza [CloudCodecException]
/// con mensaje es-419 si el código es inválido, está dañado o no
/// contiene un progreso válido. Nunca devuelve un estado parcial.
Map<String, dynamic> decodeState(String code) {
  const invalidChars =
      'Código no válido: tiene caracteres que no corresponden. '
      'Cópialo de nuevo completo.';
  const damaged = 'Código incompleto o dañado. Cópialo de nuevo completo.';
  const notProgress = 'El código no contiene un progreso válido.';
  final trimmed = code.trim();
  if (trimmed.length < 4) {
    throw const CloudCodecException(damaged);
  }
  final tag = trimmed.substring(0, 3);
  final body = trimmed.substring(3);
  if (tag != 'TK0' && tag != 'TK1') {
    throw const CloudCodecException(
      'Código no válido: debe empezar por TK1 o TK0.',
    );
  }
  if (!RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(body)) {
    throw const CloudCodecException(invalidChars);
  }
  List<int> bytes;
  try {
    bytes = tag == 'TK1'
        ? ZLibCodec(raw: true).decode(_unb64u(body))
        : _unb64u(body);
  } catch (_) {
    throw const CloudCodecException(damaged);
  }
  dynamic decoded;
  try {
    decoded = jsonDecode(utf8.decode(bytes));
  } catch (_) {
    throw const CloudCodecException(damaged);
  }
  if (decoded is! Map<String, dynamic> ||
      decoded['settings'] == null ||
      !(decoded['v'] is num && (decoded['v'] as num) >= 1)) {
    throw const CloudCodecException(notProgress);
  }
  try {
    return sanitizeStateMap(decoded);
  } catch (_) {
    throw const CloudCodecException(
      'El progreso es demasiado grande o está dañado.',
    );
  }
}
