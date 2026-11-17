// Tarjeta `quiz` (F1-6, PLAN-001 §B.1; RENDER.quiz, `src/lessons.js:346`).
//
// Opciones ya barajadas por el Bloc (`prepareLessonQueue` con remap de
// `a`): la tarjeta las muestra en el orden que recibe, sin reordenar.
// Selección local + «Comprobar» (deshabilitado sin selección, como el
// `footCheck` de la PWA). El fallo reencola el ejercicio (lo hace el
// motor, no la tarjeta): la [FeedbackBar] lo muestra y la barra
// `done/total` no avanza.
//
// El estado local (`_selected`) se reinicia en [didUpdateWidget]
// cuando cambia el ejercicio o cuando se cierra un feedback y se
// vuelve a presentar el mismo ejercicio (reencola al final de la
// cola): sin eso, el ejercicio reencolado mostraría la selección
// anterior. Durante el feedback, la opción elegida y la correcta se
// marcan (verde/roja) y las opciones se deshabilitan.
//
// Sin lógica de negocio: la corrección la hace el Bloc
// (`checkEarAnswer`); la tarjeta solo envía el índice elegido.

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart' hide Feedback;
import 'package:tukispeak/core/audio/voice_audio_cache.dart';
import 'package:tukispeak/core/theme/tuki_theme.dart';
import 'package:tukispeak/features/lesson/domain/exercise.dart';
import 'package:tukispeak/features/lesson/presentation/lesson_bloc.dart';
import 'package:tukispeak/l10n/es_419.dart';

/// Datos de un `quiz` en sus dos formas: fonético (`data['question']`
/// con `q`/`say`/`opts`/`a`, `buildQueue`) y vocabulario
/// (`data['question']` texto + `data['options']`/`data['answer']`).
({String question, String say, List<String> options, int answer}) quizDataOf(
  Exercise exercise,
) {
  final question = exercise.data['question'];
  if (question is Map) {
    return (
      question: question['q']?.toString() ?? '',
      say: question['say']?.toString() ?? '',
      options: (question['opts'] as List? ?? const [])
          .map((e) => e.toString())
          .toList(),
      answer: (question['a'] as num?)?.toInt() ?? 0,
    );
  }
  return (
    question: question?.toString() ?? '',
    say: exercise.data['say']?.toString() ?? '',
    options: (exercise.data['options'] as List? ?? const [])
        .map((e) => e.toString())
        .toList(),
    answer: (exercise.data['answer'] as num?)?.toInt() ?? 0,
  );
}

/// Quiz de opción múltiple (3 opciones en `novice-greetings`).
class QuizCard extends StatefulWidget {
  const QuizCard({
    required this.exercise,
    this.feedback,
    this.checking = false,
    super.key,
  });

  /// Ejercicio presentado (opciones ya barajadas).
  final Exercise exercise;

  /// Feedback del ejercicio, o `null` mientras se responde.
  final Feedback? feedback;

  /// `true` mientras el Bloc comprueba la respuesta.
  final bool checking;

  @override
  State<QuizCard> createState() => _QuizCardState();
}

class _QuizCardState extends State<QuizCard> {
  int? _selected;

  @override
  void didUpdateWidget(QuizCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Ejercicio nuevo, o el mismo reencolado tras el feedback: la
    // selección anterior no vale para la nueva presentación.
    if (!identical(widget.exercise, oldWidget.exercise) ||
        (oldWidget.feedback != null && widget.feedback == null)) {
      _selected = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = quizDataOf(widget.exercise);
    final feedback = widget.feedback;
    final locked = feedback != null || widget.checking;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            Es419.quizHeader,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(Es419.quizHint, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 12),
          Text(data.question, style: Theme.of(context).textTheme.titleLarge),
          if (data.say.isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                IconButton(
                  icon: const Text('🔊'),
                  tooltip: Es419.lessonListen,
                  onPressed: () => context.read<VoiceAudioCache>().speak(
                    data.say,
                    rate: 0.9,
                  ),
                ),
                IconButton(
                  icon: const Text('🐢'),
                  tooltip: Es419.lessonListenSlow,
                  onPressed: () => context.read<VoiceAudioCache>().speak(
                    data.say,
                    rate: 0.54,
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          ...data.options.indexed.map((entry) {
            final (index, option) = entry;
            final isSelected = _selected == index;
            final isCorrect = index == data.answer;
            Color? background;
            if (feedback != null) {
              if (isCorrect) {
                background = TukiColors.greenLight;
              } else if (isSelected) {
                background = TukiColors.redLight;
              }
            } else if (isSelected) {
              background = TukiColors.card2;
            }
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    backgroundColor: background,
                    side: BorderSide(
                      color: isSelected ? TukiColors.plum : TukiColors.line,
                      width: isSelected ? 2 : 1,
                    ),
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(
                        TukiColors.radiusSmall,
                      ),
                    ),
                  ),
                  onPressed: locked
                      ? null
                      : () => setState(() => _selected = index),
                  child: Text(option),
                ),
              ),
            );
          }),
          const SizedBox(height: 8),
          if (feedback == null)
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _selected == null || widget.checking
                    ? null
                    : () => context.read<LessonBloc>().add(
                        AnswerSubmitted(answer: _selected),
                      ),
                child: const Text(Es419.lessonCheck),
              ),
            ),
        ],
      ),
    );
  }
}
