// Tarjeta de voz: `speak` y `shadow` comparten este renderer (F1-6,
// PLAN-001 §B.1/B.5; RENDER.speak = RENDER.shadow, `src/lessons.js:395`).
//
// Estados del micrófono (lo que el protocolo del Bloc permite
// expresar):
// - Presentado (micrófono): la tarjeta nace en reposo (FIX-VOZ-001:
//   mic manual — antes el Bloc arrancaba la escucha al presentar el
//   ejercicio y `pauseFor` la cerraba antes de que el usuario
//   hablara). Tocar el micrófono arranca la escucha; un segundo toque
//   es la parada manual (PWA `micManualStop`) y otro toque vuelve a
//   escuchar (`VoiceListenRequested` en los tres casos).
// - Resultado (`Feedback` con `voiceBest`): puntaje, colores por
//   palabra (recalculados en la tarjeta con `scoreSpeech` sobre la
//   transcripción oída — el `Feedback` solo lleva el mejor puntaje y
//   lo oído, no las palabras), «Mejor intento», «Repite:» con las
//   palabras en rojo/amarillo, «Repetir» / «Continuar». No hay estado
//   «puntuando» intermedio: el Bloc emite el `Feedback` directo al
//   recibir el resultado (divergencia documentada, no hay estado que
//   lo represente).
// - «No te escuché» (`Feedback` con `noSpeech`): «Intentar de nuevo»
//   / «Saltar».
// - Modo escucha (`listenMode`, sin permiso o sin reconocimiento):
//   banner sin puntaje con «Continuar sin micrófono» / «Saltar»;
//   avanza sin puntuar, sin perder vidas (C-6).
//
// Los intentos se cuentan en la tarjeta (`_tries`, un `Feedback` con
// puntaje por intento): el `Feedback` no lleva el contador y el
// `ExercisePresented` anterior aún no lo refleja. Se reinicia al
// cambiar de ejercicio; «Repetir» lo conserva.
//
// Sin lógica de negocio: la puntuación y el mejor intento los calcula
// el Bloc (`scoreSpeech` + `recordVoiceAttempt`); la tarjeta solo
// vuelve a alinear lo oído para pintar las palabras, y dispara
// eventos del Bloc. El micrófono nunca se toca desde aquí: lo maneja
// el Bloc vía [SpeechService].

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart' hide Feedback;
import 'package:tukispeak/core/audio/score_speech.dart' hide Alignment;
import 'package:tukispeak/core/audio/voice_audio_cache.dart';
import 'package:tukispeak/core/theme/tuki_theme.dart';
import 'package:tukispeak/features/lesson/domain/exercise.dart';
import 'package:tukispeak/features/lesson/presentation/lesson_bloc.dart';
import 'package:tukispeak/l10n/es_419.dart';

/// Color de UI de una palabra puntuada (`colorOf`, `utils.js:73`).
Color wordColor(WordColor color) {
  return switch (color) {
    WordColor.green => TukiColors.green,
    WordColor.yellow => TukiColors.orange,
    WordColor.red => TukiColors.red,
  };
}

/// Ejercicio de voz (`speak` word/sentence o `shadow`).
class SpeakCard extends StatefulWidget {
  const SpeakCard({
    required this.exercise,
    this.feedback,
    this.listenMode = false,
    super.key,
  });

  /// Ejercicio presentado (`data['text']` es el objetivo).
  final Exercise exercise;

  /// Feedback del ejercicio, o `null` mientras se escucha.
  final Feedback? feedback;

  /// Modo escucha de la lección (sin micrófono): banner sin puntaje.
  final bool listenMode;

  @override
  State<SpeakCard> createState() => _SpeakCardState();
}

class _SpeakCardState extends State<SpeakCard> {
  /// FIX-VOZ-001 (mic manual): la tarjeta nace en reposo; la escucha
  /// arranca solo al tocar el micrófono (antes nacía escuchando).
  bool _listening = false;

  /// Intentos con resultado en este ejercicio (ver cabecera).
  int _tries = 0;

