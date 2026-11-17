import 'package:tukispeak/l10n/es_419.dart';

/// Taxonomía única de errores de la app (preflight §3.5, PLAN-001 §B.4).
///
/// Sellada: cada fallo lleva su texto en español es-419 (`messageEs`) y
/// si se puede reintentar (`retryable`). Los widgets solo muestran
/// `messageEs` + Reintentar cuando `retryable` es true. Textos portados
/// de `errES` (PWA: `src/ui.js:1094-1102`).
sealed class AppFailure {
  const AppFailure();

  /// Texto en español es-419 para mostrar al usuario.
  String get messageEs;

  /// Si la acción se puede reintentar (p. ej. fallo de red transitorio).
  bool get retryable;
}

/// Sin conexión o sin respuesta del servicio.
final class NetworkFailure extends AppFailure {
  const NetworkFailure({this.message});

  /// Sin internet (equivalente a `!navigator.onLine` en la PWA).
  const NetworkFailure.offline() : message = Es419.errorOffline;

  final String? message;

  @override
  String get messageEs => message ?? Es419.errorNoConnection;

  @override
  bool get retryable => true;
}

/// Credenciales no válidas o sesión no autorizada (HTTP 401).
final class UnauthorizedFailure extends AppFailure {
  const UnauthorizedFailure();

  @override
  String get messageEs => Es419.errorUnauthorized;

  @override
  bool get retryable => false;
}

/// Cuota agotada o demasiadas solicitudes (HTTP 429).
final class QuotaFailure extends AppFailure {
  const QuotaFailure();

  @override
  String get messageEs => Es419.errorQuota;

  @override
  bool get retryable => true;
}

/// Error del lado del servidor (HTTP 4xx/5xx distintos de 401 y 429).
final class ServerFailure extends AppFailure {
  const ServerFailure({this.statusCode, this.message});

  /// Construye el fallo con el texto de `errES` para ese estado HTTP.
  factory ServerFailure.forStatus(int statusCode, {String? detail}) {
    final String message = switch (statusCode) {
      400 => Es419.errorBadRequest,
      403 => Es419.errorForbidden,
      404 => Es419.errorNotFound,
      408 => Es419.errorTimeout,
      413 => Es419.errorAudioTooLong,
      415 => Es419.errorAudioFormat,
      501 => Es419.errorNotSupported,
      502 => Es419.errorBadGateway,
      503 => Es419.errorUnavailable,
      504 => Es419.errorGatewayTimeout,
      _ => Es419.errorServer,
    };
    final String withDetail = detail == null || detail.isEmpty
        ? message
        : '$message ($detail)';
    return ServerFailure(statusCode: statusCode, message: withDetail);
  }

  final int? statusCode;
  final String? message;

  @override
  String get messageEs => message ?? Es419.errorServer;

  @override
  bool get retryable => true;
}

/// Fallo de audio del dispositivo (micrófono, TTS o reproducción).
final class AudioFailure extends AppFailure {
  const AudioFailure({this.message});

  final String? message;

  @override
  String get messageEs => message ?? Es419.errorAudio;

  @override
  bool get retryable => false;
}

/// Fallo de almacenamiento local o de contenido (JSON inválido/corrupto).
final class StorageFailure extends AppFailure {
  const StorageFailure({this.message});

  /// Contenido (course.json) inválido o corrupto: nunca arrancar a medias.
  const StorageFailure.invalidContent() : message = Es419.errorContentInvalid;

  final String? message;

  @override
  String get messageEs => message ?? Es419.errorStorage;

  @override
  bool get retryable => false;
}

/// Error no clasificado.
final class UnknownFailure extends AppFailure {
  const UnknownFailure({this.message});

  final String? message;

  @override
  String get messageEs => message ?? Es419.errorUnknown;

  @override
  bool get retryable => false;
}
