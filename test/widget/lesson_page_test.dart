// F1-T23 (ACCEPTANCE-001): shell de lección — barra `done/total`,
// corazones, ✕ con confirmación y descarte, victoria con XP/monedas,
// modal sin vidas — y los flujos completos por la UI.
//
// La lección se monta con `pumpApp(lessonId: ...)` (host + página
// empujada, ver `test_helpers.dart`) y se conduce con
// [LessonWidgetDriver] (toques, no eventos directos al Bloc).

import 'dart:async';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Feedback;
import 'package:mocktail/mocktail.dart';
import 'package:tukispeak/features/learn/data/content_repository.dart';
import 'package:tukispeak/features/lesson/domain/exercise.dart';
import 'package:tukispeak/features/lesson/presentation/lesson_bloc.dart';
import 'package:tukispeak/features/progress/domain/user_progress.dart';
import 'package:tukispeak/features/progress/presentation/progress_cubit.dart';
import 'package:tukispeak/l10n/es_419.dart';

import '../test_helpers.dart';
import 'lesson_test_driver.dart';

class MockContentRepository extends Mock implements ContentRepository {}

void main() {
  late CourseContent realContent;

  setUpAll(() async {
    realContent = await loadRealContent();
  });

  testWidgets('F1-T23: shell muestra barra, corazones y ✕', (tester) async {
    final driver = LessonWidgetDriver();
    addTearDown(() async => driver.bloc.close());
    await driver.start(tester, realContent);

    expect(find.text(Es419.lessonProgress(0, 10)), findsOneWidget);
    expect(find.text(Es419.lessonHearts(5)), findsOneWidget);
    expect(find.byTooltip(Es419.lessonClose), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    // Primer ejercicio: learn.
    expect(find.text(Es419.lessonUnderstood), findsOneWidget);
  });

  testWidgets('F1-T23: carga lenta muestra spinner, no pantalla en blanco', (
    tester,
  ) async {
    final repository = MockContentRepository();
    final completer = Completer<CourseContent>();
    when(() => repository.load()).thenAnswer((_) => completer.future);
    final fake = FakeSpeechService();
    final tts = FakeTtsService();
    final progress = ProgressCubit(
      initial: const UserProgress(hearts: 5, heartTs: 1000000),
    );
    final bloc = LessonBloc(
      contentRepository: repository,
      speechService: fake,
      ttsService: tts,
      progressCubit: progress,
      random: Random(42),
      nowMs: () => 1000000,
    );
    addTearDown(bloc.close);
    // Defensa: si el test falla antes de completar el contenido, el
    // `close()` del Bloc quedaría esperando el handler de
    // `LessonStarted` (que aguarda `loadContent()`) para siempre y la
    // corrida se atascaría entre tests.
    addTearDown(() {
      if (!completer.isCompleted) completer.complete(realContent);
    });
    setTallSurface(tester);
    await pumpApp(
      tester,
      repository: repository,
      speechService: fake,
      ttsService: tts,
      lessonBloc: bloc,
      progressCubit: progress,
      lessonId: 'novice-greetings',
    );
    // Dos pumps: el primero construye el host (que empuja la página
    // en post-frame) y el segundo construye la `LessonPage` ya
    // empujada, que muestra el spinner mientras el contenido no llega.
    await tester.pump();
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    completer.complete(realContent);
    await tester.pumpAndSettle();
    expect(find.text(Es419.lessonUnderstood), findsOneWidget);
  });

  testWidgets('F1-T23: ✕ pide confirmación; cancelar sigue en la lección', (
    tester,
  ) async {
    final driver = LessonWidgetDriver();
    addTearDown(() async => driver.bloc.close());
    await driver.start(tester, realContent);

    await tester.tap(find.byTooltip(Es419.lessonClose));
    await tester.pumpAndSettle();
    expect(find.text(Es419.lessonExitTitle), findsOneWidget);
    expect(find.text(Es419.lessonExitBody), findsOneWidget);

    await tester.tap(find.text(Es419.lessonExitCancel));
    await tester.pumpAndSettle();
    expect(find.text(Es419.lessonExitTitle), findsNothing);
    expect(find.text(Es419.lessonUnderstood), findsOneWidget);
    expect(driver.bloc.state, isA<ExercisePresented>());
  });

  testWidgets('F1-T23: ✕ confirmada descarta y cierra (stop caché y TTS ×1)', (
    tester,
  ) async {
    final driver = LessonWidgetDriver();
    addTearDown(() async => driver.bloc.close());
    await driver.start(tester, realContent);

    await tester.tap(find.byTooltip(Es419.lessonClose));
    await tester.pumpAndSettle();
    await tester.tap(find.text(Es419.lessonExitConfirm));
    await tester.pumpAndSettle();

    // La página se cerró (vuelve el host) y la sesión se descartó.
    expect(find.text(Es419.appTitle), findsOneWidget);
    expect(find.text(Es419.lessonUnderstood), findsNothing);
    expect(driver.bloc.state, isA<LessonAborted>());
    // El Bloc paró el audio al salir; la página no lo duplica.
    expect(driver.cache.stopCalls, 1);
    expect(driver.tts.stopCalls, 1);
  });

  testWidgets('F1-T23: atrás del sistema pide confirmación', (tester) async {
    final driver = LessonWidgetDriver();
    addTearDown(() async => driver.bloc.close());
    await driver.start(tester, realContent);

    // El botón atrás del sistema (Android): no hay botón visible en
    // la página (la ✕ es el equivalente manual), así que se simula
    // con `handlePopRoute`, que dispara el `PopScope` de la página.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text(Es419.lessonExitTitle), findsOneWidget);
    expect(driver.bloc.state, isA<ExercisePresented>());
  });

  testWidgets('F1-T23: lección completa → victoria 20 XP / 25 🪙', (
    tester,
  ) async {
    final driver = LessonWidgetDriver();
    addTearDown(() async => driver.bloc.close());
    await driver.start(tester, realContent);

    await driver.runToEnd(tester);

    expect(driver.bloc.state, isA<LessonComplete>());
    expect(find.text(Es419.victoryTitle), findsOneWidget);
    expect(find.text('+20'), findsOneWidget);
    expect(find.text('+25 🪙'), findsOneWidget);
    expect(find.text(Es419.victoryPerfectBadge), findsOneWidget);
    expect(find.text(Es419.victoryPronValue(100)), findsOneWidget);
    expect(find.text(Es419.victoryGoldBadge(100)), findsOneWidget);
    expect(find.text('0'), findsOneWidget); // Errores: 0.
    // La barra y los corazones ya no se muestran en la victoria.
    expect(find.text(Es419.lessonProgress(10, 10)), findsNothing);

    await tester.tap(find.text(Es419.victoryFinish));
    await tester.pumpAndSettle();
    expect(find.text(Es419.appTitle), findsOneWidget);
  });

  testWidgets(
    'F1-T19/F1-T23: fallo de oído reencola y la victoria es 15 XP / 15 🪙',
    (tester) async {
      final driver = LessonWidgetDriver();
      addTearDown(() async => driver.bloc.close());
      await driver.start(tester, realContent);

      // Cuenta las presentaciones de quiz por el texto de sus
      // preguntas (el fallado aparece dos veces + el repetido).
      final presentedQuestions = <String>[];
      final sub = driver.bloc.stream.listen((state) {
        if (state is ExercisePresented &&
            state.exercise.kind == ExerciseKind.quiz) {
          final question = state.exercise.data['question'] as Map;
          presentedQuestions.add(question['q'] as String);
        }
      });
      addTearDown(sub.cancel);
      await driver.runToEnd(tester, failFirstEar: true);

      expect(driver.bloc.state, isA<LessonComplete>());
      final result = (driver.bloc.state as LessonComplete).result;
      expect(result.errors, 1);
      expect(result.perfect, isFalse);
      expect(result.xp, 15);
      expect(result.coins, 15);
      expect(find.text('+15'), findsOneWidget);
      expect(find.text('+15 🪙'), findsOneWidget);
      expect(find.text(Es419.victoryPerfectBadge), findsNothing);
      // 4 quiz de la cola + 1 reencolado = 5 presentaciones.
      expect(presentedQuestions.length, 5);
      expect(driver.progress.state.hearts, 4);
    },
  );

  testWidgets('F1-T23: voz saltada → victoria 15 XP / 25 🪙, pron —', (
    tester,
  ) async {
    final driver = LessonWidgetDriver();
    addTearDown(() async => driver.bloc.close());
    await driver.start(tester, realContent);

    await driver.runToEnd(tester, skipVoice: true);

    expect(driver.bloc.state, isA<LessonComplete>());
    final result = (driver.bloc.state as LessonComplete).result;
    expect(result.pronScore, isNull);
    expect(result.xp, 15);
    expect(result.coins, 25);
    expect(find.text(Es419.victoryPronEmpty), findsOneWidget);
  });

  testWidgets('F1-T23: con 0 vidas al entrar muestra el modal sin vidas', (
    tester,
  ) async {
    final driver = LessonWidgetDriver(hearts: 0);
    addTearDown(() async => driver.bloc.close());
    await driver.start(tester, realContent);

    expect(driver.bloc.state, isA<LessonNoHearts>());
    expect(find.text(Es419.lessonNoHeartsTitle), findsWidgets);
    expect(find.text(Es419.lessonNoHeartsClose), findsOneWidget);

    await tester.tap(find.text(Es419.lessonNoHeartsClose));
    await tester.pumpAndSettle();
    expect(find.text(Es419.appTitle), findsOneWidget);
    expect(driver.bloc.state, isA<LessonAborted>());
  });

  testWidgets('F1-T23: fallo con 1 vida → «Cerrar lección» + modal sin vidas', (
    tester,
  ) async {
    final driver = LessonWidgetDriver(hearts: 1);
    addTearDown(() async => driver.bloc.close());
    await driver.start(tester, realContent);

    await driver.tapUnderstood(tester);
    await driver.answerQuiz(tester, correct: false);
    // El feedback de oído con 0 vidas ya no muestra «Continuar»:
    // el botón principal es «Cerrar lección» (sin FeedbackDismissed
    // intermedio: answerQuiz ya lo intentó, pero no había botón).
    expect(find.text(Es419.feedbackCloseLesson), findsOneWidget);
    expect(find.text(Es419.feedbackContinue), findsNothing);
    expect(driver.progress.state.hearts, 0);

    await tester.tap(find.text(Es419.feedbackCloseLesson));
    await tester.pumpAndSettle();
    expect(find.text(Es419.lessonNoHeartsTitle), findsWidgets);
    expect(find.text(Es419.lessonNoHeartsClose), findsOneWidget);

    await tester.tap(find.text(Es419.lessonNoHeartsClose));
    await tester.pumpAndSettle();
    expect(find.text(Es419.appTitle), findsOneWidget);
    expect(driver.bloc.state, isA<LessonAborted>());
  });
}
