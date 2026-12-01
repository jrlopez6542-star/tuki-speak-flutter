// Tests del cableado de finalización (I-F1-07).
//
// - `ProgressCubit.completeLesson`: UNA sola escritura por finalización.
// - `LessonBloc` end-to-end: al emitir `LessonComplete`, el progreso
//   ya está escrito (done, XP/monedas, mazo, snd/wd/ear, racha) y el
//   `LessonResult` coincide con lo persistido.
//
// Conductor compacto propio (no se importa el de `lesson_bloc_test.dart`:
// los archivos de test no se reutilizan entre sí): mismo `FakeSpeechService`
// y mismo patrón de espera por estado.

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:tukispeak/core/audio/score_speech.dart';
import 'package:tukispeak/core/audio/speech_service.dart';
import 'package:tukispeak/core/audio/tts_service.dart';
import 'package:tukispeak/core/storage/local_store.dart';
import 'package:tukispeak/features/learn/data/content_repository.dart';
import 'package:tukispeak/features/lesson/domain/exercise.dart';
import 'package:tukispeak/features/lesson/domain/finish_lesson.dart';
import 'package:tukispeak/features/progress/domain/date_utils.dart';
import 'package:tukispeak/features/lesson/domain/lesson_engine.dart';
import 'package:tukispeak/features/lesson/presentation/lesson_bloc.dart';
import 'package:tukispeak/features/progress/domain/user_progress.dart';
import 'package:tukispeak/features/progress/presentation/progress_cubit.dart';

/// `LocalStore` en memoria con conteo de escrituras.
class MemoryLocalStore implements LocalStore {
  final Map<String, String> data = {};
  int writes = 0;

  @override
  Future<String?> read(String key) async => data[key];

  @override
  Future<void> write(String key, String value) async {
    writes++;
    data[key] = value;
  }

  @override
  Future<void> remove(String key) async => data.remove(key);

  @override
  Future<bool> containsKey(String key) async => data.containsKey(key);

  @override
  Future<void> clear() async => data.clear();
}

/// Reconocimiento falso: captura los callbacks de escucha (copia mínima
/// del de `lesson_bloc_test.dart`).
class FakeSpeechService implements SpeechService {
  FakeSpeechService({this.initializeResult = true});

  bool initializeResult;
  int listenCalls = 0;
  void Function(SpeechListenResult result)? _onResult;

  @override
  bool isAvailable = true;

  @override
  bool isListening = false;

  @override
  Future<bool> initialize() async => initializeResult;

  @override
  Future<void> listen({
    required void Function(SpeechListenResult result) onResult,
    void Function(SpeechError error)? onError,
  }) async {
    listenCalls++;
    _onResult = onResult;
  }

  @override
  Future<void> stop() async {}

  @override
  Future<void> cancel() async {}

  @override
  Future<List<SpeechLocale>> locales() async => const [];

  void deliver(String transcript) {
    _onResult?.call(
      SpeechListenResult(
        alternatives: [SpeechAlternative(transcript: transcript)],
        isFinal: true,
      ),
    );
  }
}

class MockTtsService extends Mock implements TtsService {}

MockTtsService mockTts() {
  final tts = MockTtsService();
  when(() => tts.stop()).thenAnswer((_) async {});
  return tts;
}

Future<void> settle() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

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

Object? correctAnswer(Exercise exercise) {
  switch (exercise.kind) {
    case ExerciseKind.quiz:
      final question = exercise.data['question'];
      if (question is Map) return (question['a'] as num).toInt();
      return (exercise.data['answer'] as num).toInt();
    case ExerciseKind.order:
      return exercise.data['text'] as String;
    case ExerciseKind.learn:
    case ExerciseKind.speak:
    case ExerciseKind.saypair:
    case ExerciseKind.shadow:
    case ExerciseKind.pick:
    case ExerciseKind.ltype:
    case ExerciseKind.dialog:
      return null;
  }
}

Object? wrongAnswer(Exercise exercise) {
  if (exercise.kind == ExerciseKind.quiz) {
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
  }
  return 'zzz zzz';
}

/// Conductor imperativo mínimo para completar `novice-greetings`.
class LessonDriver {
  LessonDriver({required this.fake, required this.progress})
    : bloc = LessonBloc(
        contentRepository: ContentRepository(),
        speechService: fake,
        ttsService: mockTts(),
        progressCubit: progress,
        random: Random(42),
        nowMs: () => 1000000,
      );

  final FakeSpeechService fake;
  final ProgressCubit progress;
  final LessonBloc bloc;
  StreamSubscription<LessonState>? _sub;

