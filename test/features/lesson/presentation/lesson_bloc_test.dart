// Tests del esqueleto de `LessonBloc` (I-07, PLAN-001 §B.3).
//
// Solo las transiciones que no necesitan datos de F1: `LessonStarted`
// → Loading, `AnswerSubmitted` → AnswerChecking, `LessonExited` →
// Aborted. `MicResultReceived` no cambia el estado en F0 (la
// puntuación de voz es F1).

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tukispeak/features/lesson/presentation/lesson_bloc.dart';

void main() {
  blocTest<LessonBloc, LessonState>(
    'estado inicial: LessonInitial',
    build: () => LessonBloc(),
    verify: (bloc) => expect(bloc.state, const LessonInitial()),
  );

  blocTest<LessonBloc, LessonState>(
    'LessonStarted: emite LessonLoading',
    build: () => LessonBloc(),
    act: (bloc) => bloc.add(const LessonStarted(lessonId: 'novice-greetings')),
    expect: () => [const LessonLoading()],
  );

  blocTest<LessonBloc, LessonState>(
    'AnswerSubmitted: emite AnswerChecking',
    build: () => LessonBloc(),
    act: (bloc) => bloc.add(const AnswerSubmitted(answer: 0)),
    expect: () => [const AnswerChecking()],
  );

  blocTest<LessonBloc, LessonState>(
    'FeedbackDismissed: vuelve a Loading (F1: siguiente ejercicio)',
    build: () => LessonBloc(),
    act: (bloc) => bloc.add(const FeedbackDismissed()),
    expect: () => [const LessonLoading()],
  );

  blocTest<LessonBloc, LessonState>(
    'LessonExited: emite LessonAborted',
    build: () => LessonBloc(),
    act: (bloc) => bloc.add(const LessonExited()),
    expect: () => [const LessonAborted()],
  );

  blocTest<LessonBloc, LessonState>(
    'MicResultReceived: no cambia el estado en F0',
    build: () => LessonBloc(),
    act: (bloc) =>
        bloc.add(const MicResultReceived(transcript: 'hello', score: 82)),
    expect: () => <LessonState>[],
  );
}
