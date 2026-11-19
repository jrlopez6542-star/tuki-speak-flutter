// Tests del motor completo de `LessonBloc` (I-F1-05, F1-T17).
//
// Reemplaza los tests del esqueleto F0: la máquina ya no es
// `LessonStarted → Loading` y punto, sino la secuencia completa
// `LessonStarted → Loading → ExercisePresented ×10 → Feedback →
// LessonComplete`, con reencola de oído, salto de voz, bloqueo sin
// vidas, modo escucha y `MicResultReceived` alimentando el puntaje.
//
// Fakes: `FakeSpeechService` (a mano: captura los callbacks de escucha
// para entregar transcripciones o errores a voluntad), `MockTtsService`
// y `MockVoiceAudioCache` (mocktail: verifican `stop()` al salir y al
// completar) y `ProgressCubit` real en memoria (sin store: las vidas
// viven ahí, `hearts`/`heartTs`).
// El contenido es el real (`ContentRepository` + `course.json`); el
// barajado usa semilla fija (Random 42) para ser reproducible.

import 'dart:async';
import 'dart:math';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:tukispeak/core/audio/score_speech.dart';
import 'package:tukispeak/core/audio/speech_service.dart';
import 'package:tukispeak/core/audio/tts_service.dart';
import 'package:tukispeak/core/audio/voice_audio_cache.dart';
import 'package:tukispeak/features/learn/data/content_repository.dart';
import 'package:tukispeak/features/lesson/domain/exercise.dart';
import 'package:tukispeak/features/lesson/domain/lesson_engine.dart';
import 'package:tukispeak/features/lesson/presentation/lesson_bloc.dart';
import 'package:tukispeak/features/progress/domain/user_progress.dart';
import 'package:tukispeak/features/progress/presentation/progress_cubit.dart';

/// Reconocimiento falso: captura los callbacks de `listen()`; el test
/// decide cuándo llega un resultado o un error.
class FakeSpeechService implements SpeechService {
  FakeSpeechService({this.initializeResult = true});

  bool initializeResult;
  bool initializeCalled = false;
  int listenCalls = 0;
  void Function(SpeechListenResult result)? _onResult;
  void Function(SpeechError error)? _onError;

  @override
  bool isAvailable = true;

  @override
  bool isListening = false;

  @override
  Future<bool> initialize() async {
    initializeCalled = true;
    return initializeResult;
  }

  @override
  Future<void> listen({
    required void Function(SpeechListenResult result) onResult,
    void Function(SpeechError error)? onError,
  }) async {
    listenCalls++;
    _onResult = onResult;
    _onError = onError;
  }

  @override
  Future<void> stop() async {}

  @override
  Future<void> cancel() async {}

  @override
  Future<List<SpeechLocale>> locales() async => const [];

  /// Entrega una transcripción final al Bloc (como si el usuario
  /// hubiera hablado).
  void deliver(String transcript) {
    _onResult?.call(
      SpeechListenResult(
        alternatives: [SpeechAlternative(transcript: transcript)],
        isFinal: true,
      ),
    );
  }

  /// Entrega un error del reconocedor al Bloc.
  void fail(SpeechError error) => _onError?.call(error);
}

class MockTtsService extends Mock implements TtsService {}

MockTtsService mockTts() {
  final tts = MockTtsService();
  when(() => tts.stop()).thenAnswer((_) async {});
  return tts;
}

/// Caché de audio mockeada (I-F1-04c): verifica `stop()` al salir y
/// al completar; el Bloc nunca habla por ella (el habla del modelo la
/// leen los widgets), así que `speak` no se stubbe aquí.
class MockVoiceAudioCache extends Mock implements VoiceAudioCache {}

MockVoiceAudioCache mockCache() {
  final cache = MockVoiceAudioCache();
  when(() => cache.stop()).thenAnswer((_) async {});
  return cache;
}

/// Deja que los handlers asíncronos del Bloc terminen.
Future<void> settle() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

