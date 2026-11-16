# Tuki Speak Flutter

Reconstrucción nativa Android de **Tuki Speak** con Flutter/Dart (widgets nativos, cero WebView). La PWA actual sigue independiente y funcionando igual.

**Estado: Fase 0 (F0).** Base compilable, probada y navegable, con el contenido completo cargado desde JSON. Sin Firebase, sin Auth, sin lecciones jugables (eso es F1). Esta rama (`feat/f0`) es la PR de F0, **sin fusionar** — pendiente de revisión y validación física en el HONOR 200 Pro.

- Versión: `0.1.0+1` · `applicationId`: `com.tuki.tukispeak` · `minSdk`: 28 · `compileSdk`/`targetSdk`: 36
- Flutter 3.50.0 / Dart 3.14.0 (fijados exactos; se re-verifican al iniciar cada fase)
- Gestión de estado: Bloc + Cubit (decisión D-01)

## Qué contiene F0

- Estructura limpia por feature (`lib/` con `app/`, `core/` y `features/` en `data/domain/presentation`).
- Navegación: Inicio, Aprender, Tutor IA (destino «Próximamente», sin chat falso) y Perfil.
- Contenido completo exportado a JSON (`assets/content/course.json`, `contentVersion: 1`): 17 unidades, 50 lecciones, 12 historias, 8 episodios de Radio, 101 modismos, 76 preguntas quiz. Sin `TC_BANK` (excluido del MVP, D-07).
- Tema visual Liquid Glass; textos de UI en español es-419 (`lib/l10n/es_419.dart`).
- `AppFailure` sellado + mapeo de errores; configuración por entorno con `--dart-define` (`ENV`, `API_BASE_URL`, `USE_SHARED_API`).
- Modelos de dominio puros y testeados: desbloqueo, cola de ejercicios, XP/monedas, SM-2 (variante propia) y `mergeStates` (contrato de progreso D-05, portado exacto de la PWA).
- `LessonBloc` solo como esqueleto (estados/eventos sellados, sin ejercicios): la lección jugable es F1.
- CI: workflow de APK debug (`.github/workflows/build-apk.yml`).

## Cómo compilar y probar

```sh
flutter pub get
flutter run --dart-define=ENV=dev        # en dispositivo/emulador
flutter analyze                          # 0 issues (puerta de CI)
flutter test                             # 165 tests en verde
flutter test --coverage                  # cobertura domain/ ≥80 % (medida: 85,2 %)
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
- `TUKI-FLUTTER-F0-STATUS.md` — estado de implementación por subtarea.
- `tuki-speak-flutter-build-apk.yml` — workflow CI exacto.

## Decisiones y pendientes

- **C-6 pendiente de confirmación:** puntuación de voz en dispositivo para F1 (`speech_to_text`, umbral 75, modo escucha; Azure para F3). F0 no tiene voz.
- F1 local-first; sincronización en nube desde F2 (Firebase, proyecto dev separado, flavors).
- AAB, firma y Play Store reservados para F6.
- La cuota de Azure (100 vs 300) está diferida a F3 (D-06): no se toca nada de Azure/Vercel.
- Repositorio privado; CI Free: 2.000 min/mes + 500 MB (un run de ~5 min ≈ 0,25 % de la cuota).
