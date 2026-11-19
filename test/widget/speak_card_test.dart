// F1-T20 (ACCEPTANCE-001): tarjeta `speak` — micrófono con estados
// (escuchando / resultado), colores por palabra, «Repetir» /
// «Continuar» / «Saltar», modo escucha sin permiso y panel «No te
// escuché». El botón lenta (🐢, rate 0.54) también se verifica aquí.

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Feedback;
import 'package:tukispeak/features/learn/data/content_repository.dart';
import 'package:tukispeak/core/audio/score_speech.dart';
import 'package:tukispeak/core/audio/speech_service.dart';
import 'package:tukispeak/core/theme/tuki_theme.dart';
import 'package:tukispeak/features/lesson/domain/exercise.dart';
import 'package:tukispeak/l10n/es_419.dart';

import '../test_helpers.dart';
import 'lesson_test_driver.dart';

/// Color de la primera palabra del objetivo puntuado.
Color? firstWordColor(WidgetTester tester) {
  final rich = tester.widget<RichText>(
    find.byKey(const ValueKey('speak-target-words')),
  );
  final span = rich.text as TextSpan;
  final first = span.children!.first as TextSpan;
  return first.style?.color;
}

void main() {
  late CourseContent realContent;

  setUpAll(() async {
    realContent = await loadRealContent();
  });

  Future<LessonWidgetDriver> startAtSpeak(
    WidgetTester tester, {
    bool initializeResult = true,
  }) async {
    final driver = LessonWidgetDriver(initializeResult: initializeResult);
    addTearDown(() async => driver.bloc.close());
    await driver.start(tester, realContent);
    await driver.driveToKind(tester, ExerciseKind.speak);
    return driver;
  }

  testWidgets('F1-T20: al presentar, mic en reposo; tocar arranca la escucha', (
    tester,
  ) async {
    final driver = await startAtSpeak(tester);

    // FIX-VOZ-001 (mic manual): al presentar no se escucha sola.
    expect(find.text(Es419.speakMicTap), findsOneWidget);
    expect(find.text(Es419.speechListening), findsNothing);
    expect(find.text(Es419.speechSkip), findsOneWidget);
    expect(driver.fake.listenCalls, 0);
    expect(driver.currentExercise.data['text'], isNotEmpty);

    await tester.tap(find.text(Es419.speakMicTap));
    await tester.pumpAndSettle();
    expect(find.text(Es419.speechListening), findsOneWidget);
    expect(find.text(Es419.speakMicStop), findsOneWidget);
    expect(driver.fake.listenCalls, 1);
  });

  testWidgets('F1-T20: intento correcto → 100%, verde, Repetir/Continuar', (
    tester,
  ) async {
    final driver = await startAtSpeak(tester);
    final target = driver.currentExercise.data['text'] as String;

    await driver.speakDeliver(tester, target);

    expect(find.text(Es419.speakScorePct(100)), findsOneWidget);
    expect(find.text(Es419.speakBestAttempt(100, 1)), findsOneWidget);
    expect(find.text(Es419.speakHeard(target)), findsOneWidget);
    expect(find.text(Es419.speakPassGreat), findsOneWidget);
    expect(firstWordColor(tester), TukiColors.green);
    expect(find.text(Es419.speakRepeat), findsOneWidget);
    expect(find.text(Es419.speakContinue), findsOneWidget);
    expect(driver.progress.state.hearts, 5);
  });

  testWidgets('F1-T20: «Repetir» vuelve a escuchar y suma el intento', (
    tester,
  ) async {
    final driver = await startAtSpeak(tester);
    final target = driver.currentExercise.data['text'] as String;

    await driver.speakDeliver(tester, target);
    await tester.tap(find.text(Es419.speakRepeat));
    await tester.pumpAndSettle();

    expect(find.text(Es419.speechListening), findsOneWidget);
    expect(driver.fake.listenCalls, 2);
    await driver.speakDeliver(tester, target);
    expect(find.text(Es419.speakBestAttempt(100, 2)), findsOneWidget);
  });

  testWidgets('F1-T20: intento flojo → rojo, «Casi», Continuar avanza', (
    tester,
  ) async {
    final driver = await startAtSpeak(tester);
    final target = driver.currentExercise.data['text'] as String;
    final expected = scoreSpeech(target, [
      const SpeechAlternative(transcript: 'zzz zzz'),
    ]).pct;

    await driver.speakDeliver(tester, 'zzz zzz');

    expect(find.text(Es419.speakScorePct(expected)), findsOneWidget);
    expect(find.text(Es419.speakFailTitle), findsOneWidget);
    expect(firstWordColor(tester), TukiColors.red);
    expect(find.text(Es419.speakRepeatWords), findsOneWidget);

    await driver.speakContinue(tester);
    expect(driver.currentExercise.kind, ExerciseKind.quiz);
  });

  testWidgets('F1-T20: «Saltar» avanza sin puntuar', (tester) async {
    final driver = await startAtSpeak(tester);

    await driver.speakSkip(tester);

    expect(driver.currentExercise.kind, ExerciseKind.quiz);
    expect(driver.progress.state.hearts, 5);
  });

  testWidgets('F1-T20: micrófono arranca, para y vuelve con el toque', (
    tester,
  ) async {
    final driver = await startAtSpeak(tester);
    final target = driver.currentExercise.data['text'] as String;

    // FIX-VOZ-001 (mic manual): nace en reposo; primer toque arranca.
    expect(find.text(Es419.speakMicTap), findsOneWidget);
    await tester.tap(find.text(Es419.speakMicTap));
    await tester.pumpAndSettle();
    expect(find.text(Es419.speechListening), findsOneWidget);
    expect(find.text(Es419.speakMicStop), findsOneWidget);
    expect(driver.fake.listenCalls, 1);

    // Segundo toque = parada manual: el botón vuelve a «Toca para
    // hablar» sin error ni panel.
    await tester.tap(find.text(Es419.speakMicStop));
    await tester.pumpAndSettle();
    expect(find.text(Es419.speakMicTap), findsOneWidget);
    expect(find.text(Es419.speechListening), findsNothing);

    await tester.tap(find.text(Es419.speakMicTap));
    await tester.pumpAndSettle();
    expect(find.text(Es419.speechListening), findsOneWidget);
    expect(driver.fake.listenCalls, 3);
    await driver.speakDeliver(tester, target);
    expect(find.text(Es419.speakScorePct(100)), findsOneWidget);
  });

  testWidgets('F1-T20: 🐢 lee el objetivo a 0.54', (tester) async {
    final driver = await startAtSpeak(tester);
    final target = driver.currentExercise.data['text'] as String;

    await tester.tap(find.byTooltip(Es419.lessonListenSlow));
    await tester.pump();

    // El habla del modelo pasa por la caché, no por el TTS en vivo.
    // FIX-VOZ-001 (cierre): lenta 0.54 (0.9 × 0.6).
    expect(driver.cache.speaks, [
      (text: target, language: 'en-US', rate: 0.54),
    ]);
    expect(driver.tts.speaks, isEmpty);
  });

  testWidgets(
    'F1-T20: modo escucha sin permiso — banner, sin puntaje, avanza',
    (tester) async {
      final driver = await startAtSpeak(tester, initializeResult: false);

      expect(find.text(Es419.speechNoPermTitle), findsOneWidget);
      expect(find.text(Es419.speechNoPermBody), findsOneWidget);
      expect(find.text(Es419.speakListen), findsOneWidget);
      expect(find.text(Es419.speakSlow), findsOneWidget);
      expect(find.text(Es419.speechContinueWithoutMic), findsOneWidget);
      expect(find.text(Es419.speechSkip), findsOneWidget);
      expect(driver.fake.listenCalls, 0);

      // En modo escucha el modelo también se oye por la caché (la
      // única voz disponible): «Escuchar» a 0.9 y «Lenta» a 0.54.
      final target = driver.currentExercise.data['text'] as String;
      await tester.tap(find.text(Es419.speakListen));
      await tester.pump();
      await tester.tap(find.text(Es419.speakSlow));
      await tester.pump();
      expect(driver.cache.speaks, [
        (text: target, language: 'en-US', rate: 0.9),
        // FIX-VOZ-001 (cierre): lenta 0.54 (0.9 × 0.6).
        (text: target, language: 'en-US', rate: 0.54),
      ]);
      expect(driver.tts.speaks, isEmpty);

      await tester.tap(find.text(Es419.speechContinueWithoutMic));
      await tester.pumpAndSettle();
      expect(driver.currentExercise.kind, ExerciseKind.quiz);
      expect(driver.progress.state.hearts, 5);
    },
  );

  testWidgets('F1-T20: modo escucha — «Saltar» también avanza sin puntuar', (
    tester,
  ) async {
    final driver = await startAtSpeak(tester, initializeResult: false);

    await driver.speakSkip(tester);
    expect(driver.currentExercise.kind, ExerciseKind.quiz);
  });

  testWidgets('F1-T20: «No te escuché» — reintentar y saltar', (tester) async {
    final driver = await startAtSpeak(tester);
    final target = driver.currentExercise.data['text'] as String;

    // FIX-VOZ-001 (mic manual): arrancar la escucha antes de fallar
    // (antes arrancaba sola al presentar).
    await tester.tap(find.text(Es419.speakMicTap));
    await tester.pumpAndSettle();

    driver.fake.fail(const SpeechError(SpeechErrorKind.noSpeech));
    await tester.pumpAndSettle();

    expect(find.text(Es419.speechNoSpeechTitle), findsOneWidget);
    expect(find.text(Es419.speechNoSpeechBody), findsOneWidget);
    expect(find.text(Es419.speechRetry), findsOneWidget);
    expect(find.text(Es419.speechSkip), findsOneWidget);

    await tester.tap(find.text(Es419.speechRetry));
    await tester.pumpAndSettle();
    expect(find.text(Es419.speechListening), findsOneWidget);
    expect(driver.fake.listenCalls, 2);

    await driver.speakDeliver(tester, target);
    expect(find.text(Es419.speakScorePct(100)), findsOneWidget);
  });
}