/// Espera a que la lección cargue (el asset real tarda más que un
/// `settle()`: si se responde durante `LessonLoading`, la respuesta se
/// pierde porque aún no hay sesión). Espera por ESTADO, no por tiempo.
Future<void> waitForPresented(LessonBloc bloc) async {
  for (var i = 0; i < 200; i++) {
    if (bloc.state is ExercisePresented ||
        bloc.state is LessonNoHearts ||
        bloc.state is LessonAborted) {
      return;
    }
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  throw StateError('la lección no cargó: estado ${bloc.state}');
}

/// Respuesta correcta para el ejercicio presentado (según sus datos ya
/// barajados, como los ve la UI).
Object? correctAnswer(Exercise exercise) {
  switch (exercise.kind) {
    case ExerciseKind.quiz:
      final question = exercise.data['question'];
      if (question is Map) return (question['a'] as num).toInt();
      return (exercise.data['answer'] as num).toInt();
    case ExerciseKind.pick:
      return (exercise.data['side'] as num).toInt();
    case ExerciseKind.order:
    case ExerciseKind.ltype:
      return exercise.data['text'] as String;
    case ExerciseKind.learn:
    case ExerciseKind.speak:
    case ExerciseKind.saypair:
    case ExerciseKind.shadow:
    case ExerciseKind.dialog:
      return null;
  }
}

/// Una respuesta incorrecta para el ejercicio presentado.
Object? wrongAnswer(Exercise exercise) {
  switch (exercise.kind) {
    case ExerciseKind.quiz:
      final question = exercise.data['question'];
      final int a;
      final int n;
      if (question is Map) {
        a = (question['a'] as num).toInt();
        n = (question['opts'] as List).length;
      } else {
        a = (exercise.data['answer'] as num).toInt();
        n = (exercise.data['options'] as List).length;
      }
      return (a + 1) % n;
    case ExerciseKind.pick:
      return ((exercise.data['side'] as num).toInt() + 1) % 2;
    case ExerciseKind.order:
      return 'palabra palabra palabra';
    case ExerciseKind.ltype:
      return 'zzz zzz';
    case ExerciseKind.learn:
    case ExerciseKind.speak:
    case ExerciseKind.saypair:
    case ExerciseKind.shadow:
    case ExerciseKind.dialog:
      return null;
  }
}

/// Conductor imperativo para las secuencias largas (F1-T17): lee el
/// estado actual y responde como lo haría la UI.
class LessonDriver {
  LessonDriver({required this.fake, required this.progress, int seed = 42}) {
    cache = mockCache();
    bloc = LessonBloc(
      contentRepository: ContentRepository(),
      speechService: fake,
      ttsService: mockTts(),
      voiceAudioCache: cache,
      progressCubit: progress,
      random: Random(seed),
      nowMs: () => 1000000,
    );
  }

  final FakeSpeechService fake;
  final ProgressCubit progress;
  late final MockVoiceAudioCache cache;
  late final LessonBloc bloc;
  final List<LessonState> states = [];
  StreamSubscription<LessonState>? _sub;

  List<ExerciseKind> get presentedKinds => states
      .whereType<ExercisePresented>()
      .map((s) => s.exercise.kind)
      .toList();

  Future<void> start() async {
    _sub = bloc.stream.listen(states.add);
    bloc.add(const LessonStarted(lessonId: 'novice-greetings'));
    await waitForPresented(bloc);
    await settle();
  }

  Future<void> runToEnd({
    bool failFirstEar = false,
    bool skipVoice = false,
  }) async {
    var failedEar = false;
    var guard = 0;
    while (bloc.state is! LessonComplete &&
        bloc.state is! LessonAborted &&
        guard < 60) {
      guard++;
      final state = bloc.state;
      if (state is ExercisePresented) {
        final ex = state.exercise;
        if (ex.kind == ExerciseKind.learn) {
          bloc.add(const AnswerSubmitted(answer: null));
        } else if (isVoiceExercise(ex)) {
          if (skipVoice) {
            bloc.add(const AnswerSubmitted(answer: 'skip'));
          } else {
            // FIX-VOZ-001 (mic manual): arrancar la escucha con el
            // toque antes de entregar la transcripción (antes
            // arrancaba sola al presentar el ejercicio).
            bloc.add(const VoiceListenRequested());
            await settle();
            fake.deliver(ex.data['text'] as String);
          }
        } else if (isEarExercise(ex)) {
          if (failFirstEar && !failedEar) {
            failedEar = true;
            bloc.add(AnswerSubmitted(answer: wrongAnswer(ex)));
          } else {
            bloc.add(AnswerSubmitted(answer: correctAnswer(ex)));
          }
        } else {
          bloc.add(const AnswerSubmitted(answer: null));
        }
      } else if (state is Feedback) {
        bloc.add(const FeedbackDismissed());
      } else {
        break;
      }
      await settle();
    }
  }

  Future<void> close() async {
    await _sub?.cancel();
    await bloc.close();
  }
}

void main() {
  // Sin esto `rootBundle` (que usa `ContentRepository`) falla con
  // «Binding has not yet been initialized»: `blocTest` no inicializa
  // el binding como sí hace `testWidgets`.
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeSpeechService fake;
  late MockTtsService tts;
  late MockVoiceAudioCache cache;
  late ProgressCubit progress;

  LessonBloc buildBloc({int hearts = 5, bool initializeResult = true}) {
    fake = FakeSpeechService(initializeResult: initializeResult);
    tts = mockTts();
    cache = mockCache();
    progress = ProgressCubit(
      initial: UserProgress(hearts: hearts, heartTs: 1000000),
    );
    return LessonBloc(
      contentRepository: ContentRepository(),
      speechService: fake,
      ttsService: tts,
      voiceAudioCache: cache,
      progressCubit: progress,
      random: Random(42),
      nowMs: () => 1000000,
    );
  }

  blocTest<LessonBloc, LessonState>(
    'estado inicial: LessonInitial',
    build: () => buildBloc(),
    verify: (bloc) => expect(bloc.state, const LessonInitial()),
  );

  blocTest<LessonBloc, LessonState>(
    'LessonStarted: Loading y primer ejercicio (learn)',
    build: () => buildBloc(),
    act: (bloc) => bloc.add(const LessonStarted(lessonId: 'novice-greetings')),
    wait: const Duration(milliseconds: 500),
    expect: () => [
      isA<LessonLoading>(),
      isA<ExercisePresented>()
          .having((s) => s.exercise.kind, 'kind', ExerciseKind.learn)
          .having((s) => s.total, 'total', 10)
          .having((s) => s.done, 'done', 0)
          .having((s) => s.hearts, 'hearts', 5),
    ],
  );

  blocTest<LessonBloc, LessonState>(
    'lección desconocida: Loading y Aborted',
    build: () => buildBloc(),
    act: (bloc) => bloc.add(const LessonStarted(lessonId: 'no-existe')),
    wait: const Duration(milliseconds: 500),
    expect: () => [isA<LessonLoading>(), isA<LessonAborted>()],
  );

  blocTest<LessonBloc, LessonState>(
    'F1-T09 bloqueo con 0 vidas: LessonNoHearts sin inicializar voz',
    build: () => buildBloc(hearts: 0),
    act: (bloc) => bloc.add(const LessonStarted(lessonId: 'novice-greetings')),
    wait: const Duration(milliseconds: 500),
    expect: () => [isA<LessonLoading>(), isA<LessonNoHearts>()],
    verify: (_) => expect(fake.initializeCalled, isFalse),
  );

  blocTest<LessonBloc, LessonState>(
    'learn: «¡Entendido!» avanza directo al siguiente, sin Feedback',
    build: () => buildBloc(),
    act: (bloc) async {
      bloc.add(const LessonStarted(lessonId: 'novice-greetings'));
      await waitForPresented(bloc);
      bloc.add(const AnswerSubmitted(answer: null));
      await settle();
    },
    expect: () => [
      isA<LessonLoading>(),
      isA<ExercisePresented>().having(
        (s) => s.exercise.kind,
        'kind',
        ExerciseKind.learn,
      ),
      isA<ExercisePresented>()
          .having((s) => s.exercise.kind, 'kind', ExerciseKind.quiz)
          .having((s) => s.done, 'done', 1),
    ],
  );

  blocTest<LessonBloc, LessonState>(
    'oído correcto: AnswerChecking y Feedback correcto',
    build: () => buildBloc(),
    act: (bloc) async {
      bloc.add(const LessonStarted(lessonId: 'novice-greetings'));
      await waitForPresented(bloc);
      bloc.add(const AnswerSubmitted(answer: null));
      await settle();
      final presented = bloc.state as ExercisePresented;
      bloc.add(AnswerSubmitted(answer: correctAnswer(presented.exercise)));
      await settle();
    },
    expect: () => [
      isA<LessonLoading>(),
      isA<ExercisePresented>().having(
        (s) => s.exercise.kind,
        'kind',
        ExerciseKind.learn,
      ),
      isA<ExercisePresented>().having(
        (s) => s.exercise.kind,
        'kind',
        ExerciseKind.quiz,
      ),
      isA<AnswerChecking>(),
      isA<Feedback>()
          .having((s) => s.correct, 'correct', true)
          .having((s) => s.done, 'done', 2)
          .having((s) => s.hearts, 'hearts', 5),
    ],
    verify: (_) => expect(progress.state.hearts, 5),
  );

  blocTest<LessonBloc, LessonState>(
    'F1-T09 oído fallado: Feedback incorrecto y −1 vida (5 → 4)',
    build: () => buildBloc(),
    act: (bloc) async {
      bloc.add(const LessonStarted(lessonId: 'novice-greetings'));
      await waitForPresented(bloc);
      bloc.add(const AnswerSubmitted(answer: null));
      await settle();
      final presented = bloc.state as ExercisePresented;
      bloc.add(AnswerSubmitted(answer: wrongAnswer(presented.exercise)));
      await settle();
    },
    expect: () => [
      isA<LessonLoading>(),
      isA<ExercisePresented>().having(
        (s) => s.exercise.kind,
        'kind',
        ExerciseKind.learn,
      ),
      isA<ExercisePresented>().having(
        (s) => s.exercise.kind,
        'kind',
        ExerciseKind.quiz,
      ),
      isA<AnswerChecking>(),
      isA<Feedback>()
          .having((s) => s.correct, 'correct', false)
          .having((s) => s.done, 'done', 1)
          .having((s) => s.hearts, 'hearts', 4)
          .having((s) => s.outOfHearts, 'outOfHearts', false),
    ],
    verify: (_) => expect(progress.state.hearts, 4),
  );

  blocTest<LessonBloc, LessonState>(
    'F1-T09 fallo de oído con 1 vida: Feedback con outOfHearts y 0 vidas',
    build: () => buildBloc(hearts: 1),
    act: (bloc) async {
      bloc.add(const LessonStarted(lessonId: 'novice-greetings'));
      await waitForPresented(bloc);
      bloc.add(const AnswerSubmitted(answer: null));
      await settle();
      final presented = bloc.state as ExercisePresented;
      bloc.add(AnswerSubmitted(answer: wrongAnswer(presented.exercise)));
      await settle();
    },
    expect: () => [
      isA<LessonLoading>(),
      isA<ExercisePresented>().having(
        (s) => s.exercise.kind,
        'kind',
        ExerciseKind.learn,
      ),
      isA<ExercisePresented>().having(
        (s) => s.exercise.kind,
        'kind',
        ExerciseKind.quiz,
      ),
      isA<AnswerChecking>(),
      isA<Feedback>()
          .having((s) => s.correct, 'correct', false)
          .having((s) => s.outOfHearts, 'outOfHearts', true),
    ],
    verify: (_) => expect(progress.state.hearts, 0),
  );

  blocTest<LessonBloc, LessonState>(
    'MicResultReceived alimenta el puntaje del ejercicio de voz',
    build: () => buildBloc(),
    act: (bloc) async {
      bloc.add(const LessonStarted(lessonId: 'novice-greetings'));
      await waitForPresented(bloc);
      bloc.add(const AnswerSubmitted(answer: null));
      await settle();
      for (var i = 0; i < 2; i++) {
        final presented = bloc.state as ExercisePresented;
        bloc.add(AnswerSubmitted(answer: correctAnswer(presented.exercise)));
        await settle();
        bloc.add(const FeedbackDismissed());
        await settle();
      }
      bloc.add(const MicResultReceived(transcript: 'hello', score: 82));
      await settle();
    },
    expect: () => [
      isA<LessonLoading>(),
      isA<ExercisePresented>().having(
        (s) => s.exercise.kind,
        'kind',
        ExerciseKind.learn,
      ),
      isA<ExercisePresented>().having(
        (s) => s.exercise.kind,
        'kind',
        ExerciseKind.quiz,
      ),
      isA<AnswerChecking>(),
      isA<Feedback>().having((s) => s.correct, 'correct', true),
      isA<ExercisePresented>().having(
        (s) => s.exercise.kind,
        'kind',
        ExerciseKind.quiz,
      ),
      isA<AnswerChecking>(),
      isA<Feedback>().having((s) => s.correct, 'correct', true),
      isA<ExercisePresented>().having(
        (s) => s.exercise.kind,
        'kind',
        ExerciseKind.speak,
      ),
      isA<Feedback>()
          .having((s) => s.correct, 'correct', true)
          .having((s) => s.voiceBest, 'voiceBest', 82)
          .having((s) => s.heard, 'heard', 'hello'),
    ],
    verify: (_) {
      // FIX-VOZ-001 (mic manual): presentar ya no arranca la escucha
      // (este test alimenta el puntaje directo, sin tocar el mic).
      expect(fake.listenCalls, 0);
      expect(progress.state.hearts, 5);
    },
  );

  blocTest<LessonBloc, LessonState>(
    'LessonExited: LessonAborted, descarta la sesión y para la caché y '
    'el TTS',
    build: () => buildBloc(),
    act: (bloc) async {
      bloc.add(const LessonStarted(lessonId: 'novice-greetings'));
      await waitForPresented(bloc);
      bloc.add(const LessonExited());
      await settle();
      bloc.add(const AnswerSubmitted(answer: null));
      await settle();
    },
    expect: () => [
      isA<LessonLoading>(),
      isA<ExercisePresented>().having(
        (s) => s.exercise.kind,
        'kind',
        ExerciseKind.learn,
      ),
      isA<LessonAborted>(),
    ],
    verify: (_) {
      verify(() => cache.stop()).called(1);
      verify(() => tts.stop()).called(1);
    },
  );

  blocTest<LessonBloc, LessonState>(
    'I-F1-04c: si cache.stop() falla, salir igual emite LessonAborted',
    build: () {
      final bloc = buildBloc();
      when(() => cache.stop()).thenThrow(Exception('sin reproductor'));
      return bloc;
    },
    act: (bloc) async {
      bloc.add(const LessonStarted(lessonId: 'novice-greetings'));
      await waitForPresented(bloc);
      bloc.add(const LessonExited());
      await settle();
    },
    expect: () => [
      isA<LessonLoading>(),
      isA<ExercisePresented>().having(
        (s) => s.exercise.kind,
        'kind',
        ExerciseKind.learn,
      ),
      isA<LessonAborted>(),
    ],
    verify: (_) {
      // La parada de la caché se intentó y el fallo no bloqueó la
      // parada del TTS en vivo ni el cierre.
      verify(() => cache.stop()).called(1);
      verify(() => tts.stop()).called(1);
    },
  );

  blocTest<LessonBloc, LessonState>(
    'I-F1-04c: sin caché (null), salir sigue parando el TTS',
    build: () {
      fake = FakeSpeechService();
      tts = mockTts();
      progress = ProgressCubit(
        initial: const UserProgress(hearts: 5, heartTs: 1000000),
      );
      return LessonBloc(
        contentRepository: ContentRepository(),
        speechService: fake,
        ttsService: tts,
        progressCubit: progress,
        random: Random(42),
        nowMs: () => 1000000,
      );
    },
    act: (bloc) async {
      bloc.add(const LessonStarted(lessonId: 'novice-greetings'));
      await waitForPresented(bloc);
      bloc.add(const LessonExited());
      await settle();
    },
    expect: () => [
      isA<LessonLoading>(),
      isA<ExercisePresented>().having(
        (s) => s.exercise.kind,
        'kind',
        ExerciseKind.learn,
      ),
      isA<LessonAborted>(),
    ],
    verify: (_) => verify(() => tts.stop()).called(1),
  );

  blocTest<LessonBloc, LessonState>(
    'sin inicializar voz (initialize false): modo escucha en el speak',
    build: () => buildBloc(initializeResult: false),
    act: (bloc) async {
      bloc.add(const LessonStarted(lessonId: 'novice-greetings'));
      await waitForPresented(bloc);
      bloc.add(const AnswerSubmitted(answer: null));
      await settle();
      for (var i = 0; i < 2; i++) {
        final presented = bloc.state as ExercisePresented;
        bloc.add(AnswerSubmitted(answer: correctAnswer(presented.exercise)));
        await settle();
        bloc.add(const FeedbackDismissed());
        await settle();
      }
    },
    expect: () => [
      isA<LessonLoading>(),
      isA<ExercisePresented>().having(
        (s) => s.exercise.kind,
        'kind',
        ExerciseKind.learn,
      ),
      isA<ExercisePresented>().having(
        (s) => s.exercise.kind,
        'kind',
        ExerciseKind.quiz,
      ),
      isA<AnswerChecking>(),
      isA<Feedback>().having((s) => s.correct, 'correct', true),
      isA<ExercisePresented>().having(
        (s) => s.exercise.kind,
        'kind',
        ExerciseKind.quiz,
      ),
      isA<AnswerChecking>(),
      isA<Feedback>().having((s) => s.correct, 'correct', true),
      isA<ExercisePresented>()
          .having((s) => s.exercise.kind, 'kind', ExerciseKind.speak)
          .having((s) => s.listenMode, 'listenMode', true),
    ],
    verify: (_) {
      expect(fake.initializeCalled, isTrue);
      expect(fake.listenCalls, 0);
    },
  );

  blocTest<LessonBloc, LessonState>(
    'modo escucha: «Continuar» avanza sin puntuar y sin perder vidas',
    build: () => buildBloc(initializeResult: false),
    act: (bloc) async {
      bloc.add(const LessonStarted(lessonId: 'novice-greetings'));
      await waitForPresented(bloc);
      bloc.add(const AnswerSubmitted(answer: null));
      await settle();
      for (var i = 0; i < 2; i++) {
        final presented = bloc.state as ExercisePresented;
        bloc.add(AnswerSubmitted(answer: correctAnswer(presented.exercise)));
        await settle();
        bloc.add(const FeedbackDismissed());
        await settle();
      }
      bloc.add(const AnswerSubmitted(answer: 'continue'));
      await settle();
    },
    verify: (bloc) {
      final state = bloc.state as ExercisePresented;
      expect(state.exercise.kind, ExerciseKind.quiz);
      expect(state.listenMode, isTrue);
      expect(progress.state.hearts, 5);
    },
  );

  blocTest<LessonBloc, LessonState>(
    'no-speech: Feedback sin veredicto; Repetir vuelve a escuchar',
    build: () => buildBloc(),
    act: (bloc) async {
      bloc.add(const LessonStarted(lessonId: 'novice-greetings'));
      await waitForPresented(bloc);
      bloc.add(const AnswerSubmitted(answer: null));
      await settle();
      for (var i = 0; i < 2; i++) {
        final presented = bloc.state as ExercisePresented;
        bloc.add(AnswerSubmitted(answer: correctAnswer(presented.exercise)));
        await settle();
        bloc.add(const FeedbackDismissed());
        await settle();
      }
      // FIX-VOZ-001 (mic manual): arrancar la escucha antes de
      // entregar el error (antes arrancaba sola al presentar).
      bloc.add(const VoiceListenRequested());
      await settle();
      fake.fail(const SpeechError(SpeechErrorKind.noSpeech));
      await settle();
      bloc.add(const VoiceListenRequested());
      await settle();
      // Entregar el texto objetivo REAL del ejercicio (barajado: no
      // siempre es 'hello').
      final speak = bloc.state as ExercisePresented;
      fake.deliver(speak.exercise.data['text'] as String);
      await settle();
    },
    expect: () => [
      isA<LessonLoading>(),
      isA<ExercisePresented>().having(
        (s) => s.exercise.kind,
        'kind',
        ExerciseKind.learn,
      ),
      isA<ExercisePresented>().having(
        (s) => s.exercise.kind,
        'kind',
        ExerciseKind.quiz,
      ),
      isA<AnswerChecking>(),
      isA<Feedback>().having((s) => s.correct, 'correct', true),
      isA<ExercisePresented>().having(
        (s) => s.exercise.kind,
        'kind',
        ExerciseKind.quiz,
      ),
      isA<AnswerChecking>(),
      isA<Feedback>().having((s) => s.correct, 'correct', true),
      isA<ExercisePresented>().having(
        (s) => s.exercise.kind,
        'kind',
        ExerciseKind.speak,
      ),
      isA<Feedback>()
          .having((s) => s.noSpeech, 'noSpeech', true)
          .having((s) => s.correct, 'correct', isNull),
      isA<ExercisePresented>().having(
        (s) => s.exercise.kind,
        'kind',
        ExerciseKind.speak,
      ),
      isA<Feedback>()
          .having((s) => s.correct, 'correct', true)
          .having((s) => s.voiceBest, 'voiceBest', 100),
    ],
  );

  blocTest<LessonBloc, LessonState>(
    'INC-02: permiso denegado → modo escucha, sin sesión de escucha',
    build: () => buildBloc(),
    act: (bloc) async {
      bloc.add(const LessonStarted(lessonId: 'novice-greetings'));
      await waitForPresented(bloc);
      bloc.add(const AnswerSubmitted(answer: null));
      await settle();
      for (var i = 0; i < 2; i++) {
        final presented = bloc.state as ExercisePresented;
        bloc.add(AnswerSubmitted(answer: correctAnswer(presented.exercise)));
        await settle();
        bloc.add(const FeedbackDismissed());
        await settle();
      }
      // Vía directa (sin `VoiceListenRequested` previo): el Bloc no
      // exige escucha activa para mapear el error — `_onSpeechError`
      // solo pide sesión + ejercicio de voz presentado. Así el test
      // prueba además que NO se auto-inicia ninguna sesión de
      // reconocimiento (`listenCalls` sigue en 0): con el permiso
      // denegado no hay nada que escuchar, solo modo escucha.
      bloc.add(
        const SpeechErrorReceived(
          SpeechError(SpeechErrorKind.permissionDenied),
        ),
      );
      await settle();
      bloc.add(const AnswerSubmitted(answer: 'continue'));
      await settle();
    },
    expect: () => [
      isA<LessonLoading>(),
      isA<ExercisePresented>().having(
        (s) => s.exercise.kind,
        'kind',
        ExerciseKind.learn,
      ),
      isA<ExercisePresented>().having(
        (s) => s.exercise.kind,
        'kind',
        ExerciseKind.quiz,
      ),
      isA<AnswerChecking>(),
      isA<Feedback>().having((s) => s.correct, 'correct', true),
      isA<ExercisePresented>().having(
        (s) => s.exercise.kind,
        'kind',
        ExerciseKind.quiz,
      ),
      isA<AnswerChecking>(),
      isA<Feedback>().having((s) => s.correct, 'correct', true),
      isA<ExercisePresented>()
          .having((s) => s.exercise.kind, 'kind', ExerciseKind.speak)
          .having((s) => s.listenMode, 'listenMode', false),
      isA<ExercisePresented>()
          .having((s) => s.exercise.kind, 'kind', ExerciseKind.speak)
          .having((s) => s.listenMode, 'listenMode', true),
      isA<ExercisePresented>()
          .having((s) => s.exercise.kind, 'kind', ExerciseKind.quiz)
          .having((s) => s.listenMode, 'listenMode', true),
    ],
    verify: (_) {
      expect(progress.state.hearts, 5);
      expect(fake.listenCalls, 0);
    },
  );

  blocTest<LessonBloc, LessonState>(
    'AnswerSubmitted sin sesión no hace nada',
    build: () => buildBloc(),
    act: (bloc) => bloc.add(const AnswerSubmitted(answer: 0)),
    expect: () => <LessonState>[],
  );

  group('F1-T17: secuencia completa (conductor imperativo)', () {
    test('todo correcto: 10 pasos en orden y victoria 20 XP / 25 🪙', () async {
      final driver = LessonDriver(
        fake: FakeSpeechService(),
        progress: ProgressCubit(
          initial: const UserProgress(hearts: 5, heartTs: 1000000),
        ),
      );
      addTearDown(driver.close);
      await driver.start();
      await driver.runToEnd();
      expect(driver.bloc.state, isA<LessonComplete>());
      final result = (driver.bloc.state as LessonComplete).result;
      expect(result.lessonId, 'novice-greetings');
      expect(result.xp, 20);
      expect(result.coins, 25);
      expect(result.perfect, isTrue);
      expect(result.pronScore, 100);
      expect(result.errors, 0);
      expect(driver.presentedKinds, [
        ExerciseKind.learn,
        ExerciseKind.quiz,
        ExerciseKind.quiz,
        ExerciseKind.speak,
        ExerciseKind.quiz,
        ExerciseKind.speak,
        ExerciseKind.speak,
        ExerciseKind.order,
        ExerciseKind.shadow,
        ExerciseKind.quiz,
      ]);
      expect(driver.states.first, isA<LessonLoading>());
      expect(driver.progress.state.hearts, 5);
    });

    test('fallo de oído reencola: un quiz se presenta dos veces', () async {
      final driver = LessonDriver(
        fake: FakeSpeechService(),
        progress: ProgressCubit(
          initial: const UserProgress(hearts: 5, heartTs: 1000000),
        ),
      );
      addTearDown(driver.close);
      await driver.start();
      await driver.runToEnd(failFirstEar: true);
      expect(driver.bloc.state, isA<LessonComplete>());
      final result = (driver.bloc.state as LessonComplete).result;
      expect(result.errors, 1);
      expect(result.perfect, isFalse);
      expect(result.xp, 15);
      expect(result.coins, 15);
      expect(result.pronScore, 100);
      final quizQuestions = driver.states
          .whereType<ExercisePresented>()
          .map((s) => s.exercise)
          .where((e) => e.kind == ExerciseKind.quiz)
          .map((e) => (e.data['question'] as Map)['q'] as String)
          .toList();
      // 4 quiz originales + 1 reencolado = 5 presentaciones. (El
      // máximo por pregunta no se afirma: quiz[0] se repite por
      // construcción en el paso 10, así que puede llegar a 3.)
      expect(quizQuestions.length, 5);
      expect(driver.progress.state.hearts, 4);
    });

    test(
      'salto de voz: avanza sin puntuar, pron null, sin perder vidas',
      () async {
        final driver = LessonDriver(
          fake: FakeSpeechService(),
          progress: ProgressCubit(
            initial: const UserProgress(hearts: 5, heartTs: 1000000),
          ),
        );
        addTearDown(driver.close);
        await driver.start();
        await driver.runToEnd(skipVoice: true);
        expect(driver.bloc.state, isA<LessonComplete>());
        final result = (driver.bloc.state as LessonComplete).result;
        expect(result.pronScore, isNull);
        expect(result.perfect, isTrue);
        expect(result.xp, 15);
        expect(result.coins, 25);
        expect(driver.progress.state.hearts, 5);
      },
    );

    test('I-F1-04c: completar la lección para la caché (stop ×1, una sola '
        'vez)', () async {
      final driver = LessonDriver(
        fake: FakeSpeechService(),
        progress: ProgressCubit(
          initial: const UserProgress(hearts: 5, heartTs: 1000000),
        ),
      );
      addTearDown(driver.close);
      await driver.start();
      await driver.runToEnd();
      expect(driver.bloc.state, isA<LessonComplete>());
      // La finalización para el audio antes de emitir
      // `LessonComplete`: la reproducción cacheada no sigue sonando
      // en la pantalla de victoria.
      verify(() => driver.cache.stop()).called(1);
    });
  });
}
