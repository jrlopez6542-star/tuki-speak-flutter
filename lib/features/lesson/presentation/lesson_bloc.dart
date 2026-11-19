// Máquina de estados de la lección (PLAN-001 §B.3, D-01).
//
// Motor completo en F1 (I-F1-05): ejecuta la cola de 10 pasos
// (`prepareLessonQueue`, que baraja el contenido y las opciones con
// remap y luego usa `buildQueue` de F0 sin modificarla), con las reglas
// puras de `lesson_engine.dart` (oído con reencola y vidas, voz con
// mejor intento, `learn` sin puntaje). La sesión `L` vive solo en
// memoria y se descarta al salir (PLAN-001 §E.3): el Bloc NO persiste
// el progreso parcial. Al terminar, el Bloc construye el
// `LessonCompletion` desde la sesión y llama a
// `ProgressCubit.completeLesson()` (I-F1-07, UN solo `update()` con
// persistencia) ANTES de emitir `LessonComplete`; la página de
// victoria solo muestra el `LessonResult`, nunca escribe. Así la
// finalización tiene un único punto de escritura y no hay doble
// guardado.
//
// Estados y eventos base definidos en F0 (no se renombran). F1 añade:
// - Estado `LessonNoHearts`: bloqueo de entrada con 0 vidas (modal sin
//   vidas; la UI es I-F1-06). El botón principal tras fallar con 0 vidas
//   se representa con `Feedback(outOfHearts: true)`.
// - Eventos `VoiceListenRequested` (micrófono / «Repetir») y
//   `SpeechErrorReceived` (error del reconocedor, p. ej. `no-speech`).
//
// Protocolo de respuestas (`AnswerSubmitted.answer`, para I-F1-06):
// - `learn`: cualquier valor (o `null`) → «¡Entendido!», avanza.
// - `quiz`/`pick`: `int` con el índice elegido (sobre las opciones ya
//   barajadas que muestra la UI).
// - `order`: `List<String>` con las fichas en orden, o `String` con la
//   frase completa.
// - `ltype`: `String` con el texto tecleado.
// - `speak`/`shadow`/`saypair`: `'skip'` (Saltar: avanza sin puntuar)
//   o `'continue'` (Continuar sin micrófono / sin intento: avanza sin
//   puntuar). Con intento, «Continuar» es `FeedbackDismissed` tras el
//   `Feedback` de voz (avanza con el mejor intento).
//
// Coordinación (las vidas viven en `UserProgress`, no en el Bloc):
// - Al entrar: `refreshHearts` (1 cada 30 min) y bloqueo con 0 vidas.
// - Fallo de oído en modo `lesson`: −1 vida vía `ProgressCubit.update()`.
//   La voz nunca toca las vidas.
// - `SpeechService.initialize()` al entrar al PRIMER ejercicio de voz
//   (no al arrancar): si devuelve `false` → modo escucha persistente
//   para toda la lección (se oye el modelo, avanza sin puntaje).
// - `VoiceAudioCache.stop()` + `TtsService.stop()` al salir de la
//   lección y al terminarla (call site de I-F1-03, ampliado en
//   I-F1-04c): el habla del modelo pasa por la caché (la leen los
//   widgets, no el Bloc), así que la parada debe detener también la
//   reproducción cacheada; el reconocedor se cancela al salir.

import 'dart:math';

import 'package:bloc/bloc.dart';
import 'package:tukispeak/core/audio/score_speech.dart';
import 'package:tukispeak/core/audio/speech_service.dart';
import 'package:tukispeak/core/audio/tts_service.dart';
import 'package:tukispeak/core/audio/voice_audio_cache.dart';
import 'package:tukispeak/features/learn/data/content_repository.dart';
import 'package:tukispeak/features/lesson/domain/exercise.dart';
import 'package:tukispeak/features/lesson/domain/finish_lesson.dart';
import 'package:tukispeak/features/lesson/domain/lesson_engine.dart';
import 'package:tukispeak/features/lesson/domain/lesson_result.dart';
import 'package:tukispeak/features/progress/presentation/progress_cubit.dart';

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
  const MicResultReceived({required this.transcript, this.score, this.words});

  /// Texto transcrito en el dispositivo.
  final String transcript;

  /// Puntaje de similitud 0–100 (umbral 75, C-6), o `null` si no aplica.
  final double? score;

  /// Puntaje por palabra del intento (`scoreSpeech().words`), o `null`
  /// si el intento llegó sin palabras (tests viejos): alimenta `wd`
  /// en la finalización (I-F1-07). Solo se conserva el MEJOR intento.
  final List<WordScore>? words;
}