  Future<void> start() async {
    _sub = bloc.stream.listen((_) {});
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
  TestWidgetsFlutterBinding.ensureInitialized();

  test('completeLesson: una sola escritura por finalización', () async {
    final store = MemoryLocalStore();
    final cubit = ProgressCubit(store: store);
    final outcome = await cubit.completeLesson(
      LessonCompletion(
        lessonId: 'novice-greetings',
        seconds: 30,
        voiceAttempts: const [VoiceAttempt(pct: 90)],
        earOk: 5,
        earN: 5,
        deckItems: lessonDeckItems(const {
          'ex': [
            ['hello', 'hola'],
          ],
          'sents': [
            ['Hello, good morning!', '¡Hola, buenos días!'],
          ],
        }, 'novice-greetings'),
        unitId: 'u0',
        unitLessonIds: const [
          'novice-greetings',
          'novice-courtesy',
          'novice-survival',
        ],
        nowMs: 1000000,
      ),
    );
    expect(outcome.xp, 20); // perfecta + pron 90
    expect(outcome.coins, 25);
    expect(store.writes, 1);
    expect(cubit.state.done['novice-greetings']?['times'], 1);
    expect(cubit.state.deck.length, 2);
    final saved =
        jsonDecode(store.data[progressStorageKey]!) as Map<String, dynamic>;
    expect(saved['done']['novice-greetings']['times'], 1);
    expect(saved['xp'], 20);
  });

  group('LessonBloc → ProgressCubit (end-to-end)', () {
    test('todo correcto: victoria 20 XP / 25 🪙 ya persistida', () async {
      final store = MemoryLocalStore();
      final progress = ProgressCubit(
        initial: const UserProgress(hearts: 5, heartTs: 1000000),
        store: store,
      );
      final driver = LessonDriver(
        fake: FakeSpeechService(),
        progress: progress,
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

      // Lo persistido coincide con el resultado (sin doble escritura:
      // una sola escritura en todo el flujo, sin fallos de oído).
      expect(store.writes, 1);
      final state = progress.state;
      expect(state.xp, result.xp);
      expect(state.coins, 50 + result.coins);
      expect(state.sessions, 1);
      expect(state.done['novice-greetings'], {
        'times': 1,
        'best': 100,
        'last': 1000000,
      });
      expect(state.unitsDone, isEmpty);
      expect(state.deck.length, 9);
      expect(state.deck.containsKey('w:hello'), isTrue);
      expect(state.deck.containsKey('s:Hello, good morning!'), isTrue);
      expect(state.spoken, 4);
      expect((state.snd['novice-greetings'] as List).length, 4);
      expect(state.ear['novice-greetings'], {'r': 5, 'w': 0});
      expect(state.wd['see']?['n'], 2); // 'see you' + la frase
      expect(state.wd['goodbye']?['n'], 2); // palabra + shadow
      expect(state.wd.containsKey('a'), isFalse); // < 2 letras: fuera
      expect(state.hearts, 5);
      final day = state.days[dayKeyFromMs(1000000)] as Map<String, dynamic>;
      expect(day['xp'], 20);
      expect(day['n'], 4);
      expect(day['sum'], 400);
      expect(day['sec'], 0); // reloj fijo en el test
    });

    test('salto de voz: pron null, sin spoken ni snd', () async {
      final store = MemoryLocalStore();
      final progress = ProgressCubit(
        initial: const UserProgress(hearts: 5, heartTs: 1000000),
        store: store,
      );
      final driver = LessonDriver(
        fake: FakeSpeechService(),
        progress: progress,
      );
      addTearDown(driver.close);
      await driver.start();
      await driver.runToEnd(skipVoice: true);

      expect(driver.bloc.state, isA<LessonComplete>());
      final result = (driver.bloc.state as LessonComplete).result;
      expect(result.pronScore, isNull);
      expect(result.xp, 15);
      expect(result.coins, 25);
      expect(store.writes, 1);
      expect(progress.state.spoken, 0);
      expect(progress.state.snd, isEmpty);
      expect(progress.state.wd, isEmpty);
      expect(progress.state.done['novice-greetings']?['best'], 0);
    });

    test('fallo de oído: 2 escrituras (vida + finalización), no 3', () async {
      final store = MemoryLocalStore();
      final progress = ProgressCubit(
        initial: const UserProgress(hearts: 5, heartTs: 1000000),
        store: store,
      );
      final driver = LessonDriver(
        fake: FakeSpeechService(),
        progress: progress,
      );
      addTearDown(driver.close);
      await driver.start();
      await driver.runToEnd(failFirstEar: true);

      expect(driver.bloc.state, isA<LessonComplete>());
      final result = (driver.bloc.state as LessonComplete).result;
      expect(result.errors, 1);
      expect(result.perfect, isFalse);
      expect(result.xp, 15); // 10 + 5 pron, sin perfecta
      expect(result.coins, 15);
      expect(progress.state.hearts, 4);
      expect(progress.state.ear['novice-greetings'], {'r': 5, 'w': 1});
      // 1 escritura por la vida perdida + 1 por la finalización.
      expect(store.writes, 2);
    });
  });
}
