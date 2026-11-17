// F1-T19 (ACCEPTANCE-001): tarjeta `quiz` — 3 opciones barajadas,
// selección, feedback correcto/incorrecto; el fallo reencola (visible
// en la barra: `done` no avanza, −1 vida).

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Feedback;
import 'package:tukispeak/features/learn/data/content_repository.dart';
import 'package:tukispeak/features/lesson/presentation/widgets/quiz_card.dart';
import 'package:tukispeak/l10n/es_419.dart';

import '../test_helpers.dart';
import 'lesson_test_driver.dart';

void main() {
  late CourseContent realContent;

  setUpAll(() async {
    realContent = await loadRealContent();
  });

  Future<LessonWidgetDriver> startAtQuiz(WidgetTester tester) async {
    final driver = LessonWidgetDriver();
    addTearDown(() async => driver.bloc.close());
    await driver.start(tester, realContent);
    await driver.tapUnderstood(tester);
    return driver;
  }

  testWidgets('F1-T19: muestra las 3 opciones; Comprobar exige selección', (
    tester,
  ) async {
    final driver = await startAtQuiz(tester);
    final data = quizDataOf(driver.currentExercise);

    expect(data.options.length, 3);
    for (final option in data.options) {
      expect(find.text(option), findsOneWidget);
    }
    // Sin selección, «Comprobar» está deshabilitado.
    final check = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, Es419.lessonCheck),
    );
    expect(check.onPressed, isNull);

    await tester.tap(find.text(data.options[0]));
    await tester.pump();
    final checkEnabled = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, Es419.lessonCheck),
    );
    expect(checkEnabled.onPressed, isNotNull);
  });

  testWidgets('F1-T19: acierto → feedback correcto, sin perder vidas', (
    tester,
  ) async {
    final driver = await startAtQuiz(tester);
    final data = quizDataOf(driver.currentExercise);

    await tester.tap(find.text(data.options[data.answer]));
    await tester.pump();
    await tester.tap(find.text(Es419.lessonCheck));
    await tester.pumpAndSettle();

    expect(find.text(Es419.feedbackCorrect), findsOneWidget);
    expect(
      find.text(Es419.feedbackAnswer(data.options[data.answer])),
      findsOneWidget,
    );
    expect(find.text(Es419.lessonHearts(5)), findsOneWidget);
    expect(find.text(Es419.lessonProgress(2, 10)), findsOneWidget);
    expect(find.text(Es419.feedbackRequeued), findsNothing);
  });

  testWidgets(
    'F1-T19: fallo → feedback incorrecto, reencola visible, −1 vida',
    (tester) async {
      final driver = await startAtQuiz(tester);
      final data = quizDataOf(driver.currentExercise);
      final wrong = (data.answer + 1) % data.options.length;

      await tester.tap(find.text(data.options[wrong]));
      await tester.pump();
      await tester.tap(find.text(Es419.lessonCheck));
      await tester.pumpAndSettle();

      expect(find.text(Es419.feedbackIncorrect), findsOneWidget);
      expect(find.text(Es419.feedbackRequeued), findsOneWidget);
      expect(
        find.text(Es419.feedbackAnswer(data.options[data.answer])),
        findsOneWidget,
      );
      // La barra no avanza (el ejercicio vuelve al final de la cola)
      // y se pierde una vida.
      expect(find.text(Es419.lessonProgress(1, 10)), findsOneWidget);
      expect(find.text(Es419.lessonHearts(4)), findsOneWidget);
      expect(driver.progress.state.hearts, 4);
    },
  );

  testWidgets('F1-T19: 🔊 lee el `say` a 0.9 y 🐢 a 0.54', (tester) async {
    final driver = await startAtQuiz(tester);
    final data = quizDataOf(driver.currentExercise);

    await tester.tap(find.byTooltip(Es419.lessonListen));
    await tester.pump();
    await tester.tap(find.byTooltip(Es419.lessonListenSlow));
    await tester.pump();

    // El habla del modelo pasa por la caché, no por el TTS en vivo.
    expect(driver.cache.speaks, [
      (text: data.say, language: 'en-US', rate: 0.9),
      // FIX-VOZ-001 (cierre): lenta 0.54 (0.9 × 0.6).
      (text: data.say, language: 'en-US', rate: 0.54),
    ]);
    expect(driver.tts.speaks, isEmpty);
  });
}
