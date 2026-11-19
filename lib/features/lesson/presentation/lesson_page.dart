// Shell de lección (F1-6, PLAN-001 §B.1; `lessonShell`, `src/lessons.js:90`).
//
// Barra `done/total`, corazones, ✕ con confirmación (descarta la
// lección sin guardar parcial, `closeLesson`, `src/main.js:684`),
// victoria con XP/monedas del `LessonComplete(result)` y modal sin
// vidas (textos en `es_419.dart`).
//
// ---- Protocolo contra el Bloc (I-F1-05, vinculante) ----
// - `learn`: `AnswerSubmitted(null)` («¡Entendido!»).
// - `quiz`/`pick`: `AnswerSubmitted(int)` con el índice elegido (sobre
//   las opciones ya barajadas que muestra la UI).
// - `order`: `AnswerSubmitted(List<String>)` con las fichas en orden.
// - Voz (`speak`/`shadow`): `'skip'` / `'continue'` avanzan sin
//   puntuar; «Repetir»/micrófono = `VoiceListenRequested`; «Continuar»
//   con intento = `FeedbackDismissed` (avanza con el mejor intento).
// - «Continuar» tras un feedback de oído = `FeedbackDismissed`.
// - `AnswerSubmitted` durante `LessonLoading` se ignora: la UI solo
//   responde desde `ExercisePresented` (por eso la página no muestra
//   botones de respuesta mientras carga).
// - `ExercisePresented` y `Feedback` llevan `done/total/hearts` (+
//   `listenMode`/`voiceBest`/`noSpeech`/`outOfHearts`/`heard`): la
//   barra y los corazones se leen de ahí, nunca del `ProgressCubit`
//   directamente (salvo los minutos del modal sin vidas).
// - `listenMode` es estado de la LECCIÓN: en `true` en todos los
//   ejercicios de voz una vez entrado (no por ejercicio).
// - `Feedback(outOfHearts: true)`: el botón principal pasa a cerrar
//   la lección + modal sin vidas (`lessons.js:269`).
// - `LessonNoHearts`: bloqueo de entrada con 0 vidas.
//
// ---- Audio al salir ----
// El Bloc ya para el audio en TODOS los caminos de salida de la UI:
// `LessonExited` (✕ confirmada, atrás confirmada, modal sin vidas) y
// `LessonComplete` llaman a `cache.stop()` + `tts.stop()` +
// `speech.cancel()` (`lesson_bloc.dart`, `_stopAudio`, I-F1-04c: el
// habla del modelo pasa por la caché, así que la parada cubre ambos).
// Esta página NO lo duplica en `dispose`: el único `pop` de la ruta
// pasa por esos estados terminales (el `PopScope` bloquea cualquier
// otra salida mientras la lección está en curso). Verificado en
// `lesson_page_test.dart` (`FakeTtsService.stopCalls == 1` y
// `FakeVoiceAudioCache.stopCalls == 1` al salir).
//
// ---- Persistencia ----
// La victoria solo MUESTRA `LessonComplete(result)`. La escritura del
// progreso (`finishLesson`, `done`, mazo, racha) la hace el Bloc
// ANTES de emitir `LessonComplete` (`ProgressCubit.completeLesson`,
// I-F1-07); esta página no escribe nada.
//
// La abre I-F1-08 (Aprender → lección) con `LessonPage.route(id)`;
// la lección solo se abre con el contenido ya cargado.

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart' hide Feedback;
import 'package:tukispeak/core/theme/tuki_theme.dart';
import 'package:tukispeak/core/widgets/error_screen.dart';
import 'package:tukispeak/core/widgets/loading_view.dart';
import 'package:tukispeak/features/content/presentation/content_bloc.dart';
import 'package:tukispeak/features/learn/domain/lesson.dart';
import 'package:tukispeak/features/lesson/domain/exercise.dart';
import 'package:tukispeak/features/lesson/domain/lesson_engine.dart';
import 'package:tukispeak/features/lesson/domain/lesson_result.dart';
import 'package:tukispeak/features/lesson/domain/scoring.dart';
import 'package:tukispeak/features/lesson/presentation/lesson_bloc.dart';
import 'package:tukispeak/features/lesson/presentation/widgets/feedback_bar.dart';
import 'package:tukispeak/features/lesson/presentation/widgets/learn_card.dart';
import 'package:tukispeak/features/lesson/presentation/widgets/order_card.dart';
import 'package:tukispeak/features/lesson/presentation/widgets/quiz_card.dart';
import 'package:tukispeak/features/lesson/presentation/widgets/speak_card.dart';
import 'package:tukispeak/features/progress/presentation/progress_cubit.dart';
import 'package:tukispeak/l10n/es_419.dart';