  @override
  void didUpdateWidget(SpeakCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.exercise, oldWidget.exercise)) {
      // Ejercicio nuevo: mic en reposo (FIX-VOZ-001, mic manual),
      // intentos a cero.
      _listening = false;
      _tries = 0;
      return;
    }
    final wasFeedback = oldWidget.feedback != null;
    final isFeedback = widget.feedback != null;
    if (!wasFeedback && isFeedback) {
      // Llegó un resultado: ya no se escucha; cuenta el intento
      // solo si puntuó (el panel «No te escuché» no es un intento).
      _listening = false;
      if (widget.feedback!.voiceBest != null) _tries++;
    } else if (wasFeedback && !isFeedback) {
      // «Repetir» / «Intentar de nuevo»: se vuelve a escuchar.
      _listening = true;
    }
  }

  bool get _isShadow => widget.exercise.kind == ExerciseKind.shadow;

  String get _target => widget.exercise.data['text']?.toString() ?? '';

  String get _meaning => widget.exercise.data['es']?.toString() ?? '';

  /// Habla del modelo por la caché (I-F1-04c): mismo `_speak` en
  /// escucha normal y en modo escucha — en modo escucha el modelo es
  /// la única voz, así que también pasa por la caché.
  Future<void> _speak(String text, double rate) {
    return context.read<VoiceAudioCache>().speak(text, rate: rate);
  }

  void _listen() {
    setState(() => _listening = !_listening);
    context.read<LessonBloc>().add(const VoiceListenRequested());
  }

  void _repeat() {
    setState(() => _listening = true);
    context.read<LessonBloc>().add(const VoiceListenRequested());
  }

  @override
  Widget build(BuildContext context) {
    final feedback = widget.feedback;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _isShadow ? Es419.speakShadowHeader : Es419.speakHeader,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            _isShadow ? Es419.speakShadowHint : Es419.speakHint,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          Text(
            _isShadow
                ? Es419.speakShadowTitle
                : widget.exercise.data['variant'] == 'sentence'
                ? Es419.speakSentenceTitle
                : Es419.speakWordTitle,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          if (feedback != null && feedback.noSpeech)
            _NoSpeechPanel(onRetry: _repeat)
          else if (feedback != null && feedback.voiceBest != null)
            _VoiceResult(
              target: _target,
              feedback: feedback,
              tries: _tries,
              onRepeat: _repeat,
              onSpeakSlow: (word) => _speak(word, 0.54),
            )
          else if (widget.listenMode)
            _ListenModePanel(
              target: _target,
              onListen: () => _speak(_target, 0.9),
              onSlow: () => _speak(_target, 0.54),
            )
          else
            _ListeningBody(
              target: _target,
              meaning: _meaning,
              isShadow: _isShadow,
              listening: _listening,
              onMicTap: _listen,
              onListen: () => _speak(_target, 0.9),
              onSlow: () => _speak(_target, 0.54),
              onWordTap: (word) => _speak(word, 0.54),
            ),
        ],
      ),
    );
  }
}

/// Cuerpo en escucha: objetivo con palabras tocables (lento), modelo
/// 🔊/🐢, micrófono con estado y «Saltar».
class _ListeningBody extends StatelessWidget {
  const _ListeningBody({
    required this.target,
    required this.meaning,
    required this.isShadow,
    required this.listening,
    required this.onMicTap,
    required this.onListen,
    required this.onSlow,
    required this.onWordTap,
  });

  final String target;
  final String meaning;
  final bool isShadow;
  final bool listening;
  final VoidCallback onMicTap;
  final VoidCallback onListen;
  final VoidCallback onSlow;
  final void Function(String word) onWordTap;

  @override
  Widget build(BuildContext context) {
    final words = target
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Card(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(TukiColors.radiusCard),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 4,
                  children: words
                      .map(
                        (word) => TextButton(
                          onPressed: () => onWordTap(word),
                          child: Text(
                            word,
                            style: const TextStyle(fontSize: 20),
                          ),
                        ),
                      )
                      .toList(),
                ),
                if (meaning.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(meaning, style: Theme.of(context).textTheme.bodySmall),
                ],
                const SizedBox(height: 8),
                Row(
                  children: [
                    IconButton(
                      icon: const Text('🔊'),
                      tooltip: Es419.lessonListen,
                      onPressed: onListen,
                    ),
                    IconButton(
                      icon: const Text('🐢'),
                      tooltip: Es419.lessonListenSlow,
                      onPressed: onSlow,
                    ),
                    Expanded(
                      child: Text(
                        isShadow
                            ? Es419.speakShadowListenHint
                            : Es419.speakListenHint,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: onMicTap,
            child: Text(listening ? Es419.speakMicStop : Es419.speakMicTap),
          ),
        ),
        if (listening) ...[
          const SizedBox(height: 8),
          Text(
            Es419.speechListening,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: () => context.read<LessonBloc>().add(
              const AnswerSubmitted(answer: 'skip'),
            ),
            child: const Text(Es419.speechSkip),
          ),
        ),
      ],
    );
  }
}

