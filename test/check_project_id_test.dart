// F2-T50: `tools/check_project_id.py` existe y funciona (I-F2-08).
//
// El script es puerta de CI (el workflow F2 lo invoca antes del
// build); este test lo ejecuta de verdad en `flutter test` para que
// un cambio en el script o en el `google-services.json` se detecte
// sin esperar a CI:
// - flavor dev → salida 0 (`project_id` `tuki-speak-dev`).
// - flavor prod → salida != 0 (el JSON prod NO existe hasta F6, por
//   diseño: un build `--flavor prod` debe fallar explícito).
//
// Los tests corren con cwd = raíz del proyecto (precedente:
// `test/android_config_test.dart`).

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  group('F2-T50: chequeo project_id', () {
    test('flavor dev OK (project_id tuki-speak-dev)', () async {
      final result = await Process.run('python3', <String>[
        'tools/check_project_id.py',
        '--flavor',
        'dev',
      ]);
      expect(
        result.exitCode,
        0,
        reason: 'salida: ${result.stdout}${result.stderr}',
      );
      expect(
        result.stdout.toString(),
        contains('F2-T50 OK: flavor dev -> project_id tuki-speak-dev'),
      );
    });

    test(
      'flavor prod falla como diseñado (sin google-services.json)',
      () async {
        final result = await Process.run('python3', <String>[
          'tools/check_project_id.py',
          '--flavor',
          'prod',
        ]);
        expect(result.exitCode, isNot(0));
        expect(result.stdout.toString(), contains('F2-T50 FALLO: no existe'));
        expect(
          File('android/app/src/prod/google-services.json').existsSync(),
          isFalse,
          reason: 'el JSON prod no existe hasta F6 (F2-T49)',
        );
      },
    );
  });
}