/// Página de una lección en curso (shell + ejercicio + feedback).
class LessonPage extends StatefulWidget {
  const LessonPage({required this.lessonId, super.key});

  /// Slug estable de la lección (p. ej. `novice-greetings`).
  final String lessonId;

  /// Ruta para abrir la lección (la usa I-F1-08 desde Aprender).
  static Route<void> route(String lessonId) {
    return MaterialPageRoute<void>(
      builder: (_) => LessonPage(lessonId: lessonId),
    );
  }

  @override
  State<LessonPage> createState() => _LessonPageState();
}

class _LessonPageState extends State<LessonPage> {
  /// La ruta solo se puede cerrar cuando la lección terminó o se
  /// abandonó (`PopScope` bloquea el resto de salidas).
  bool _allowPop = false;

  /// Último ejercicio presentado (para seguir mostrándolo mientras el
  /// Bloc comprueba la respuesta, `AnswerChecking` no lleva ejercicio).
  ExercisePresented? _presented;

  /// El modal sin vidas solo se muestra una vez por entrada.
  bool _noHeartsShown = false;

  @override
  void initState() {
    super.initState();
    context.read<LessonBloc>().add(LessonStarted(lessonId: widget.lessonId));
  }

  /// Minutos hasta la próxima vida (para el modal sin vidas).
  int _minutesToNextHeart() {
    final progress = context.read<ProgressCubit>().state;
    final now = DateTime.now().millisecondsSinceEpoch;
    final remaining = progress.heartTs + heartRegenMs - now;
    return (remaining / 60000).ceil().clamp(1, 30);
  }

