// Esqueleto del Bloc de lección (PLAN-001 §B.3, D-01).
//
// SOLO ESQUELETO EN F0: estados sellados y eventos definidos para que
// la arquitectura no se reescriba en F1. SIN ejercicios implementados,
// SIN UI de lección, SIN cola, SIN puntuación. Los handlers de F0 solo
// cubren las transiciones que no necesitan datos de F1; el resto
// (`ExercisePresented`, `Feedback`, `LessonComplete` con resultado)
// se cablea en F1 junto con el motor de lección.
//
// Flujo F1 (referencia, no implementado):
// `LessonStarted` → Loading → `ExercisePresented` → `AnswerSubmitted`
// → `AnswerChecking` → `Feedback` → `FeedbackDismissed` → siguiente
// ejercicio o `LessonComplete`. `LessonExited` → `LessonAborted` en
// cualquier punto. `MicResultReceived` alimenta la puntuación de voz
// (C-6, F1).

import 'package:bloc/bloc.dart';
import 'package:tukispeak/features/lesson/domain/exercise.dart';

/// Eventos del [LessonBloc].
sealed class LessonEvent {
  const LessonEvent();
}

/// Empieza una lección (slug estable, p. ej. `novice-greetings`).
final class LessonStarted extends LessonEvent {
  const LessonStarted({required this.lessonId});

  final String lessonId;
}

/// El usuario respondió al ejercicio presentado.
final class AnswerSubmitted extends LessonEvent {
  const AnswerSubmitted({required this.answer});

  /// Respuesta opaca del ejercicio (índice, texto, orden…).
  final Object? answer;
}

/// Se cierra la retroalimentación y se avanza al siguiente ejercicio.
final class FeedbackDismissed extends LessonEvent {
  const FeedbackDismissed();
}

/// El usuario abandona la lección.
final class LessonExited extends LessonEvent {
  const LessonExited();
}

/// Resultado de voz del micrófono (transcripción en dispositivo, F1).
final class MicResultReceived extends LessonEvent {
  const MicResultReceived({required this.transcript, this.score});

  /// Texto transcrito en el dispositivo.
  final String transcript;

  /// Puntaje de similitud 0–100 (umbral 75, C-6), o `null` si no aplica.
  final double? score;
}

/// Estados del [LessonBloc].
sealed class LessonState {
  const LessonState();
}

/// Antes de empezar ninguna lección.
final class LessonInitial extends LessonState {
  const LessonInitial();
}

/// Cargando la lección y construyendo su cola (F1).
final class LessonLoading extends LessonState {
  const LessonLoading();
}

/// Un ejercicio está en pantalla, esperando respuesta.
final class ExercisePresented extends LessonState {
  const ExercisePresented({required this.exercise});

  final Exercise exercise;
}

/// Comprobando la respuesta enviada.
final class AnswerChecking extends LessonState {
  const AnswerChecking();
}

/// Retroalimentación de la respuesta (correcta o no).
final class Feedback extends LessonState {
  const Feedback({this.correct});

  /// `true` = correcta, `false` = incorrecta, `null` = sin veredicto.
  final bool? correct;
}

/// Lección terminada (el resultado se añade en F1).
final class LessonComplete extends LessonState {
  const LessonComplete();
}

/// Lección abandonada por el usuario.
final class LessonAborted extends LessonState {
  const LessonAborted();
}

/// Máquina de estados de la lección. ESQUELETO EN F0 (ver cabecera).
class LessonBloc extends Bloc<LessonEvent, LessonState> {
  LessonBloc() : super(const LessonInitial()) {
    on<LessonStarted>((event, emit) => emit(const LessonLoading()));
    on<AnswerSubmitted>((event, emit) => emit(const AnswerChecking()));
    on<FeedbackDismissed>(
      // F1: avanza al siguiente ejercicio (`ExercisePresented`) o
      // termina la lección (`LessonComplete`). En F0 no hay cola, así
      // que se vuelve a cargar.
      (event, emit) => emit(const LessonLoading()),
    );
    on<LessonExited>((event, emit) => emit(const LessonAborted()));
    on<MicResultReceived>(
      // F1: la puntuación de voz alimenta `AnswerChecking`/`Feedback`.
      // En F0 no hay ejercicios de voz: el evento se registra y no
      // cambia el estado.
      (event, emit) {},
    );
  }
}