/// Resultado de un intento de voz: puntaje, colores por palabra,
/// «Mejor intento», lo oído, «Repite:» y «Repetir» / «Continuar».
class _VoiceResult extends StatelessWidget {
  const _VoiceResult({
    required this.target,
    required this.feedback,
    required this.tries,
    required this.onRepeat,
    required this.onSpeakSlow,
  });

  final String target;
  final Feedback feedback;
  final int tries;
  final VoidCallback onRepeat;
  final void Function(String word) onSpeakSlow;

  @override
  Widget build(BuildContext context) {
    final best = feedback.voiceBest!;
    final pass = feedback.correct ?? best >= speechPassThreshold;
    // Colores por palabra y puntaje del ÚLTIMO intento: se realinea lo
    // oído con el objetivo (ver cabecera). El número grande es el del
    // último intento (`r.pct`, PWA `onSpeechResult`); el mejor va en
    // la línea «Mejor intento» (`voiceBest` del Bloc).
    final scored = scoreSpeech(target, [
      SpeechAlternative(transcript: feedback.heard),
    ]);
    final latest = scored.pct;
    final retryWords = scored.words
        .where((w) => w.color != WordColor.green)
        .map((w) => w.token)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Card(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(TukiColors.radiusCard),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      Es419.speakScorePct(latest),
                      style: TextStyle(
                        fontSize: 40,
                        fontWeight: FontWeight.w900,
                        color: pass
                            ? TukiColors.greenDark
                            : latest >= 50
                            ? TukiColors.orangeDark
                            : TukiColors.redDark,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(Es419.speakBestAttempt(best, tries)),
                          const SizedBox(height: 4),
                          Text(
                            Es419.speakLegend,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                RichText(
                  key: const ValueKey('speak-target-words'),
                  text: TextSpan(
                    style: DefaultTextStyle.of(context).style
                        .copyWith(fontSize: 20, fontWeight: FontWeight.w800),
                    children: scored.words
                        .map(
                          (w) => TextSpan(
                            text: '${w.token} ',
                            style: TextStyle(color: wordColor(w.color)),
                          ),
                        )
                        .toList(),
                  ),
                ),
                const SizedBox(height: 8),
                Text(Es419.speakHeard(feedback.heard)),
                if (retryWords.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(Es419.speakRepeatWords),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Wrap(
                          spacing: 4,
                          children: retryWords
                              .map(
                                (word) => TextButton(
                                  onPressed: () => onSpeakSlow(word),
                                  child: Text('$word 🐢'),
                                ),
                              )
                              .toList(),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          pass
              ? latest >= 90
                    ? Es419.speakPassGreat
                    : Es419.speakPassOk
              : Es419.speakFailTitle,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        Text(pass ? Es419.speakPassHint : Es419.speakFailHint),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: onRepeat,
                child: const Text(Es419.speakRepeat),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(
                onPressed: () =>
                    context.read<LessonBloc>().add(const FeedbackDismissed()),
                child: const Text(Es419.speakContinue),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Panel «No te escuché» (`renderSpeechError`, `lessons.js:522`).
class _NoSpeechPanel extends StatelessWidget {
  const _NoSpeechPanel({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          Es419.speechNoSpeechTitle,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 4),
        Text(Es419.speechNoSpeechBody),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => context.read<LessonBloc>().add(
                  const AnswerSubmitted(answer: 'skip'),
                ),
                child: const Text(Es419.speechSkip),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(
                onPressed: onRetry,
                child: const Text(Es419.speechRetry),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Panel de modo escucha (`renderNoPerm`, `lessons.js:506`): sin
/// micrófono, sin puntaje, sin perder vidas.
class _ListenModePanel extends StatelessWidget {
  const _ListenModePanel({
    required this.target,
    required this.onListen,
    required this.onSlow,
  });

  final String target;
  final VoidCallback onListen;
  final VoidCallback onSlow;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Card(
          color: TukiColors.card2,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(TukiColors.radiusCard),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  Es419.speechNoPermTitle,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text(Es419.speechNoPermBody),
                const SizedBox(height: 12),
                Row(
                  children: [
                    OutlinedButton(
                      onPressed: onListen,
                      child: const Text(Es419.speakListen),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton(
                      onPressed: onSlow,
                      child: const Text(Es419.speakSlow),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: () => context.read<LessonBloc>().add(
              const AnswerSubmitted(answer: 'continue'),
            ),
            child: const Text(Es419.speechContinueWithoutMic),
          ),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: () => context.read<LessonBloc>().add(
              const AnswerSubmitted(answer: 'skip'),
            ),
            child: const Text(Es419.speechSkip),
          ),
        ),
      ],
    );
  }
}