/// El usuario toca el micrófono (o «Repetir» tras un intento de voz):
/// (re)inicia la escucha del ejercicio de voz actual.
final class VoiceListenRequested extends LessonEvent {
  const VoiceListenRequested();
}

/// Error del reconocedor durante una escucha de voz.
final class SpeechErrorReceived extends LessonEvent {
  const SpeechErrorReceived(this.error);

  final SpeechError error;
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
  const ExercisePresented({
    required this.exercise,
    this.done = 0,
    this.total = 0,
    this.hearts = maxHearts,
    this.listenMode = false,
    this.voiceBest,
    this.voiceTries = 0,
  });

  final Exercise exercise;

  /// Ejercicios completados / total inicial (barra `done/total`).
  final int done;
  final int total;

  /// Vidas actuales (de `UserProgress`, para la shell de I-F1-06).
  final int hearts;

  /// Modo escucha: sin micrófono (sin permiso o sin reconocimiento).
  /// Se oye el modelo y se avanza sin puntaje, sin perder vidas.
  final bool listenMode;

  /// Mejor intento del ejercicio de voz actual (0–100), o `null`.
  final int? voiceBest;

  /// Intentos del ejercicio de voz actual.
  final int voiceTries;
}

/// Comprobando la respuesta enviada.
final class AnswerChecking extends LessonState {
  const AnswerChecking();
}

/// Retroalimentación de la respuesta (correcta o no).
final class Feedback extends LessonState {
  const Feedback({
    this.correct,
    required this.exercise,
    this.done = 0,
    this.total = 0,
    this.hearts = maxHearts,
    this.outOfHearts = false,
    this.voiceBest,
    this.noSpeech = false,
    this.heard = '',
  });

  /// `true` = correcta, `false` = incorrecta, `null` = sin veredicto
  /// (p. ej. panel «No te escuché»).
  final bool? correct;

  /// Ejercicio que se acaba de responder.
  final Exercise exercise;

  /// Progreso y vidas tras aplicar la respuesta.
  final int done;
  final int total;
  final int hearts;

  /// Tras fallar con 0 vidas: el botón principal pasa a cerrar la
  /// lección + modal sin vidas (`lessons.js:269`; la UI es I-F1-06).
  final bool outOfHearts;

  /// Mejor intento de voz (0–100), si el feedback es de voz.
  final int? voiceBest;

  /// Panel «No te escuché» (`no-speech`): reintentar o saltar.
  final bool noSpeech;

  /// Lo que el reconocedor oyó («Escuché: …»), si es de voz.
  final String heard;
}

/// Lección terminada: el resultado sale aquí (la escritura es I-F1-07).
final class LessonComplete extends LessonState {
  const LessonComplete({required this.result});

  final LessonResult result;
}

/// Lección abandonada por el usuario (sesión descartada, sin guardar).
final class LessonAborted extends LessonState {
  const LessonAborted();
}

/// Bloqueo de entrada: 0 vidas al intentar empezar la lección
/// (`startLesson`, `lessons.js:81`; el modal lo dibuja I-F1-06).
final class LessonNoHearts extends LessonState {
  const LessonNoHearts();
}

