// Tests de `ApiClient` (I-07): estructura POST + Bearer + reintento
// 401, con el cliente HTTP mockeado. Sin llamadas reales a la red.

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mocktail/mocktail.dart';
import 'package:tukispeak/core/error/app_failure.dart';
import 'package:tukispeak/core/network/api_client.dart';

class MockHttpClient extends Mock implements http.Client {}

void main() {
  setUpAll(() {
    registerFallbackValue(Uri.parse('https://x.test/api/gemini'));
  });

  late MockHttpClient client;

  setUp(() {
    client = MockHttpClient();
  });

  test('200: devuelve la respuesta tal cual', () async {
    when(
      () => client.post(
        any(),
        headers: any(named: 'headers'),
        body: any(named: 'body'),
      ),
    ).thenAnswer((_) async => http.Response('{"ok":true}', 200));

    final api = ApiClient(client: client, baseUrl: 'https://x.test/api/');
    final response = await api.post(
      'gemini',
      body: {'a': 1},
      bearerToken: 'tok',
    );

    expect(response.statusCode, 200);
    expect(response.body, '{"ok":true}');
    final captured = verify(
      () => client.post(
        any(),
        headers: captureAny(named: 'headers'),
        body: captureAny(named: 'body'),
      ),
    ).captured;
    final headers = captured[0] as Map<String, String>;
    expect(headers['Authorization'], 'Bearer tok');
    expect(headers['Content-Type'], 'application/json');
    expect(captured[1] as String, contains('"a":1'));
  });

  test('401 sin refresher: lanza UnauthorizedFailure', () async {
    when(
      () => client.post(
        any(),
        headers: any(named: 'headers'),
        body: any(named: 'body'),
      ),
    ).thenAnswer((_) async => http.Response('no', 401));

    final api = ApiClient(client: client, baseUrl: 'https://x.test/api/');
    await expectLater(api.post('gemini'), throwsA(isA<UnauthorizedFailure>()));
    verify(
      () => client.post(
        any(),
        headers: any(named: 'headers'),
        body: any(named: 'body'),
      ),
    ).called(1);
  });

  test('401 con refresher: reintenta una vez con el token nuevo', () async {
    var calls = 0;
    when(
      () => client.post(
        any(),
        headers: any(named: 'headers'),
        body: any(named: 'body'),
      ),
    ).thenAnswer((invocation) async {
      calls++;
      if (calls == 1) return http.Response('no', 401);
      final headers =
          invocation.namedArguments[const Symbol('headers')]
              as Map<String, String>;
      expect(headers['Authorization'], 'Bearer nuevo-token');
      return http.Response('{"ok":true}', 200);
    });

    final api = ApiClient(
      client: client,
      baseUrl: 'https://x.test/api/',
      refreshToken: () async => 'nuevo-token',
    );
    final response = await api.post('gemini', bearerToken: 'viejo-token');
    expect(response.statusCode, 200);
    expect(calls, 2);
  });

  test('429: lanza QuotaFailure', () async {
    when(
      () => client.post(
        any(),
        headers: any(named: 'headers'),
        body: any(named: 'body'),
      ),
    ).thenAnswer((_) async => http.Response('límite', 429));

    final api = ApiClient(client: client, baseUrl: 'https://x.test/api/');
    await expectLater(api.post('gemini'), throwsA(isA<QuotaFailure>()));
  });

  test('500: lanza ServerFailure', () async {
    when(
      () => client.post(
        any(),
        headers: any(named: 'headers'),
        body: any(named: 'body'),
      ),
    ).thenAnswer((_) async => http.Response('error', 500));

    final api = ApiClient(client: client, baseUrl: 'https://x.test/api/');
    await expectLater(api.post('gemini'), throwsA(isA<ServerFailure>()));
  });

  test('normaliza base sin `/` final y path con `/` inicial', () async {
    when(
      () => client.post(
        any(),
        headers: any(named: 'headers'),
        body: any(named: 'body'),
      ),
    ).thenAnswer((_) async => http.Response('{}', 200));

    final api = ApiClient(client: client, baseUrl: 'https://x.test/api');
    await api.post('/gemini');
    final uri =
        verify(
              () => client.post(
                captureAny(),
                headers: any(named: 'headers'),
                body: any(named: 'body'),
              ),
            ).captured.single
            as Uri;
    expect(uri.toString(), 'https://x.test/api/gemini');
  });
}
