import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:tukispeak/core/error/app_failure.dart';
import 'package:tukispeak/core/error/error_mapper.dart';
import 'package:tukispeak/l10n/es_419.dart';

void main() {
  group('AppFailure', () {
    test('NetworkFailure: mensaje por defecto y reintentable', () {
      const failure = NetworkFailure();
      expect(failure.messageEs, Es419.errorNoConnection);
      expect(failure.retryable, isTrue);
    });

    test('NetworkFailure.offline usa el texto sin conexión', () {
      const failure = NetworkFailure.offline();
      expect(failure.messageEs, Es419.errorOffline);
      expect(failure.retryable, isTrue);
    });

    test('UnauthorizedFailure: no reintentable', () {
      const failure = UnauthorizedFailure();
      expect(failure.messageEs, Es419.errorUnauthorized);
      expect(failure.retryable, isFalse);
    });

    test('QuotaFailure: mensaje de cuota y reintentable', () {
      const failure = QuotaFailure();
      expect(failure.messageEs, Es419.errorQuota);
      expect(failure.retryable, isTrue);
    });

    test('ServerFailure.forStatus porta los textos de errES', () {
      expect(ServerFailure.forStatus(429).messageEs, isNot(Es419.errorQuota));
      expect(ServerFailure.forStatus(400).messageEs, Es419.errorBadRequest);
      expect(ServerFailure.forStatus(403).messageEs, Es419.errorForbidden);
      expect(ServerFailure.forStatus(404).messageEs, Es419.errorNotFound);
      expect(ServerFailure.forStatus(408).messageEs, Es419.errorTimeout);
      expect(ServerFailure.forStatus(413).messageEs, Es419.errorAudioTooLong);
      expect(ServerFailure.forStatus(415).messageEs, Es419.errorAudioFormat);
      expect(ServerFailure.forStatus(501).messageEs, Es419.errorNotSupported);
      expect(ServerFailure.forStatus(502).messageEs, Es419.errorBadGateway);
      expect(ServerFailure.forStatus(503).messageEs, Es419.errorUnavailable);
      expect(ServerFailure.forStatus(504).messageEs, Es419.errorGatewayTimeout);
      expect(ServerFailure.forStatus(500).messageEs, Es419.errorServer);
      expect(ServerFailure.forStatus(500).retryable, isTrue);
    });

    test('ServerFailure.forStatus con detail lo anexa', () {
      final failure = ServerFailure.forStatus(503, detail: 'saturado');
      expect(failure.messageEs, contains('saturado'));
    });

    test('AudioFailure y StorageFailure no son reintentables', () {
      expect(const AudioFailure().retryable, isFalse);
      expect(const StorageFailure().retryable, isFalse);
      expect(const StorageFailure().messageEs, Es419.errorStorage);
      expect(
        const StorageFailure.invalidContent().messageEs,
        Es419.errorContentInvalid,
      );
    });

    test('UnknownFailure: mensaje genérico y no reintentable', () {
      const failure = UnknownFailure();
      expect(failure.messageEs, Es419.errorUnknown);
      expect(failure.retryable, isFalse);
    });
  });

  group('mapError', () {
    test('SocketException → NetworkFailure offline', () {
      final failure = mapError(const SocketException('sin red'));
      expect(failure, isA<NetworkFailure>());
      expect(failure.messageEs, Es419.errorOffline);
    });

    test('TimeoutException → NetworkFailure con texto de espera', () {
      final failure = mapError(TimeoutException('lento'));
      expect(failure, isA<NetworkFailure>());
      expect(failure.messageEs, Es419.errorTimeout);
    });

    test('ClientException y HttpException → NetworkFailure', () {
      expect(mapError(http.ClientException('falló')), isA<NetworkFailure>());
      expect(mapError(const HttpException('falló')), isA<NetworkFailure>());
    });

    test('FormatException → StorageFailure de contenido inválido', () {
      final failure = mapError(const FormatException('json roto'));
      expect(failure, isA<StorageFailure>());
      expect(failure.messageEs, Es419.errorContentInvalid);
    });

    test('TypeError → NetworkFailure (como fetch en la PWA)', () {
      final failure = mapError(TypeError());
      expect(failure, isA<NetworkFailure>());
    });

    test('AppFailure pasa tal cual', () {
      const failure = QuotaFailure();
      expect(mapError(failure), same(failure));
    });

    test('Error desconocido → UnknownFailure', () {
      expect(mapError(StateError('x')), isA<UnknownFailure>());
    });
  });

  group('mapHttpStatus', () {
    test('401 → UnauthorizedFailure, 429 → QuotaFailure', () {
      expect(mapHttpStatus(401), isA<UnauthorizedFailure>());
      expect(mapHttpStatus(429), isA<QuotaFailure>());
    });

    test('5xx → ServerFailure con el texto de errES', () {
      final failure = mapHttpStatus(503);
      expect(failure, isA<ServerFailure>());
      expect(failure.messageEs, Es419.errorUnavailable);
    });

    test('Estado fuera de 400–599 → UnknownFailure', () {
      expect(mapHttpStatus(200), isA<UnknownFailure>());
      expect(mapHttpStatus(301), isA<UnknownFailure>());
    });
  });
}
