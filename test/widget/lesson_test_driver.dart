// Conductor para los widget tests de lección (F1-6).
//
// Monta la [LessonPage] de `novice-greetings` con contenido real
// precargado (`FakeContentRepository`), reconocimiento falso y TTS
// falso, y avanza por la lección como lo haría la UI (toques en los
// botones, no eventos directos al Bloc). El barajado usa semilla fija
// (`Random(42)`) para ser reproducible; el reloj es fijo (`nowMs`
// 1000000) como en `lesson_bloc_test.dart`.

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:tukispeak/features/learn/data/content_repository.dart';
import 'package:tukispeak/features/lesson/domain/exercise.dart';
import 'package:tukispeak/features/lesson/domain/lesson_engine.dart';
import 'package:tukispeak/features/lesson/presentation/lesson_bloc.dart';
import 'package:tukispeak/features/lesson/presentation/widgets/quiz_card.dart';
import 'package:tukispeak/features/progress/domain/user_progress.dart';
import 'package:tukispeak/features/progress/presentation/progress_cubit.dart';
import 'package:tukispeak/l10n/es_419.dart';

import '../test_helpers.dart';

/// Conductor imperativo de la lección en widget test.
class LessonWidgetDriver {
  LessonWidgetDriver({int hearts = 5, bool initializeResult = true})
    : fake = FakeSpeechService(initializeResult: initializeResult),
      tts = FakeTtsService(),
      cache = FakeVoiceAudioCache(),
      progress = ProgressCubit(
        initial: UserProgress(hearts: hearts, heartTs: 1000000),
      );

  final FakeSpeechService fake;
  final FakeTtsService tts;

  /// Caché de audio falsa (I-F1-04c): el habla del modelo pasa por
  /// ella; `tts.speaks` debe quedar vacío (ningún widget habla en
  /// vivo directo).
  final FakeVoiceAudioCache cache;
  final ProgressCubit progress;
  late LessonBloc bloc;

  LessonState get state => bloc.state;

  Exercise get currentExercise => (bloc.state as ExercisePresented).exercise;

