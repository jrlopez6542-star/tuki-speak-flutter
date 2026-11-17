// Cliente HTTP único que conoce `/api/*` (PLAN-001 §B.1, §B.2).
//
// ESTRUCTURA EN F0, SIN LLAMADAS REALES: no hay ningún call site en
// la app (el uso real es F3: `/api/azure-token`, `/api/gemini`). El
// cliente existe desde F0 para que la forma de llamar a la API no se
// improvise después: POST con JSON + `Authorization: Bearer` cuando
// hay token, y reintento UNA vez ante 401 con un token renovado
// ([TokenRefresher]). Sin `Origin` por defecto (preflight §6.6).
//
// Los errores se mapean a [AppFailure] (`error_mapper.dart`): 401 sin
// token renovado → [UnauthorizedFailure], 429 → [QuotaFailure], resto
// de 4xx/5xx → [ServerFailure], fallo de red → [NetworkFailure].
// No hay claves ni secretos aquí: el token lo aporta quien llama.

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:tukispeak/core/config/env.dart';
import 'package:tukispeak/core/error/app_failure.dart';
import 'package:tukispeak/core/error/error_mapper.dart';

/// Renueva el token de acceso; devuelve el nuevo token o `null` si no
/// se pudo renovar.
typedef TokenRefresher = Future<String?> Function();

/// Cliente único para `/api/*`.
class ApiClient {
  /// [client] permite inyectar un `http.Client` falso en tests; por
  /// defecto usa el cliente real. [baseUrl] por defecto es
  /// [Env.apiBaseUrl]; [refreshToken] renueva el token ante un 401.
  ApiClient({http.Client? client, String? baseUrl, this.refreshToken})
    : _client = client ?? http.Client(),
      _baseUrl = baseUrl ?? Env.apiBaseUrl;

  final http.Client _client;
  final String _baseUrl;

  /// Renueva el token de acceso ante un 401 (o `null` si no hay).
  final TokenRefresher? refreshToken;

  /// POST JSON a `/api/<path>` (sin `/` inicial en [path]).
  ///
  /// Reintenta UNA vez ante 401 si hay [TokenRefresher] y renueva el
  /// token. Lanza [AppFailure] ante cualquier estado no 2xx o fallo
  /// de red; devuelve la respuesta tal cual en 2xx.
  Future<http.Response> post(
    String path, {
    Map<String, dynamic>? body,
    String? bearerToken,
  }) async {
    http.Response response = await _postOnce(
      path,
      body: body,
      bearerToken: bearerToken,
    );
    if (response.statusCode == 401 && refreshToken != null) {
      final newToken = await refreshToken!();
      if (newToken != null && newToken.isNotEmpty) {
        response = await _postOnce(path, body: body, bearerToken: newToken);
      }
    }
    if (response.statusCode == 401) {
      throw const UnauthorizedFailure();
    }
    if (response.statusCode == 429) {
      throw const QuotaFailure();
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw mapHttpStatus(response.statusCode);
    }
    return response;
  }

  Future<http.Response> _postOnce(
    String path, {
    Map<String, dynamic>? body,
    String? bearerToken,
  }) async {
    final normalizedBase = _baseUrl.endsWith('/') ? _baseUrl : '$_baseUrl/';
    final normalizedPath = path.startsWith('/') ? path.substring(1) : path;
    final uri = Uri.parse('$normalizedBase$normalizedPath');
    final headers = <String, String>{'Content-Type': 'application/json'};
    if (bearerToken != null && bearerToken.isNotEmpty) {
      headers['Authorization'] = 'Bearer $bearerToken';
    }
    try {
      return await _client.post(
        uri,
        headers: headers,
        body: body == null ? null : jsonEncode(body),
      );
    } catch (error) {
      throw mapError(error);
    }
  }
}
