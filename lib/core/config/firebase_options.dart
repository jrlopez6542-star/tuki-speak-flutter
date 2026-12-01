// Opciones de Firebase para Android (F2-2, transcrito a mano).
//
// Generado desde `android/app/src/dev/google-services.json` (proyecto
// dev `tuki-speak-dev`); sin `flutterfire configure` porque el agente no
// tiene sesión Firebase. La `apiKey` de Firebase es un identificador del
// proyecto (la protección real son las reglas + SHA-1), no un secreto
// (F2-D-02: el JSON dev se commitea en el repo).
// Solo Android: esta app no tiene destino iOS/web en F2.

import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;

/// Opciones de Firebase del flavor activo (solo Android en F2).
class DefaultFirebaseOptions {
  const DefaultFirebaseOptions._();

  static FirebaseOptions get currentPlatform {
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
      case TargetPlatform.macOS:
      case TargetPlatform.windows:
      case TargetPlatform.linux:
      case TargetPlatform.fuchsia:
        throw UnsupportedError(
          'DefaultFirebaseOptions no está configurado para '
          '$defaultTargetPlatform (solo Android en F2).',
        );
    }
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyAXb1cVZpsBBXVjfZhrxoz7cRq3jFT_T88',
    appId: '1:112839642563:android:19c68914a95cb2eda5c176',
    messagingSenderId: '112839642563',
    projectId: 'tuki-speak-dev',
    storageBucket: 'tuki-speak-dev.firebasestorage.app',
  );
}