/// Máquina de estados de la lección: motor completo F1 (I-F1-05).
class LessonBloc extends Bloc<LessonEvent, LessonState> {
  /// [contentRepository] carga la lección por slug; [speechService] y
  /// [ttsService] son opcionales: sin ellos la voz va en modo escucha
  /// y `stop()` no hace nada (útil en tests y en `pumpApp`).
  /// [voiceAudioCache] es la caché por la que hablan los widgets del
  /// modelo (I-F1-04c): el Bloc NO la usa para hablar — solo la para
  /// en `_stopAudio` al salir/completar, junto a `ttsService.stop()`
  /// y `speech.cancel()`. Sin ella, la parada de la caché no ocurre
  /// (los widgets hablarían igual, pero el audio cacheado no se
  /// detendría al cerrar la lección).
  /// [progressCubit] es la única fuente de vidas (`hearts`/`heartTs`);
  /// sin él las vidas son 5 fijas y no se persisten. [random] con
  /// semilla fija reproduce el barajado (tests); [nowMs] inyecta el
  /// reloj (regeneración de vidas en tests).
  LessonBloc({
    ContentRepository? contentRepository,
    SpeechService? speechService,
    TtsService? ttsService,
    VoiceAudioCache? voiceAudioCache,
    ProgressCubit? progressCubit,
    Random? random,
    int Function()? nowMs,
  }) : _contentRepository = contentRepository ?? ContentRepository(),
       _speech = speechService,
       _tts = ttsService,
       _cache = voiceAudioCache,
       _progress = progressCubit,
       _random = random ?? Random(),
       _nowMs = nowMs ?? (() => DateTime.now().millisecondsSinceEpoch),
       super(const LessonInitial()) {
    on<LessonStarted>(_onStarted);
    on<AnswerSubmitted>(_onAnswer);
    on<FeedbackDismissed>(_onFeedbackDismissed);
    on<LessonExited>(_onExited);
    on<MicResultReceived>(_onMicResult);
    on<VoiceListenRequested>(_onVoiceListen);
    on<SpeechErrorReceived>(_onSpeechError);
  }

  final ContentRepository _contentRepository;
  final SpeechService? _speech;
  final TtsService? _tts;
  final VoiceAudioCache? _cache;
  final ProgressCubit? _progress;
  final Random _random;
  final int Function() _nowMs;

  /// Sesión en curso (`L`, solo memoria; nunca se persiste).
  LessonSession? _session;

  /// Ítems del mazo de la lección en curso (`lessonItems`, I-F1-07):
  /// se calculan al cargar la lección y se entregan a `finishLesson`
  /// solo al terminarla (la primera compleción los crea en el mazo).
  List<DeckItem> _deckItems = const [];

  /// Unidad de la lección en curso + slugs de sus lecciones (trofeo
  /// de unidad, I-F1-07). En F1 la condición nunca se cumple (u0 tiene
  /// 3 lecciones y solo `novice-greetings` es jugable).
  String? _unitId;
  List<String> _unitLessonIds = const [];

  /// Ejercicios de voz completados con su mejor intento (I-F1-07):
  /// se alimenta al cerrar el feedback de voz y se entrega a
  /// `finishLesson` al terminar. En orden de finalización, igual que
  /// `session.speak` (mismos puntajes: `pron` coincide en ambos).
  List<VoiceAttempt> _completedVoice = [];

  /// Palabras del MEJOR intento del ejercicio de voz actual (I-F1-07):
  /// alimenta `wd` en la finalización. Se conserva solo el mejor
  /// intento (misma regla que `recordVoiceAttempt`).
  List<WordScore>? _voiceBestWords;

  /// Modo escucha persistente para toda la lección (C-6).
  bool _listenMode = false;

  /// `initialize()` ya se llamó (solo al primer ejercicio de voz).
  bool _speechInitialized = false;

  /// El `Feedback` visible es de voz (cerrarlo avanza con el mejor
  /// intento); si es `no-speech`, cerrarlo vuelve al ejercicio.
  bool _feedbackVoice = false;
  bool _feedbackNoSpeech = false;

  int _hearts() => _progress?.state.hearts ?? maxHearts;

  void _discardSession() {
    _session = null;
    _listenMode = false;
    _feedbackVoice = false;
    _feedbackNoSpeech = false;
    _deckItems = const [];
    _unitId = null;
    _unitLessonIds = const [];
    _completedVoice = [];
    _voiceBestWords = null;
  }

