// Barra de feedback de oído (F1-6, PLAN-001 §B.1; `feedback()`,
// `src/lessons.js:201-213`; `earResult`, `src/lessons.js:236-269`).
//
// Correcto/incorrecto + la respuesta correcta + (al fallar) el aviso
// de que el ejercicio se reencola al final de la lección + «Continuar»
// (cierra el feedback y avanza). Tras fallar con 0 vidas, el botón
// principal pasa a «Cerrar lección» (`lessons.js:269`): [onOutOfHearts]
// lo resuelve la página (modal sin vidas + salida); la barra no
// decide la navegación. El XP parcial no aplica en F1 (el XP solo se
// otorga en la victoria): [xp] existe para el futuro y solo se
// muestra cuando no es `null`.
//
// Sin lógica de negocio: no corrige ni puntúa; solo presenta el
// [Feedback] que emite el Bloc. La voz NO usa esta barra: su
// resultado y sus botones viven en [SpeakCard].

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart' hide Feedback;
import 'package:tukispeak/core/audio/voice_audio_cache.dart';
import 'package:tukispeak/core/theme/tuki_theme.dart';
import 'package:tukispeak/features/lesson/domain/exercise.dart';
import 'package:tukispeak/features/lesson/domain/lesson_engine.dart';
import 'package:tukispeak/features/lesson/presentation/lesson_bloc.dart';
import 'package:tukispeak/l10n/es_419.dart';

/// Respuesta correcta que se muestra en el feedback de oído (la que
/// la PWA pasa como `answerHTML` en `checkEar`, `lessons.js:271-281`).
String? _correctAnswerOf(Exercise exercise) {
  switch (exercise.kind) {
    case ExerciseKind.quiz:
      final question = exercise.data['question'];
      if (question is Map) {
        final opts = question['opts'];
        final a = (question['a'] as num?)?.toInt();
        if (opts is List && a != null && a >= 0 && a < opts.length) {
          return opts[a].toString();
        }
        return null;
      }
      final options = exercise.data['options'];
      final a = (exercise.data['answer'] as num?)?.toInt();
      if (options is List && a != null && a >= 0 && a < options.length) {
        return options[a].toString();
      }
      return null;
    case ExerciseKind.pick:
      final pair = exercise.data['pair'];
      final side = (exercise.data['side'] as num?)?.toInt();
      if (pair is List && side != null && side >= 0 && side < pair.length) {
        return pair[side].toString();
      }
      return null;
    case ExerciseKind.order:
    case ExerciseKind.ltype:
      return exercise.data['text']?.toString();
    case ExerciseKind.learn:
    case ExerciseKind.speak:
    case ExerciseKind.saypair:
    case ExerciseKind.shadow:
    case ExerciseKind.dialog:
      return null;
  }
}

/// Texto que se escucha en el feedback (`sayText` de la PWA).
String? _sayTextOf(Exercise exercise) {
  switch (exercise.kind) {
    case ExerciseKind.quiz:
      final question = exercise.data['question'];
      if (question is Map) return question['say']?.toString();
      return exercise.data['say']?.toString();
    case ExerciseKind.pick:
      final pair = exercise.data['pair'];
      final side = (exercise.data['side'] as num?)?.toInt();
      if (pair is List && side != null && side >= 0 && side < pair.length) {
        return pair[side].toString();
      }
      return null;
    case ExerciseKind.order:
    case ExerciseKind.ltype:
      return exercise.data['text']?.toString();
    case ExerciseKind.learn:
    case ExerciseKind.speak:
    case ExerciseKind.saypair:
    case ExerciseKind.shadow:
    case ExerciseKind.dialog:
      return null;
  }
}

/// Feedback de un ejercicio de oído: veredicto, respuesta correcta y
/// botón principal («Continuar», o «Cerrar lección» sin vidas).
class FeedbackBar extends StatelessWidget {
  const FeedbackBar({
    required this.feedback,
    this.xp,
    this.onOutOfHearts,
    super.key,
  });

  /// Feedback emitido por el Bloc (solo ejercicios de oído).
  final Feedback feedback;

  /// XP parcial, si aplica (en F1 siempre `null`: sin XP parcial).
  final int? xp;

  /// Qué hacer al tocar «Cerrar lección» (sin vidas): la página
  /// muestra el modal sin vidas y sale. Sin él, el botón no aparece.
  final VoidCallback? onOutOfHearts;

  @override
  Widget build(BuildContext context) {
    final correct = feedback.correct ?? false;
    final answer = _correctAnswerOf(feedback.exercise);
    final sayText = _sayTextOf(feedback.exercise);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: correct ? TukiColors.greenLight : TukiColors.redLight,
        borderRadius: BorderRadius.circular(TukiColors.radiusCard),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            correct ? Es419.feedbackCorrect : Es419.feedbackIncorrect,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          if (answer != null) ...[
            const SizedBox(height: 4),
            Text(Es419.feedbackAnswer(answer)),
          ],
          if (!correct && isEarExercise(feedback.exercise)) ...[
            const SizedBox(height: 4),
            Text(Es419.feedbackRequeued),
          ],
          if (xp != null) ...[
            const SizedBox(height: 8),
            Text(
              Es419.feedbackXp(xp!),
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              if (sayText != null && sayText.isNotEmpty)
                IconButton(
                  icon: const Text('🔊'),
                  tooltip: Es419.lessonListen,
                  onPressed: () =>
                      context.read<VoiceAudioCache>().speak(sayText, rate: 0.9),
                ),
              Expanded(
                child: FilledButton(
                  onPressed: feedback.outOfHearts
                      ? onOutOfHearts
                      : () => context.read<LessonBloc>().add(
                          const FeedbackDismissed(),
                        ),
                  child: Text(
                    feedback.outOfHearts
                        ? Es419.feedbackCloseLesson
                        : Es419.feedbackContinue,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