  /// Monta la página y espera a la primera presentación (`learn`).
  Future<void> start(WidgetTester tester, CourseContent content) async {
    bloc = LessonBloc(
      contentRepository: FakeContentRepository(content),
      speechService: fake,
      ttsService: tts,
      voiceAudioCache: cache,
      progressCubit: progress,
      random: Random(42),
      nowMs: () => 1000000,
    );
    setTallSurface(tester);
    await pumpApp(
      tester,
      repository: FakeContentRepository(content),
      speechService: fake,
      ttsService: tts,
      voiceAudioCache: cache,
      lessonBloc: bloc,
      progressCubit: progress,
      lessonId: 'novice-greetings',
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapUnderstood(WidgetTester tester) async {
    await tester.tap(find.text(Es419.lessonUnderstood));
    await tester.pumpAndSettle();
  }

  /// Responde el quiz presentado y cierra su feedback.
  Future<void> answerQuiz(WidgetTester tester, {required bool correct}) async {
    final data = quizDataOf(currentExercise);
    final index = correct
        ? data.answer
        : (data.answer + 1) % data.options.length;
    await tester.tap(find.text(data.options[index]));
    await tester.pump();
    await tester.tap(find.text(Es419.lessonCheck));
    await tester.pumpAndSettle();
    // Sin vidas tras el fallo no hay «Continuar»: el botón principal
    // es «Cerrar lección» y el test lo pulsa explícitamente.
    if (find.text(Es419.feedbackContinue).evaluate().isNotEmpty) {
      await dismissFeedback(tester);
    }
  }

  Future<void> dismissFeedback(WidgetTester tester) async {
    await tester.tap(find.text(Es419.feedbackContinue));
    await tester.pumpAndSettle();
  }

  /// Entrega una transcripción al ejercicio de voz presentado.
  Future<void> speakDeliver(WidgetTester tester, String transcript) async {
    // FIX-VOZ-001 (mic manual): si el mic está en reposo, tocarlo
    // primero para arrancar la escucha (antes arrancaba sola al
    // presentar el ejercicio).
    if (find.text(Es419.speakMicTap).evaluate().isNotEmpty) {
      await tester.tap(find.text(Es419.speakMicTap));
      await tester.pumpAndSettle();
    }
    fake.deliver(transcript);
    await tester.pumpAndSettle();
  }

  Future<void> speakSkip(WidgetTester tester) async {
    await tester.tap(find.text(Es419.speechSkip));
    await tester.pumpAndSettle();
  }

  Future<void> speakContinue(WidgetTester tester) async {
    await tester.tap(find.text(Es419.speakContinue));
    await tester.pumpAndSettle();
  }

  /// Responde el `order` presentado con las [words] en orden y cierra
  /// su feedback.
  Future<void> orderAnswer(WidgetTester tester, List<String> words) async {
    for (final word in words) {
      await tester.tap(find.text(word));
      await tester.pump();
    }
    await tester.tap(find.text(Es419.lessonCheck));
    await tester.pumpAndSettle();
    await dismissFeedback(tester);
  }

  /// Palabras crudas de la frase objetivo de un `order`.
  static List<String> orderWords(Exercise exercise) {
    final text = exercise.data['text']?.toString() ?? '';
    return text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  }

  /// Avanza por la lección hasta presentar un ejercicio de [kind]
  /// (la voz se salta; el oído se responde bien).
  Future<void> driveToKind(WidgetTester tester, ExerciseKind kind) async {
    var guard = 0;
    while (guard++ < 40) {
      final s = bloc.state;
      if (s is ExercisePresented && s.exercise.kind == kind) return;
      if (s is Feedback) {
        await dismissFeedback(tester);
        continue;
      }
      if (s is! ExercisePresented) {
        throw StateError('la lección terminó antes de $kind: $s');
      }
      final ex = s.exercise;
      if (ex.kind == ExerciseKind.learn) {
        await tapUnderstood(tester);
      } else if (isVoiceExercise(ex)) {
        await speakSkip(tester);
      } else if (isEarExercise(ex)) {
        if (ex.kind == ExerciseKind.order) {
          await orderAnswer(tester, orderWords(ex));
        } else {
          await answerQuiz(tester, correct: true);
        }
      } else {
        bloc.add(const AnswerSubmitted(answer: null));
        await tester.pumpAndSettle();
      }
    }
    throw StateError('no se llegó a $kind');
  }

  /// Completa la lección por la UI (como `runToEnd` de
  /// `lesson_bloc_test.dart`, pero con toques).
  Future<void> runToEnd(
    WidgetTester tester, {
    bool failFirstEar = false,
    bool skipVoice = false,
  }) async {
    var failedEar = false;
    var guard = 0;
    while (bloc.state is! LessonComplete &&
        bloc.state is! LessonAborted &&
        guard++ < 60) {
      final s = bloc.state;
      if (s is ExercisePresented) {
        final ex = s.exercise;
        if (ex.kind == ExerciseKind.learn) {
          await tapUnderstood(tester);
        } else if (isVoiceExercise(ex)) {
          if (skipVoice) {
            await speakSkip(tester);
          } else {
            await speakDeliver(tester, ex.data['text'] as String);
            await speakContinue(tester);
          }
        } else if (isEarExercise(ex)) {
          if (ex.kind == ExerciseKind.order) {
            await orderAnswer(tester, orderWords(ex));
          } else if (failFirstEar && !failedEar) {
            failedEar = true;
            await answerQuiz(tester, correct: false);
          } else {
            await answerQuiz(tester, correct: true);
          }
        } else {
          bloc.add(const AnswerSubmitted(answer: null));
          await tester.pumpAndSettle();
        }
      } else if (s is Feedback) {
        await dismissFeedback(tester);
      } else {
        break;
      }
    }
  }
}
