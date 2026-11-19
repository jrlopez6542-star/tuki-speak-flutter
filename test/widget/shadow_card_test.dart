// F1-T22 (ACCEPTANCE-001): tarjeta `shadow` — escuchar 1–2 veces,
// imitar y puntuar como voz (mismo renderer que `speak`, con título
// y pista propios de shadowing).

import 'package:flutter_test/flutter_test.dart';
import 'package:tukispeak/features/learn/data/content_repository.dart';
import 'package:tukispeak/features/lesson/domain/exercise.dart';
import 'package:tukispeak/l10n/es_419.dart';

import '../test_helpers.dart';
import 'lesson_test_driver.dart';

void main() {
  late CourseContent realContent;

  setUpAll(() async {
    realContent = await loadRealContent();
  });

  Future<LessonWidgetDriver> startAtShadow(
    WidgetTester tester, {
    bool initializeResult = true,
  }) async {
    final driver = LessonWidgetDriver(initializeResult: initializeResult);
    addTearDown(() async => driver.bloc.close());
    await driver.start(tester, realContent);
    await driver.driveToKind(tester, ExerciseKind.shadow);
    return driver;
  }

  testWidgets('F1-T22: título y pista de shadowing, objetivo visible', (
    tester,
  ) async {
    final driver = await startAtShadow(tester);

    expect(find.text(Es419.speakShadowTitle), findsOneWidget);
    expect(find.text(Es419.speakShadowHeader), findsOneWidget);
    expect(find.text(Es419.speakShadowHint), findsOneWidget);
    expect(find.text(Es419.speakShadowListenHint), findsOneWidget);
    // La frase es `sents[2]` del contenido BARAJADO: se lee del
    // ejercicio, no se fija la tercera original.
    final target = driver.currentExercise.data['text'] as String;
    for (final word in target.split(RegExp(r'\s+'))) {
      expect(find.text(word), findsOneWidget);
    }
    // FIX-VOZ-001 (mic manual): al presentar, el mic está en reposo.
    expect(find.text(Es419.speakMicTap), findsOneWidget);
    expect(find.text(Es419.speechListening), findsNothing);
  });

  testWidgets('F1-T22: imitar y puntuar → Continuar llega al último quiz', (
    tester,
  ) async {
    final driver = await startAtShadow(tester);
    final target = driver.currentExercise.data['text'] as String;

    await driver.speakDeliver(tester, target);

    expect(find.text(Es419.speakScorePct(100)), findsOneWidget);
    expect(find.text(Es419.speakBestAttempt(100, 1)), findsOneWidget);
    expect(find.text(Es419.speakContinue), findsOneWidget);

    await driver.speakContinue(tester);
    expect(driver.currentExercise.kind, ExerciseKind.quiz);
  });

  testWidgets('F1-T22: en modo escucha avanza sin puntaje', (tester) async {
    final driver = await startAtShadow(tester, initializeResult: false);

    expect(find.text(Es419.speechNoPermTitle), findsOneWidget);
    expect(find.text(Es419.speechContinueWithoutMic), findsOneWidget);

    await tester.tap(find.text(Es419.speechContinueWithoutMic));
    await tester.pumpAndSettle();
    expect(driver.currentExercise.kind, ExerciseKind.quiz);
    expect(driver.progress.state.hearts, 5);
  });
}
