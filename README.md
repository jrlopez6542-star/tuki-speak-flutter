# Tuki Speak Flutter

Reconstrucción nativa Android de **Tuki Speak** con Flutter/Dart (widgets nativos, cero WebView). La PWA actual sigue independiente y funcionando igual.

**Estado: Fase 2 (F2, en curso).** Auth + sync contra Firebase dev, repaso SRS, gamificación visible y persistencia `sqflite` con migración sin pérdida. Base F1 fusionada en `main` (`63dd9353`). Esta rama (`feat/f2`) es la PR de F2, **sin fusionar**. Sin Azure, sin Tutor IA, sin AAB (F3–F6).

- Versión: `0.3.0+1` · `applicationId`: `com.tuki.tukispeak` · `minSdk`: 28 · `compileSdk`/`targetSdk`: 36
- Flutter 3.50.0 / Dart 3.14.0 (fijados exactos; se re-verifican al iniciar cada fase)
- Gestión de estado: Bloc + Cubit (decisión D-01)

## Qué contiene F1

- Todo lo de F0 (base compilable, probada y navegable; contenido completo en JSON; navegación; Liquid Glass; `AppFailure`; config `--dart-define`; modelos de dominio puros).
- Lección `novice-greetings` jugable: motor de lección completo (`LessonBloc` + `lesson_engine.dart`), 5 widgets de ejercicio (`learn`, `quiz`, `speak`, `order`, `shadow`), voz online (`speech_to_text` 7.5.0, umbral 75, modo escucha) + caché de audio de voz (`VoiceAudioCache`, clave texto+voz+rate, `just_audio` + `path_provider`), TTS del dispositivo (`flutter_tts`, en-US, rate 0.9/0.54), persistencia local (`SharedPreferences`, clave `tuki_flutter.v1`), victoria con XP/monedas exactos de la PWA.

## Cómo compilar y probar

```sh
flutter pub get
flutter run --dart-define=ENV=dev        # en dispositivo/emulador
flutter analyze                          # 0 issues (puerta de CI)
flutter test                             # 388 tests en verde
flutter test --coverage                  # cobertura domain/ ≥80 % (medida: 87,5 %)
flutter test -d flutter-tester integration_test/app_smoke_test.dart
```

## CI

Cada push a `main` y cada PR ejecuta `.github/workflows/build-apk.yml`: `dart format`, `flutter analyze`, `flutter test --coverage` (puerta: cobertura `domain/` ≥80 %), smoke de integración, `flutter build apk --debug` y publicación del artefacto `app-debug-apk` (retención 7 días).

**Nota:** el workflow lo creó Jonathan a mano en GitHub (la App de GitHub no puede escribir `.github/workflows/`, 403 verificado). El YAML exacto vive en la documentación de planificación (`tuki-speak-flutter-build-apk.yml`).

**Binarios:** los 13 archivos binarios (7 imágenes Tuki, 5 `ic_launcher.png`, `gradle-wrapper.jar`) NO están en el repo — la subida no acepta binarios. El workflow los restaura desde sus fuentes oficiales y verifica los SHA-256 de las imágenes Tuki. En local, `flutter create` ya los generó.

## Documentación de planificación

Los documentos de F0 viven fuera del repo, en `~/workspace/tuki-flutter-poc/`:

- `TUKI-FLUTTER-PREFLIGHT-001.md` (+ adenda) — auditoría previa a F0, veredicto: apto con correcciones.
- `TUKI-FLUTTER-DECISIONS-001.md` — las 8 decisiones aprobadas (D-01…D-08) y correcciones C-1…C-6.
- `TUKI-FLUTTER-F0-PLAN-001.md` — plan técnico detallado de F0.
- `TUKI-FLUTTER-F0-ACCEPTANCE-001.md` — matriz de pruebas (F0-T01…T24 + F0-P01…P04).
- `TUKI-FLUTTER-F0-DEPENDENCIES-001.md` — matriz de dependencias justificadas.
- `TUKI-FLUTTER-F0-RISKS-001.md` — riesgos (R-F0-01…18) y decisiones pendientes.
- `TUKI-FLUTTER-F1-PLAN-001.md` — plan técnico detallado de F1 (aprobado como documento 2026-11-16).
- `TUKI-FLUTTER-F1-ACCEPTANCE-001.md` — matriz de pruebas (F1-T01…T30 + F1-P01…P07).
- `TUKI-FLUTTER-F1-DEPENDENCIES-001.md` — matriz de dependencias justificadas.
- `TUKI-FLUTTER-F1-RISKS-001.md` — riesgos (R-F1-01…23) y decisiones F1-D-01…11.
- `TUKI-FLUTTER-F1-STATUS.md` — estado de implementación por subtarea.
- `TUKI-FLUTTER-F0-STATUS.md` — estado de implementación de F0 (cerrada).
- `tuki-speak-flutter-build-apk.yml` — workflow CI exacto.

## Decisiones y pendientes

- **C-6 modificada por Jonathan (2026-11-16 ~23:05):** puntuación de voz para F1 con reconocimiento **online** — sin modo offline (`speech_to_text`, umbral 75, modo escucha; Azure para F3) — + caché de audio de voz (clave texto+voz+rate). F0 no tiene voz.
- F1 local-first; sincronización en nube desde F2 (Firebase, proyecto dev separado, flavors).
- AAB, firma y Play Store reservados para F6.
- La cuota de Azure (100 vs 300) está diferida a F3 (D-06): no se toca nada de Azure/Vercel.
- Repositorio privado; CI Free: 2.000 min/mes + 500 MB (un run de ~5 min ≈ 0,25 % de la cuota).
