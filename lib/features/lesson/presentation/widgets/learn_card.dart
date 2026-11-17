// Tarjeta `learn` (F1-6, PLAN-001 §B.1; RENDER.learn, `src/lessons.js:290`).
//
// Presenta el sonido: `expl` + `mouth` + `pairLabels` + ejemplos con
// 🔊 (rate 0.9) / 🐢 (rate 0.54 = 0.9 × 0.6, como la PWA).
// Sin animación SVG de boca en F1
// (PLAN-001 §A.2): los fotogramas de `mouths[id]` se muestran como
// texto (`mouth` + `pairLabels`). El botón «¡Entendido!» avanza sin
// puntaje: el Bloc lo trata como `learn` (`AnswerSubmitted(null)`).
//
// Sin lógica de negocio: solo presenta el [Lesson] que le pasa la
// [LessonPage] (resuelto desde el [ContentBloc]) y dispara eventos
// del [LessonBloc]; el audio del modelo pasa por [VoiceAudioCache]
// (I-F1-04c: hit de caché o síntesis guardada, nunca TTS en vivo
// directo).

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tukispeak/core/audio/voice_audio_cache.dart';
import 'package:tukispeak/core/theme/tuki_theme.dart';
import 'package:tukispeak/features/learn/domain/lesson.dart';
import 'package:tukispeak/features/lesson/presentation/lesson_bloc.dart';
import 'package:tukispeak/l10n/es_419.dart';

/// Presentación del sonido de la lección (`learn`, paso 1 de la cola).
class LearnCard extends StatelessWidget {
  const LearnCard({required this.lesson, super.key});

  /// Lección completa (expl, boca, ejemplos); la resuelve la página.
  final Lesson lesson;

  Future<void> _speak(BuildContext context, String text, double rate) {
    return context.read<VoiceAudioCache>().speak(text, rate: rate);
  }

  @override
  Widget build(BuildContext context) {
    final examples = lesson.ex ?? const <List<String>>[];
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: TukiColors.lime,
              borderRadius: BorderRadius.circular(TukiColors.radiusPill),
            ),
            child: Text(
              Es419.lessonNewSound,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            '${lesson.icon} ${lesson.title} /${lesson.sound}/',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(TukiColors.radiusCard),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (lesson.expl != null) Text(lesson.expl!),
                  if (lesson.mouth != null) ...[
                    const SizedBox(height: 8),
                    Text.rich(
                      TextSpan(
                        children: [
                          const TextSpan(
                            text: Es419.lessonMouthLabel,
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                          TextSpan(text: ' ${lesson.mouth!}'),
                        ],
                      ),
                    ),
                  ],
                  if (lesson.pairLabels != null) ...[
                    const SizedBox(height: 8),
                    Text(lesson.pairLabels!.join(' · ')),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            Es419.lessonExamplesTitle,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          ...examples.map(
            (pair) => Card(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(TukiColors.radiusSmall),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Text('🔊'),
                      tooltip: Es419.lessonListen,
                      onPressed: () => _speak(context, pair[0], 0.9),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            pair[0],
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          if (pair.length > 1)
                            Text(
                              pair[1],
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Text('🐢'),
                      tooltip: Es419.lessonListenSlow,
                      onPressed: () => _speak(context, pair[0], 0.54),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (lesson.pairs != null) ...[
            const SizedBox(height: 16),
            Text(
              Es419.lessonPairsTitle,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            ...lesson.pairs!.map(
              (pair) => Card(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(TukiColors.radiusSmall),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          pair.join(' · '),
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                      ...pair.map(
                        (word) => IconButton(
                          icon: const Text('🔊'),
                          tooltip: Es419.lessonListen,
                          onPressed: () => _speak(context, word, 0.9),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 20),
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