  /// Para todo el audio al salir/completar: cancela el reconocedor,
  /// detiene la reproducción cacheada (el habla del modelo pasa por
  /// la caché) y detiene el TTS en vivo. Cada parada va en su propio
  /// `try/catch`: un fallo en una no bloquea las demás ni el cierre.
  /// Los tres `stop()` son idempotentes (parar sin audio en curso no
  /// hace nada), así que llamar a ambos —caché y TTS en vivo— es
  /// seguro aunque solo uno de ellos esté sonando: tras cerrar la
  /// lección no queda audio sonando por ningún camino.
  Future<void> _stopAudio() async {
    try {
      await _speech?.cancel();
    } catch (_) {
      // Al salir, un fallo al cancelar no bloquea el cierre.
    }
    try {
      await _cache?.stop();
    } catch (_) {
      // Al salir, un fallo al parar la caché no bloquea el cierre.
    }
    try {
      await _tts?.stop();
    } catch (_) {
      // Al salir, un fallo al parar el TTS no bloquea el cierre.
    }
  }

  ExercisePresented _presented(LessonSession session) {
    final exercise = session.current!;
    return ExercisePresented(
      exercise: exercise,
      done: session.done,
      total: session.total,
      hearts: _hearts(),
      // Modo escucha: estado de la LECCIÓN, no del ejercicio (si el
      // reconocimiento falló, todos los ejercicios de voz van sin mic).
      listenMode: _listenMode,
      voiceBest: session.voiceBest,
      voiceTries: session.voiceTries,
    );
  }

  Future<void> _onStarted(
    LessonStarted event,
    Emitter<LessonState> emit,
  ) async {
    _discardSession();
    emit(const LessonLoading());

    // Regeneración al entrar (`refreshHearts`, `lessons.js:80`).
    final now = _nowMs();
    final progress = _progress;
    var hearts = progress?.state.hearts ?? maxHearts;
    var heartTs = progress?.state.heartTs ?? now;
    final refreshed = refreshHearts(
      hearts: hearts,
      heartTs: heartTs,
      nowMs: now,
    );
    if (progress != null &&
        (refreshed.hearts != hearts || refreshed.heartTs != heartTs)) {
      await progress.update(
        progress.state.copyWith(
          hearts: refreshed.hearts,
          heartTs: refreshed.heartTs,
        ),
      );
      hearts = refreshed.hearts;
    }

    // Bloqueo con 0 vidas (`startLesson`, `lessons.js:81`).
    if (hearts <= 0) {
      emit(const LessonNoHearts());
      return;
    }

    Map<String, dynamic>? lessonJson;
    try {
      final content = await _contentRepository.load();
      final lesson = content.lessonById(event.lessonId);
      lessonJson = lesson?.toJson();
      if (lesson != null && lessonJson != null) {
        // Mazo y unidad para la finalización (I-F1-07): se calculan
        // aquí y se usan solo al terminar la lección.
        _deckItems = lessonDeckItems(lessonJson, lesson.id);
        _unitId = lesson.unitId;
        _unitLessonIds =
            content
                .unitById(lesson.unitId)
                ?.lessons
                .map((l) => l.id)
                .toList() ??
            <String>[lesson.id];
      }
    } catch (_) {
      lessonJson = null;
    }
    if (lessonJson == null) {
      emit(const LessonAborted());
      return;
    }
    final queue = prepareLessonQueue(lessonJson, random: _random);
    if (queue.isEmpty) {
      emit(const LessonAborted());
      return;
    }
    _session = LessonSession.initial(
      lessonId: event.lessonId,
      queue: queue,
      startMs: now,
    );
    await _presentNext(emit);
  }

