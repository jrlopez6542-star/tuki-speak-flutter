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

    test('versión 0.3.0+1', () {
      expect(pubspec, contains('version: 0.3.0+1'));
    });
  });

  group('F2-T51: Firebase presente, sin Azure/Vercel ni secretos', () {
    test('dependencias FlutterFire en pubspec.yaml con pins exactos', () {
      final pubspec = readProjectFile('pubspec.yaml');
      expect(pubspec, contains('firebase_core: 5.2.0'));
      expect(pubspec, contains('firebase_auth: 7.1.0'));
      expect(pubspec, contains('cloud_firestore: 7.2.0'));
      expect(pubspec, contains('google_sign_in: 7.2.0'));
      expect(pubspec, contains('sqflite: 2.4.6'));
      expect(pubspec, contains('connectivity_plus: 7.3.2'));
    });

    test('sin paquetes Azure/Vercel ni secretos en pubspec.yaml', () {
      final pubspec = readProjectFile('pubspec.yaml');
      expect(pubspec, isNot(contains('azure')));
      expect(pubspec, isNot(contains('vercel')));
      expect(pubspec, isNot(contains('firebase_app_check')));
      expect(pubspec, isNot(contains('firebase_crashlytics')));
      expect(pubspec, isNot(contains('firebase_analytics')));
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

  group('F2-T49: flavors dev/prod + google-services.json (F2-2)', () {
    test('flavors dev/prod con applicationIdSuffix .dev', () {
      final gradle = readProjectFile('android/app/build.gradle.kts');
      expect(gradle, contains('flavorDimensions'));
      expect(gradle, contains('create("dev")'));
      expect(gradle, contains('applicationIdSuffix = ".dev"'));
      expect(gradle, contains('create("prod")'));
      expect(
        gradle,
        contains('id("com.google.gms.google-services")'),
        reason: 'sin el plugin, el JSON del flavor no se aplica',
      );
    });

    test('nombre visible distinto por flavor', () {
      final manifest = readProjectFile(
        'android/app/src/main/AndroidManifest.xml',
      );
      expect(
        manifest,
        contains('android:label="@string/app_name"'),
        reason: 'el nombre debe venir del recurso por flavor',
      );
      expect(
        readProjectFile('android/app/src/main/res/values/strings.xml'),
        contains('<string name="app_name">tukispeak</string>'),
      );
      expect(
        readProjectFile('android/app/src/dev/res/values/strings.xml'),
        contains('<string name="app_name">Tuki Dev</string>'),
      );
    });

    test('icono dev distinto del icono principal', () {
      for (final d in ['mdpi', 'hdpi', 'xhdpi', 'xxhdpi', 'xxxhdpi']) {
        final mainIcon = File(
          'android/app/src/main/res/mipmap-$d/ic_launcher.png',
        );
        final devIcon = File(
          'android/app/src/dev/res/mipmap-$d/ic_launcher.png',
        );
        expect(devIcon.existsSync(), isTrue, reason: 'falta icono dev $d');
        expect(
          devIcon.readAsBytesSync(),
          isNot(mainIcon.readAsBytesSync()),
          reason: 'el icono dev $d es byte-idéntico al principal',
        );
      }
    });

    test('google-services.json dev con project_id tuki-speak-dev', () {
      final json = readProjectFile('android/app/src/dev/google-services.json');
      expect(json, contains('"project_id":"tuki-speak-dev"'));
      expect(json, contains('"package_name":"com.tuki.tukispeak.dev"'));
      expect(
        readProjectFile('lib/core/config/firebase_options.dart'),
        contains("projectId: 'tuki-speak-dev'"),
      );
    });

    test('google-services.json prod NO existe en F2', () {
      expect(
        File('android/app/src/prod/google-services.json').existsSync(),
        isFalse,
        reason:
            'el JSON prod no existe hasta F6; un build --flavor prod '
            'debe fallar explícito (PLAN-001 §B.7)',
      );
    });

    test('keystore compartido cableado en Gradle (F2-D-03)', () {
      final gradle = readProjectFile('android/app/build.gradle.kts');
      expect(gradle, contains('debug.keystore.path'));
      expect(gradle, contains('androiddebugkey'));
    });
  });
}
