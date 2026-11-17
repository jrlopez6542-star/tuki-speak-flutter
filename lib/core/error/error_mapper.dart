import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:tukispeak/core/error/app_failure.dart';
import 'package:tukispeak/l10n/es_419.dart';

/// Mapea excepciones y estados HTTP a [AppFailure].
///
/// Port de `errES` (PWA: `src/ui.js:1094-1102`): `TypeError`/fetch fallido
/// → sin conexión; códigos de estado con sus textos es-419.
AppFailure mapError(Object error) {
  if (error is AppFailure) return error;
  if (error is SocketException) return const NetworkFailure.offline();
  if (error is TimeoutException) {
    return const NetworkFailure(message: Es419.errorTimeout);
  }
  if (error is http.ClientException || error is HttpException) {
    return const NetworkFailure();
  }
  if (error is FormatException) {
    // JSON de contenido o respuesta con formato inválido.
    return const StorageFailure.invalidContent();
  }
  if (error is TypeError) {
    // Como en la PWA: TypeError de fetch → sin conexión.
    return const NetworkFailure();
  }
  return const UnknownFailure();
}

/// Mapea un estado HTTP al [AppFailure] correspondiente.
///
/// 401 → [UnauthorizedFailure], 429 → [QuotaFailure], resto de 4xx/5xx →
/// [ServerFailure] con el texto de `errES`. Estados fuera de 400–599 →
/// [UnknownFailure].
AppFailure mapHttpStatus(int statusCode, {String? detail}) {
  if (statusCode == 401) return const UnauthorizedFailure();
  if (statusCode == 429) return const QuotaFailure();
  if (statusCode >= 400 && statusCode < 600) {
    return ServerFailure.forStatus(statusCode, detail: detail);
  }
  return const UnknownFailure();
}
