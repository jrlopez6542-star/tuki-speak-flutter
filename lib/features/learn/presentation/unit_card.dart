// Tarjeta de unidad en Aprender (PLAN-001 §B.1).
//
// Muestra icono, título, descripción y número de lecciones. En F1 la
// unidad u0 contiene una lección jugable (`novice-greetings`): su
// meta pierde el «· Próximamente» (INC-04) y muestra solo el conteo.
// Las demás unidades conservan «· Próximamente». La tarjeta sigue
// SIN botón de inicio de lección (la apertura es por fila de lección,
// `learn_page.dart`): tocarla solo la selecciona (el estado vive en
// [LearnCubit]) y muestra el título de su guía.

import 'package:material_ui/material_ui.dart';
import 'package:tukispeak/core/theme/tuki_theme.dart';
import 'package:tukispeak/features/learn/domain/playable_lesson.dart';
import 'package:tukispeak/features/learn/domain/unit.dart';
import 'package:tukispeak/l10n/es_419.dart';

/// Una tarjeta de unidad de la lista de Aprender.
class UnitCard extends StatelessWidget {
  const UnitCard({
    required this.unit,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final Unit unit;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(TukiColors.radiusCard),
        side: BorderSide(
          color: selected ? TukiColors.plum : TukiColors.line,
          width: selected ? 2 : 1,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(TukiColors.radiusCard),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(unit.icon, style: const TextStyle(fontSize: 32)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      unit.title,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      unit.desc,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      Es419.learnUnitMeta(
                        unit.lessons.length,
                        // INC-04: la unidad es jugable si contiene una
                        // lección jugable. `isLessonPlayable` solo es
                        // verdad para `novice-greetings` (idx 0), que
                        // siempre está desbloqueada (`isUnlocked`:
                        // idx == 0 → true), así que `unlocked` se
                        // resuelve con su propio índice: exacto en F1
                        // sin necesitar el progreso aquí.
                        hasPlayable: unit.lessons.any(
                          (lesson) => isLessonPlayable(
                            lessonId: lesson.id,
                            unlocked: lesson.idx == 0,
                          ),
                        ),
                      ),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    if (selected) ...[
                      const SizedBox(height: 8),
                      Text(
                        unit.guide.t,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
