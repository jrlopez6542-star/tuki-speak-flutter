// F1-T21 (ACCEPTANCE-001): tarjeta `order` — fichas en orden + 2
// distractores; distractor = fallo; frase exacta exigida.

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Feedback;
import 'package:tukispeak/features/learn/data/content_repository.dart';
import 'package:tukispeak/features/lesson/domain/exercise.dart';
import 'package:tukispeak/l10n/es_419.dart';

import '../test_helpers.dart';
import 'lesson_test_driver.dart';

/// Textos de las fichas visibles (banco + línea de respuesta).
List<String> tileTexts(WidgetTester tester) {
  return tester
      .widgetList<OutlinedButton>(find.byType(OutlinedButton))
      .map((button) => (button.child as Text).data!)
      .toList();
}

void main() {
  late CourseContent realContent;

  setUpAll(() async {
    realContent = await loadRealContent();
  });

  Future<LessonWidgetDriver> startAtOrder(WidgetTester tester) async {
    final driver = LessonWidgetDriver();
    addTearDown(() async => driver.bloc.close());
    await driver.start(tester, realContent);
    await driver.driveToKind(tester, ExerciseKind.order);
    return driver;
  }

  testWidgets('F1-T21: fichas objetivo + 2 distractores', (tester) async {
    final driver = await startAtOrder(tester);
    final target = LessonWidgetDriver.orderWords(driver.currentExercise);

    final tiles = tileTexts(tester);
    // La frase objetivo tiene `target.length` palabras (3–5 según el
    // barajado) + 2 distractores.
    expect(tiles.length, target.length + 2);
    for (final word in target) {
      expect(tiles, contains(word));
    }
    // Exactamente 2 fichas no son de la frase objetivo.
    final distractors = tiles.toSet().difference(target.toSet());
    expect(distractors.length, 2);
    expect(find.text(Es419.orderEmpty), findsOneWidget);
  });

  testWidgets('F1-T21: orden correcto → feedback correcto', (tester) async {
    final driver = await startAtOrder(tester);
    final target = LessonWidgetDriver.orderWords(driver.currentExercise);

    for (final word in target) {
      await tester.tap(find.text(word));
      await tester.pump();
    }
    await tester.tap(find.text(Es419.lessonCheck));
    await tester.pumpAndSettle();

    expect(find.text(Es419.feedbackCorrect), findsOneWidget);
    expect(find.text(Es419.lessonHearts(5)), findsOneWidget);
  });

  testWidgets('F1-T21: distractor en la selección = fallo', (tester) async {
    final driver = await startAtOrder(tester);
    final target = LessonWidgetDriver.orderWords(driver.currentExercise);
    final distractors = tileTexts(tester)
        .toSet()
        .difference(target.toSet())
        .toList();

    await tester.tap(find.text(distractors.first));
    await tester.pump();
    for (final word in target) {
      await tester.tap(find.text(word));
      await tester.pump();
    }
    await tester.tap(find.text(Es419.lessonCheck));
    await tester.pumpAndSettle();

    expect(find.text(Es419.feedbackIncorrect), findsOneWidget);
    expect(find.text(Es419.feedbackRequeued), findsOneWidget);
    expect(find.text(Es419.lessonHearts(4)), findsOneWidget);
  });

  testWidgets('F1-T21: tocar una ficha elegida la devuelve al banco', (
    tester,
  ) async {
    final driver = await startAtOrder(tester);
    final target = LessonWidgetDriver.orderWords(driver.currentExercise);

    await tester.tap(find.text(target.first));
    await tester.pump();
    expect(find.text(Es419.orderEmpty), findsNothing);

    await tester.tap(find.text(target.first));
    await tester.pump();
    expect(find.text(Es419.orderEmpty), findsOneWidget);
    // Sin selección, «Comprobar» está deshabilitado.
    final check = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, Es419.lessonCheck),
    );
    expect(check.onPressed, isNull);
  });

  testWidgets('F1-T21: 🔊 lee la frase a 0.9 y 🐢 a 0.54', (tester) async {
    final driver = await startAtOrder(tester);
    final text = driver.currentExercise.data['text'] as String;

    await tester.tap(find.byTooltip(Es419.lessonListen));
    await tester.pump();
    await tester.tap(find.byTooltip(Es419.lessonListenSlow));
    await tester.pump();

    // El habla del modelo pasa por la caché, no por el TTS en vivo.
    expect(driver.cache.speaks, [
      (text: text, language: 'en-US', rate: 0.9),
      // FIX-VOZ-001 (cierre): lenta 0.54 (0.9 × 0.6).
      (text: text, language: 'en-US', rate: 0.54),
    ]);
    expect(driver.tts.speaks, isEmpty);
  });
}
