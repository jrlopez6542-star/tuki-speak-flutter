// Aprender: lista las 17 unidades desde JSON (PLAN-001 §A.1, F0-4).
//
// Lee el estado de [ContentBloc]: carga → [LoadingView], error →
// [ErrorScreen] con reintento si el fallo lo permite, cargado → lista
// de [UnitCard]. Al seleccionar una unidad se muestran sus lecciones
// debajo de la tarjeta.
//
// Cableado F1 (I-F1-08, PLAN-001 §D.3; F1-D-07): solo
// `novice-greetings` es jugable — tocar su fila abre la lección con
// `LessonPage.route('novice-greetings')`. `novice-courtesy` y
// `novice-survival` son visibles pero NO jugables: su fila muestra el
// estado no-jugable de F0 («Próximamente», [Es419.learnComingSoon])
// y el tap no hace nada (sin navegación, sin modal nuevo, sin crash).
// `courtesy` se desbloquea al completar `greetings` (visible: pierde
// el candado) pero sigue sin abrir lección. Las lecciones de u1–u16
// muestran «Próximamente» como en F0. El desbloqueo secuencial
// visible es `isUnlocked` (F0, `unlock.dart`).

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tukispeak/core/theme/tuki_theme.dart';
import 'package:tukispeak/core/widgets/error_screen.dart';
import 'package:tukispeak/core/widgets/loading_view.dart';
import 'package:tukispeak/features/content/presentation/content_bloc.dart';
import 'package:tukispeak/features/learn/domain/lesson.dart';
import 'package:tukispeak/features/learn/domain/playable_lesson.dart';
import 'package:tukispeak/features/learn/domain/unit.dart';
import 'package:tukispeak/features/learn/domain/unlock.dart';
import 'package:tukispeak/features/learn/presentation/learn_cubit.dart';
import 'package:tukispeak/features/learn/presentation/unit_card.dart';
import 'package:tukispeak/features/lesson/presentation/lesson_page.dart';
import 'package:tukispeak/features/progress/domain/user_progress.dart';
import 'package:tukispeak/features/progress/presentation/progress_cubit.dart';
import 'package:tukispeak/l10n/es_419.dart';

/// Destino Aprender.
class LearnPage extends StatelessWidget {
  const LearnPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ContentBloc, ContentState>(
      builder: (context, state) {
        return switch (state) {
          ContentInitial() || ContentLoading() => const LoadingView(),
          ContentError(:final failure) => ErrorScreen(
            message: failure.messageEs,
            onRetry: failure.retryable
                ? () =>
                      context.read<ContentBloc>().add(const ContentRequested())
                : null,
          ),
          ContentLoaded(:final content) => _UnitList(units: content.units),
        };
      },
    );
  }
}

class _UnitList extends StatelessWidget {
  const _UnitList({required this.units});

  final List<Unit> units;

  /// Todas las lecciones del curso por índice global (`idx` 0..49),
  /// para resolver la lección anterior de cada una (`isUnlocked`).
  Map<int, Lesson> get _lessonsByIdx {
    final byIdx = <int, Lesson>{};
    for (final unit in units) {
      for (final lesson in unit.lessons) {
        byIdx[lesson.idx] = lesson;
      }
    }
    return byIdx;
  }

  @override
  Widget build(BuildContext context) {
    final lessonsByIdx = _lessonsByIdx;
    return BlocBuilder<LearnCubit, LearnState>(
      builder: (context, learnState) {
        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
          itemCount: units.length + 1,
          itemBuilder: (context, index) {
            if (index == 0) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      Es419.learnTitle,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 4),
                    const Text(Es419.learnSubtitle),
                  ],
                ),
              );
            }
            final unit = units[index - 1];
            final selected = learnState.isSelected(unit.id);
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  UnitCard(
                    unit: unit,
                    selected: selected,
                    onTap: () => context.read<LearnCubit>().selectUnit(unit.id),
                  ),
                  if (selected)
                    BlocBuilder<ProgressCubit, UserProgress>(
                      builder: (context, progress) => _LessonList(
                        lessons: unit.lessons,
                        lessonsByIdx: lessonsByIdx,
                        progress: progress,
                      ),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

/// Lecciones de la unidad seleccionada, en orden.
class _LessonList extends StatelessWidget {
  const _LessonList({
    required this.lessons,
    required this.lessonsByIdx,
    required this.progress,
  });

  final List<Lesson> lessons;
  final Map<int, Lesson> lessonsByIdx;
  final UserProgress progress;

  @override
  Widget build(BuildContext context) {
    final freeMode = progress.settings['freeMode'] == true;
    bool isDone(String id) => progress.done.containsKey(id);
    return Column(
      children: [
        const SizedBox(height: 8),
        for (final lesson in lessons)
          _LessonRow(
            lesson: lesson,
            unlocked: isUnlocked(
              freeMode: freeMode,
              idx: lesson.idx,
              isDone: isDone,
              id: lesson.id,
              previousId: lesson.idx > 0
                  ? lessonsByIdx[lesson.idx - 1]?.id
                  : null,
            ),
          ),
      ],
    );
  }
}

/// Una fila de lección: jugable solo si es `novice-greetings`
/// desbloqueada; el resto muestra «Próximamente» (y candado si está
/// bloqueada) y su tap no hace nada.
class _LessonRow extends StatelessWidget {
  const _LessonRow({required this.lesson, required this.unlocked});

  final Lesson lesson;
  final bool unlocked;

  @override
  Widget build(BuildContext context) {
    final playable = isLessonPlayable(lessonId: lesson.id, unlocked: unlocked);
    return Card(
      child: InkWell(
        onTap: playable
            ? () => Navigator.of(context).push(LessonPage.route(lesson.id))
            : null,
        borderRadius: BorderRadius.circular(TukiColors.radiusCard),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Text(lesson.icon, style: const TextStyle(fontSize: 24)),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  lesson.title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              if (playable) ...[
                const Icon(Icons.play_arrow),
                const SizedBox(width: 4),
                Text(
                  Es419.learnLessonPlay,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ] else if (!unlocked) ...[
                const Icon(Icons.lock_outline, size: 18),
                const SizedBox(width: 4),
                Text(
                  Es419.learnComingSoon,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ] else
                Text(
                  Es419.learnComingSoon,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