  /// Modal sin vidas + salida (tras fallar con 0 vidas o al entrar
  /// con 0 vidas): primero el modal, al cerrarlo se abandona.
  Future<void> _showNoHeartsAndExit() async {
    if (_noHeartsShown) return;
    _noHeartsShown = true;
    final minutes = _minutesToNextHeart();
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text(Es419.lessonNoHeartsTitle),
        content: Text(Es419.lessonNoHeartsBody(minutes)),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text(Es419.lessonNoHeartsClose),
          ),
        ],
      ),
    );
    if (!mounted) return;
    context.read<LessonBloc>().add(const LessonExited());
  }

  /// ✕ / atrás: confirmación; solo se sale con el sí explícito.
  Future<void> _confirmExit() async {
    final exit = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text(Es419.lessonExitTitle),
        content: const Text(Es419.lessonExitBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text(Es419.lessonExitCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text(Es419.lessonExitConfirm),
          ),
        ],
      ),
    );
    if (exit == true && mounted) {
      context.read<LessonBloc>().add(const LessonExited());
    }
  }

  void _onLessonState(BuildContext context, LessonState state) {
    switch (state) {
      case ExercisePresented():
        setState(() => _presented = state);
      case LessonComplete():
        // La escritura del progreso ya está hecha ANTES de este
        // estado: el Bloc construye el `LessonCompletion` desde la
        // sesión y llama a `ProgressCubit.completeLesson()` (I-F1-07)
        // antes de emitir `LessonComplete`. Esta página solo muestra
        // la victoria; no escribe nada.
        setState(() => _allowPop = true);
      case LessonAborted():
        setState(() => _allowPop = true);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) Navigator.of(context).pop();
        });
      case LessonNoHearts():
        _showNoHeartsAndExit();
      case LessonInitial():
      case LessonLoading():
      case AnswerChecking():
      case Feedback():
        break;
    }
  }

  Widget _exerciseCard(
    BuildContext context,
    Exercise exercise, {
    Lesson? lesson,
    Feedback? feedback,
    bool checking = false,
    bool listenMode = false,
  }) {
    switch (exercise.kind) {
      case ExerciseKind.learn:
        if (lesson == null) return const LoadingView();
        return LearnCard(lesson: lesson);
      case ExerciseKind.quiz:
        return QuizCard(
          exercise: exercise,
          feedback: feedback,
          checking: checking,
        );
      case ExerciseKind.order:
        return OrderCard(
          exercise: exercise,
          feedback: feedback,
          checking: checking,
        );
      case ExerciseKind.speak:
      case ExerciseKind.shadow:
        return SpeakCard(
          exercise: exercise,
          feedback: feedback,
          listenMode: listenMode,
        );
      case ExerciseKind.pick:
      case ExerciseKind.ltype:
      case ExerciseKind.saypair:
      case ExerciseKind.dialog:
        // Fuera de F1 (no aparecen en `novice-greetings`): avance
        // defensivo como `learn`, igual que hace el Bloc.
        return Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(exercise.kind.name),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => context.read<LessonBloc>().add(
                    const AnswerSubmitted(answer: null),
                  ),
                  child: const Text(Es419.lessonUnderstood),
                ),
              ),
            ],
          ),
        );
    }
  }

  Widget _header({required int done, required int total, required int hearts}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 16, 0),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.close),
            tooltip: Es419.lessonClose,
            onPressed: _confirmExit,
          ),
          Expanded(
            child: Column(
              children: [
                LinearProgressIndicator(
                  value: total > 0 ? done / total : 0,
                  backgroundColor: TukiColors.line,
                ),
                const SizedBox(height: 4),
                Text(
                  Es419.lessonProgress(done, total),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(Es419.lessonHearts(hearts)),
        ],
      ),
    );
  }

  Widget _scrollable(Widget child) {
    return SingleChildScrollView(child: child);
  }

  /// Cuerpo de ejercicio: cabecera + tarjeta + (solo en feedback de
  /// oído) barra de feedback.
  ///
  /// La tarjeta ocupa SIEMPRE la misma posición del árbol (hija 0 de
  /// la `Column` dentro del scroll) en los tres estados
  /// (`ExercisePresented`, `AnswerChecking`, `Feedback`): si la
  /// posición cambiara, Flutter remontaría la tarjeta y perdería su
  /// estado local (selección del quiz, intentos de voz, fichas).
  Widget _lessonBody({
    required Exercise exercise,
    required int done,
    required int total,
    required int hearts,
    required Lesson? lesson,
    Feedback? feedback,
    bool checking = false,
    bool listenMode = false,
  }) {
    return Column(
      children: [
        _header(done: done, total: total, hearts: hearts),
        Expanded(
          child: _scrollable(
            Column(
              children: [
                _exerciseCard(
                  context,
                  exercise,
                  lesson: lesson,
                  feedback: feedback,
                  checking: checking,
                  listenMode: listenMode,
                ),
                if (feedback != null && isEarExercise(exercise))
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: FeedbackBar(
                      feedback: feedback,
                      onOutOfHearts: _showNoHeartsAndExit,
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (checking) const LinearProgressIndicator(),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _allowPop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmExit();
      },
      child: Scaffold(
        body: SafeArea(
          child: BlocListener<LessonBloc, LessonState>(
            listener: _onLessonState,
            // La página depende de DOS blocs: el contenido (para la
            // tarjeta `learn`, que necesita el `Lesson` completo) y la
            // lección. Sin el `BlocBuilder` exterior, si la página se
            // construye antes de que el contenido cargue, la tarjeta
            // `learn` se quedaría en `LoadingView` para siempre: el
            // `BlocBuilder` interior no se entera de que el contenido
            // llegó.
            child: BlocBuilder<ContentBloc, ContentState>(
              builder: (context, contentState) {
                final lesson = contentState is ContentLoaded
                    ? contentState.content.lessonById(widget.lessonId)
                    : null;
                if (contentState is ContentError) {
                  return ErrorScreen(
                    message: contentState.failure.messageEs,
                    onRetry: () => context.read<ContentBloc>().add(
                      const ContentRequested(),
                    ),
                  );
                }
                return BlocBuilder<LessonBloc, LessonState>(
                  builder: (context, state) {
                    return switch (state) {
                      LessonInitial() || LessonLoading() => const LoadingView(),
                      LessonAborted() => const SizedBox.shrink(),
                      LessonNoHearts() => Center(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(
                            Es419.lessonNoHeartsTitle,
                            style: Theme.of(context).textTheme.titleLarge,
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                      ExercisePresented(
                        :final exercise,
                        :final done,
                        :final total,
                        :final hearts,
                        :final listenMode,
                      ) =>
                        _lessonBody(
                          exercise: exercise,
                          done: done,
                          total: total,
                          hearts: hearts,
                          lesson: lesson,
                          listenMode: listenMode,
                        ),
                      AnswerChecking() =>
                        _presented == null
                            ? const LoadingView()
                            : _lessonBody(
                                exercise: _presented!.exercise,
                                done: _presented!.done,
                                total: _presented!.total,
                                hearts: _presented!.hearts,
                                lesson: lesson,
                                checking: true,
                                listenMode: _presented!.listenMode,
                              ),
                      Feedback(
                        :final exercise,
                        :final done,
                        :final total,
                        :final hearts,
                      ) =>
                        _lessonBody(
                          exercise: exercise,
                          done: done,
                          total: total,
                          hearts: hearts,
                          lesson: lesson,
                          feedback: state,
                        ),
                      LessonComplete(:final result) => _VictoryView(
                        result: result,
                      ),
                    };
                  },
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// Victoria (`finishLesson`, `src/main.js:737-772`): XP, monedas,
/// pronunciación y errores del [LessonResult]. Sin tarjetas de Oído
/// ni Tiempo: el resultado no los lleva (contrato de I-F1-07).
class _VictoryView extends StatelessWidget {
  const _VictoryView({required this.result});

  final LessonResult result;

  @override
  Widget build(BuildContext context) {
    final pron = result.pronScore;
    return SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const SizedBox(height: 24),
            const Text('🏆', style: TextStyle(fontSize: 64)),
            const SizedBox(height: 12),
            Text(
              Es419.victoryTitle,
              style: Theme.of(context).textTheme.headlineSmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              result.perfect
                  ? Es419.victoryQuotePerfect
                  : Es419.victoryQuoteDone,
              textAlign: TextAlign.center,
            ),
            if (result.perfect) ...[
              const SizedBox(height: 12),
              Text(
                Es419.victoryPerfectBadge,
                style: const TextStyle(fontWeight: FontWeight.w800),
                textAlign: TextAlign.center,
              ),
            ],
            if (pron != null && pron >= goldPronThreshold) ...[
              const SizedBox(height: 8),
              Text(
                Es419.victoryGoldBadge(pron),
                style: const TextStyle(fontWeight: FontWeight.w800),
                textAlign: TextAlign.center,
              ),
            ],
            const SizedBox(height: 20),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              alignment: WrapAlignment.center,
              children: [
                _RewardCard(
                  label: Es419.victoryXpLabel,
                  value: '+${result.xp}',
                ),
                _RewardCard(
                  label: Es419.victoryCoinsLabel,
                  value: '+${result.coins} 🪙',
                ),
                _RewardCard(
                  label: Es419.victoryPronLabel,
                  value: pron == null
                      ? Es419.victoryPronEmpty
                      : Es419.victoryPronValue(pron),
                ),
                _RewardCard(
                  label: Es419.victoryErrorsLabel,
                  value: '${result.errors}',
                ),
              ],
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text(Es419.victoryFinish),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RewardCard extends StatelessWidget {
  const _RewardCard({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(TukiColors.radiusCard),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Column(
          children: [
            Text(label, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 4),
            Text(
              value,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
            ),
          ],
        ),
      ),
    );
  }
}
