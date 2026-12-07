import 'package:flutter_test/flutter_test.dart';
import 'package:tukispeak/core/config/env.dart';

void main() {
  group('Env (defaults sin --dart-define)', () {
    test('ENV por defecto es dev', () {
      expect(Env.env, 'dev');
    });

    test('isDev es true e isProd es false por defecto', () {
      expect(Env.isDev, isTrue);
      expect(Env.isProd, isFalse);
    });

    test('API_BASE_URL por defecto es la API compartida de producción', () {
      expect(Env.apiBaseUrl, 'https://tuki-speak.vercel.app/api/');
    });

    test('USE_SHARED_API por defecto es true', () {
      expect(Env.useSharedApi, isTrue);
    });
  });

  group('Env flavor (F2-2, defaults sin --dart-define)', () {
    test('FLAVOR por defecto es dev', () {
      expect(Env.flavor, 'dev');
      expect(Env.isDevFlavor, isTrue);
      expect(Env.isProdFlavor, isFalse);
    });

    test('projectId esperado del flavor dev es tuki-speak-dev', () {
      expect(Env.expectedProjectId, 'tuki-speak-dev');
    });
  });
}