  /// Presenta el ejercicio actual, o termina la lección si la cola se
  /// vació. En voz, inicializa el reconocimiento solo la primera vez
  /// (salvo modo escucha); la escucha NO arranca sola (FIX-VOZ-001:
  /// mic manual, como la PWA «Toca para hablar»).
  Future<void> _presentNext(Emitter<LessonState> emit) async {
    final session = _session;
    if (session == null) return;
    if (session.isComplete) {
      final result = session.buildResult();
      final now = _nowMs();
      // Finalización (I-F1-07): el resultado pasa por `finishLesson`
      // y se aplica con UN solo `ProgressCubit.update()` (vía
      // `completeLesson`) ANTES de emitir `LessonComplete`. La sesión
      // ya es `null`: no hay re-entrada ni doble escritura. Sin
      // `ProgressCubit` no se escribe nada (como las vidas en F1-05).
      final completion = LessonCompletion(
        lessonId: session.lessonId,
        mode: session.mode,
        mistakes: session.mistakes,
        seconds: ((now - session.startMs) / 1000).round(),
        voiceAttempts: List<VoiceAttempt>.unmodifiable(_completedVoice),
        earOk: session.earOk,
        earN: session.earN,
        deckItems: _deckItems,
        unitId: _unitId,
        unitLessonIds: _unitLessonIds,
        nowMs: now,
      );
      _session = null;
      _completedVoice = [];
      _voiceBestWords = null;
      await _stopAudio();
      final progress = _progress;
      if (progress != null) {
        await progress.completeLesson(completion);
      }
      emit(LessonComplete(result: result));
      return;
    }
    final exercise = session.current!;
    if (isVoiceExercise(exercise)) {
      if (!_speechInitialized) {
        _speechInitialized = true;
        var ok = false;
        try {
          ok = _speech == null ? false : await _speech.initialize();
        } catch (_) {
          ok = false;
        }
        if (!ok) _listenMode = true;
      }
      if (_listenMode) {
        emit(_presented(session));
        return;
      }
      // FIX-VOZ-001 (mic manual): NO arrancar la escucha al presentar
      // (antes arrancaba sola y `pauseFor` la cerraba antes de que el
      // usuario hablara). La escucha arranca solo con
      // `VoiceListenRequested` (toque al micrófono).
      emit(_presented(session));
      return;
    }
    emit(_presented(session));
  }

  Future<void> _startListening(Exercise exercise) async {
    final speech = _speech;
    if (speech == null || _listenMode) return;
    final target = exercise.data['text']?.toString() ?? '';
    try {
      await speech.listen(
        onResult: (result) {
          final score = scoreSpeech(target, result.alternatives);
          add(
            MicResultReceived(
              transcript: result.transcript,
              score: score.pct.toDouble(),
              words: score.words,
            ),
          );
        },
        onError: (error) => add(SpeechErrorReceived(error)),
      );
    } catch (_) {
      add(const SpeechErrorReceived(SpeechError(SpeechErrorKind.unavailable)));
    }
  }

  Future<void> _onAnswer(
    AnswerSubmitted event,
    Emitter<LessonState> emit,
  ) async {
    final session = _session;
    final exercise = session?.current;
    if (session == null || exercise == null) return;
    if (state is! ExercisePresented) return;

    // `learn`: «¡Entendido!» → avanza sin puntaje ni feedback.
    if (exercise.kind == ExerciseKind.learn) {
      _session = session.applyLearn();
      await _presentNext(emit);
      return;
    }

    // Voz: «Saltar» / «Continuar» sin intento → avanza sin puntuar.
    // Con intento, «Continuar» es `FeedbackDismissed` (no llega aquí).
    if (isVoiceExercise(exercise)) {
      _session = session.skipVoice();
      _feedbackVoice = false;
      _feedbackNoSpeech = false;
      _voiceBestWords = null;
      await _presentNext(emit);
      return;
    }

    if (isEarExercise(exercise)) {
      final correct = checkEarAnswer(exercise, event.answer);
      emit(const AnswerChecking());
      var hearts = _hearts();
      if (!correct && session.mode == lessonMode) {
        final lost = loseHeart(
          hearts: hearts,
          heartTs: _progress?.state.heartTs ?? _nowMs(),
          nowMs: _nowMs(),
        );
        hearts = lost.hearts;
        final progress = _progress;
        if (progress != null) {
          await progress.update(
            progress.state.copyWith(hearts: lost.hearts, heartTs: lost.heartTs),
          );
        }
      }
      _session = session.applyEar(correct: correct);
      final next = _session!;
      _feedbackVoice = false;
      _feedbackNoSpeech = false;
      emit(
        Feedback(
          correct: correct,
          exercise: exercise,
          done: next.done,
          total: next.total,
          hearts: hearts,
          outOfHearts: !correct && hearts <= 0,
        ),
      );
      return;
    }

    // Kinds fuera de F1: avanzan como `learn`.
    _session = session.applyLearn();
    await _presentNext(emit);
  }

