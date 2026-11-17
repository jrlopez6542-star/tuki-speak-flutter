// F1-T28/T29 (ACCEPTANCE-001): configuración Android y ausencia de
// secretos (inspección estática, sin Flutter).
//
// Los tests corren con cwd = raíz del proyecto (precedente:
// `test/widget/lesson_texts_test.dart`, `finish_lesson_test.dart`),
// así que los archivos se leen con `File()` relativo. Si un archivo
// no se puede leer, el test FALLA (no se presenta una verificación
// inexistente como aprobada).

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String readProjectFile(String path) {
  final file = File(path);
  expect(file.existsSync(), isTrue, reason: 'falta $path');
  return file.readAsStringSync();
}

void main() {
  group('F1-T28: configuración Android', () {
    late String gradle;
    late String manifest;
    late String pubspec;

    setUpAll(() {
      gradle = readProjectFile('android/app/build.gradle.kts');
      manifest = readProjectFile('android/app/src/main/AndroidManifest.xml');
      pubspec = readProjectFile('pubspec.yaml');
    });

    test('namespace, applicationId y minSdk (F1-D-08)', () {
      expect(gradle, contains('namespace = "com.tuki.tukispeak"'));
      expect(gradle, contains('applicationId = "com.tuki.tukispeak"'));
      expect(gradle, contains('minSdk = 28'));
    });

    test('permisos de voz y visibilidad del reconocedor', () {
      expect(
        manifest,
        contains('android.permission.RECORD_AUDIO'),
        reason: 'sin RECORD_AUDIO el reconocimiento no arranca',
      );
      expect(manifest, contains('android.permission.INTERNET'));
      expect(manifest, contains('android.permission.BLUETOOTH'));
      expect(manifest, contains('android.permission.BLUETOOTH_ADMIN'));
      expect(manifest, contains('android.permission.BLUETOOTH_CONNECT'));
      expect(
        manifest,
        contains('android.speech.RecognitionService'),
        reason:
            'sin <queries> de RecognitionService (targetSdk >= 30) '
            'el sistema no ve el servicio de reconocimiento',
      );
    });

    test('versión 0.2.0+1', () {
      expect(pubspec, contains('version: 0.2.0+1'));
    });
  });

  group('F1-T29: sin Firebase ni secretos literales', () {
    test('sin dependencias Firebase en pubspec.yaml ni pubspec.lock', () {
      final pubspec = readProjectFile('pubspec.yaml');
      final lock = readProjectFile('pubspec.lock');
      expect(pubspec, isNot(contains('firebase_')));
      expect(lock, isNot(contains('firebase_')));
    });

    test('sin patrones de secreto en los archivos versionables leídos', () {
      // Solo los archivos que este test lee (pubspec, Gradle,
      // manifest): los nombres de claves de ajustes de la PWA (sin
      // valores) viven en lib/ y NO son secretos, así que no se
      // escanean aquí.
      final files = <String, String>{
        'pubspec.yaml': readProjectFile('pubspec.yaml'),
        'android/app/build.gradle.kts': readProjectFile(
          'android/app/build.gradle.kts',
        ),
        'android/app/src/main/AndroidManifest.xml': readProjectFile(
          'android/app/src/main/AndroidManifest.xml',
        ),
      };
      // Patrones de valor secreto literal (no nombres de campos):
      // prefijo de clave OpenAI, prefijo de clave de acceso AWS,
      // clave privada PEM, clave de API con valor asignado y URL con
      // credenciales incrustadas.
      final secretPatterns = <RegExp>[
        RegExp(r'sk-[A-Za-z0-9]{8,}'),
        RegExp(r'AKIA[0-9A-Z]{16}'),
        RegExp(r'BEGIN (RSA |OPENSSH )?PRIVATE KEY'),
        RegExp('api_key\\s*[:=]\\s*[\'"][^\'"]+[\'"]', caseSensitive: false),
        RegExp(r'https?://[^\s/:]+:[^\s/@]+@'),
      ];
      for (final entry in files.entries) {
        for (final pattern in secretPatterns) {
          expect(
            pattern.hasMatch(entry.value),
            isFalse,
            reason: 'posible secreto (${pattern.pattern}) en ${entry.key}',
          );
        }
      }
    });
  });
}
