// F1-T18 (ACCEPTANCE-001): tarjeta `learn` — muestra `expl`, `mouth`,
// `pairLabels` y ejemplos con 🔊/🐢; «¡Entendido!» avanza.

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Feedback;
import 'package:tukispeak/features/lesson/domain/exercise.dart';
import 'package:tukispeak/features/learn/data/content_repository.dart';
import 'package:tukispeak/features/lesson/presentation/lesson_bloc.dart';
import 'package:tukispeak/l10n/es_419.dart';

import '../test_helpers.dart';
import 'lesson_test_driver.dart';

void main() {
  late CourseContent realContent;

  setUpAll(() async {
    realContent = await loadRealContent();
  });

  testWidgets('F1-T18: muestra expl, boca, pares y ejemplos', (tester) async {
    final driver = LessonWidgetDriver();
    addTearDown(() async => driver.bloc.close());
    await driver.start(tester, realContent);

    final lesson = realContent.lessonById('novice-greetings')!;
    expect(find.text(lesson.expl!), findsOneWidget);
    expect(find.textContaining(Es419.lessonMouthLabel), findsOneWidget);
    expect(find.textContaining(lesson.mouth!), findsOneWidget);
    expect(find.text(lesson.pairLabels!.join(' · ')), findsOneWidget);
    expect(find.text(Es419.lessonExamplesTitle), findsOneWidget);
    for (final pair in lesson.ex!) {
      expect(find.text(pair[0]), findsOneWidget);
      expect(find.text(pair[1]), findsOneWidget);
    }
    expect(find.byTooltip(Es419.lessonListen), findsNWidgets(6));
    expect(find.byTooltip(Es419.lessonListenSlow), findsNWidgets(6));
  });

  testWidgets('F1-T18: 🔊 lee a 0.9 y 🐢 a 0.54 (botón lenta audible)', (
    tester,
  ) async {
    final driver = LessonWidgetDriver();
    addTearDown(() async => driver.bloc.close());
    await driver.start(tester, realContent);

    final helloCard = find.ancestor(
      of: find.text('hello'),
      matching: find.byType(Card),
    );
    await tester.tap(
      find.descendant(
        of: helloCard,
        matching: find.byTooltip(Es419.lessonListen),
      ),
    );
    await tester.pump();
    await tester.tap(
      find.descendant(
        of: helloCard,
        matching: find.byTooltip(Es419.lessonListenSlow),
      ),
    );
    await tester.pump();

    // El habla del modelo pasa por la caché, no por el TTS en vivo.
    expect(driver.cache.speaks, [
      (text: 'hello', language: 'en-US', rate: 0.9),
      // FIX-VOZ-001 (cierre): lenta 0.54 (0.9 × 0.6).
      (text: 'hello', language: 'en-US', rate: 0.54),
    ]);
    expect(driver.tts.speaks, isEmpty);
  });

  testWidgets('F1-T18: «¡Entendido!» avanza al quiz (barra 1 de 10)', (
    tester,
  ) async {
    final driver = LessonWidgetDriver();
    addTearDown(() async => driver.bloc.close());
    await driver.start(tester, realContent);

    await driver.tapUnderstood(tester);

    expect(driver.bloc.state, isA<ExercisePresented>());
    expect(driver.currentExercise.kind, ExerciseKind.quiz);
    expect(find.text(Es419.lessonProgress(1, 10)), findsOneWidget);
  });
}