  Future<void> _onFeedbackDismissed(
    FeedbackDismissed event,
    Emitter<LessonState> emit,
  ) async {
    final session = _session;
    if (session == null || state is! Feedback) return;
    if (_feedbackNoSpeech) {
      // «No te escuché»: cerrar el panel vuelve al ejercicio, sin
      // avanzar y sin puntuar; el usuario reintenta con el micrófono.
      _feedbackNoSpeech = false;
      emit(_presented(session));
      return;
    }
    if (_feedbackVoice) {
      _feedbackVoice = false;
      // «Continuar» en voz: el mejor intento entra en la lista de
      // completados (I-F1-07; mismo momento en que `completeVoice`
      // lo mete en `session.speak`, así que `pron` coincide).
      final best = session.voiceBest;
      if (best != null) {
        _completedVoice.add(
          VoiceAttempt(pct: best, words: _voiceBestWords ?? const []),
        );
      }
      _voiceBestWords = null;
      _session = session.completeVoice();
    }
    await _presentNext(emit);
  }

  Future<void> _onExited(LessonExited event, Emitter<LessonState> emit) async {
    _discardSession();
    await _stopAudio();
    emit(const LessonAborted());
  }

  void _onMicResult(MicResultReceived event, Emitter<LessonState> emit) {
    final session = _session;
    final exercise = session?.current;
    if (session == null || exercise == null) return;
    if (!isVoiceExercise(exercise)) return;
    if (state is! ExercisePresented) return;
    final pct = event.score?.round();
    if (pct == null) return;
    // Solo se conservan las palabras del MEJOR intento (misma regla
    // que `recordVoiceAttempt`: `best == null || pct >= best`).
    final best = session.voiceBest;
    if (best == null || pct >= best) {
      _voiceBestWords = event.words;
    }
    _session = session.recordVoiceAttempt(pct);
    final updated = _session!;
    _feedbackVoice = true;
    _feedbackNoSpeech = false;
    emit(
      Feedback(
        correct: pct >= speechPassThreshold,
        exercise: exercise,
        done: updated.done,
        total: updated.total,
        hearts: _hearts(),
        voiceBest: updated.voiceBest,
        heard: event.transcript,
      ),
    );
  }

  Future<void> _onVoiceListen(
    VoiceListenRequested event,
    Emitter<LessonState> emit,
  ) async {
    final session = _session;
    final exercise = session?.current;
    if (session == null || exercise == null) return;
    if (!isVoiceExercise(exercise)) return;
    if (_listenMode) return;
    if (state is! ExercisePresented && state is! Feedback) return;
    // FIX-VOZ-001: al volver de un Feedback (Repetir / Intentar de
    // nuevo) hay que re-presentar el ejercicio; al tocar el mic sobre
    // un ejercicio ya presentado NO se re-emite el mismo estado
    // (`ExercisePresented` no implementa `==`, así que cada emisión
    // duplicaba la presentación en la secuencia F1-T17). La tarjeta
    // ya actualiza su estado local de escucha con el toque.
    if (state is Feedback) {
      _feedbackVoice = false;
      _feedbackNoSpeech = false;
      emit(_presented(session));
    }
    await _startListening(exercise);
  }

  void _onSpeechError(SpeechErrorReceived event, Emitter<LessonState> emit) {
    final session = _session;
    final exercise = session?.current;
    if (session == null || exercise == null) return;
    if (!isVoiceExercise(exercise)) return;
    if (state is! ExercisePresented && state is! Feedback) return;
    switch (event.error.kind) {
      case SpeechErrorKind.permissionDenied:
      case SpeechErrorKind.unavailable:
        // Sin micrófono → modo escucha persistente (C-6).
        _listenMode = true;
        emit(_presented(session));
      case SpeechErrorKind.noSpeech:
      case SpeechErrorKind.busy:
      case SpeechErrorKind.network:
      case SpeechErrorKind.unknown:
        _feedbackVoice = false;
        _feedbackNoSpeech = true;
        emit(
          Feedback(
            exercise: exercise,
            done: session.done,
            total: session.total,
            hearts: _hearts(),
            noSpeech: true,
          ),
        );
    }
  }
}
