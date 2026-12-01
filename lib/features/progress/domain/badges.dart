// Insignias: port puro de `checkBadges` de la PWA.
//
// DOMINIO PURO: sin imports de Flutter, sin E/S. El catálogo
// (icono, título, descripción) se porta literal de la PWA; las
// condiciones se evalúan sobre [UserProgress] y devuelven las
// insignias recién ganadas (`badges[id] = timestamp` de primera
// obtención, `src/main.js:1736-1740`). Sin progreso parcial guardado:
// cada llamada recalcula todas las condiciones.
//
// Fuentes (tuki-speak, main 6c96a03c):
// - 17 base (`src/main.js:1716-1735`): first…goal.
// - 4 de reto/entrevista (`src/main.js:2207-2212`): ch1, ch7, ch30, iv1.
// - 2 de Traduce y completa (`src/main.js:2462-2465`): tc1, tc25.
// - 1 de Práctica diaria (`src/main.js:2532`): pd7.
// - Total del catálogo PWA: 24 (la vista de Progreso muestra
//   «las 24 insignias», `src/main.js:1830`).
//
// NOTA (F2-T17): ACCEPTANCE-001 describe el catálogo como «17 base
// + tc1/tc25 + pd7» (20) y omite las 4 de reto/entrevista (ch1, ch7,
// ch30, iv1, añadidas en v2.4). Se portan las 24 de la PWA; las 7
// fuera de F2 (ch1, ch7, ch30, iv1, tc1, tc25, pd7) se evalúan igual
// pero son INALCANZABLES en F2 (sus funciones no existen en la app:
// sin Plan de hoy, sin entrevista, sin TC ni PD jugables, PLAN-001
// §A.2) — la condición es falsa, sin efecto, como ordena el plan.
//
// Los textos (icono/título/descripción) viven aquí y NO en
// `lib/l10n/es_419.dart`: son el catálogo de dominio de la PWA
// (`BADGES`, con su condición al lado); duplicarlos en `l10n`
// haría derivar catálogo y condiciones. Solo el cromo de la
// pantalla (título, conteo, «obtenida/bloqueada») va en `l10n`.

import 'package:tukispeak/features/progress/domain/date_utils.dart'
    show dayKeyFromMs;
import 'package:tukispeak/features/progress/domain/streak.dart'
    show dailyGoalDefault;
import 'package:tukispeak/features/progress/domain/user_progress.dart';

/// Una insignia del catálogo (port de una entrada de `BADGES`,
/// `src/main.js:1716-1735`).
class BadgeDefinition {
  const BadgeDefinition({
    required this.id,
    required this.icon,
    required this.title,
    required this.description,
  });

  /// Id guardado en `badges[id] = timestamp`.
  final String id;

  /// Emoji de la PWA (tal cual).
  final String icon;

  /// Título en español (tal cual en la PWA).
  final String title;

  /// Condición en español (tal cual en la PWA).
  final String description;
}

/// Catálogo completo: 24 insignias (17 base + 4 reto/entrevista +
/// 2 TC + 1 PD), en el orden de la PWA.
const List<BadgeDefinition> badgeCatalog = <BadgeDefinition>[
  BadgeDefinition(
    id: 'first',
    icon: '🐣',
    title: 'Primer paso',
    description: 'Completa tu primera lección',
  ),
  BadgeDefinition(
    id: 'five',
    icon: '📚',
    title: 'Constante',
    description: 'Completa 5 lecciones',
  ),
  BadgeDefinition(
    id: 'fifteen',
    icon: '🎓',
    title: 'Dedicación',
    description: 'Completa 15 lecciones',
  ),
  BadgeDefinition(
    id: 'unit',
    icon: '🏅',
    title: 'Unidad completa',
    description: 'Termina una unidad entera',
  ),
  BadgeDefinition(
    id: 'streak3',
    icon: '🔥',
    title: 'Racha de 3',
    description: '3 días seguidos',
  ),
  BadgeDefinition(
    id: 'streak7',
    icon: '⚡',
    title: 'Racha de 7',
    description: 'Una semana seguida',
  ),
  BadgeDefinition(
    id: 'streak30',
    icon: '🏆',
    title: 'Racha de 30',
    description: 'Un mes seguido',
  ),
  BadgeDefinition(
    id: 'voice50',
    icon: '🎤',
    title: 'Buena voz',
    description: '50 intentos de voz',
  ),
  BadgeDefinition(
    id: 'voice300',
    icon: '🎙️',
    title: 'Imparable',
    description: '300 intentos de voz',
  ),
  BadgeDefinition(
    id: 'perfect',
    icon: '💯',
    title: 'Perfecto',
    description: '100% en un ejercicio de voz',
  ),
  BadgeDefinition(
    id: 'th',
    icon: '👅',
    title: 'Maestro de la TH',
    description: '≥85% en /θ/ y /ð/',
  ),
  BadgeDefinition(
    id: 'cards50',
    icon: '🃏',
    title: 'Memoria de elefante',
    description: 'Repasa 50 tarjetas',
  ),
  BadgeDefinition(
    id: 'chat',
    icon: '💬',
    title: 'Conversador',
    description: 'Chatea con la IA',
  ),
  BadgeDefinition(
    id: 'live',
    icon: '📞',
    title: 'En vivo',
    description: 'Conversación de voz en vivo',
  ),
  BadgeDefinition(
    id: 'plan5',
    icon: '📅',
    title: 'Disciplina',
    description: 'Plan de hoy 5 días',
  ),
  BadgeDefinition(
    id: 'placement',
    icon: '🧭',
    title: 'Explorador',
    description: 'Haz la prueba de nivel',
  ),
  BadgeDefinition(
    id: 'goal',
    icon: '🎯',
    title: 'Meta cumplida',
    description: 'Cumple tu meta diaria',
  ),
  BadgeDefinition(
    id: 'ch1',
    icon: '⏱️',
    title: 'Primer reto',
    description: 'Completa un reto diario de 5 minutos',
  ),
  BadgeDefinition(
    id: 'ch7',
    icon: '🔥',
    title: 'Retador',
    description: 'Completa 7 retos diarios',
  ),
  BadgeDefinition(
    id: 'ch30',
    icon: '🏆',
    title: 'Maestro del reto',
    description: 'Completa 30 retos diarios',
  ),
  BadgeDefinition(
    id: 'iv1',
    icon: '🧑‍💼',
    title: 'Entrevistado',
    description: 'Termina una entrevista simulada',
  ),
  BadgeDefinition(
    id: 'tc1',
    icon: '✍️',
    title: 'Traductor',
    description: 'Completa una ronda de Traduce y completa',
  ),
  BadgeDefinition(
    id: 'tc25',
    icon: '🧠',
    title: 'Sin falsos amigos',
    description: 'Domina 25 frases de Traduce y completa',
  ),
  BadgeDefinition(
    id: 'pd7',
    icon: '🌅',
    title: 'Rutina de 7 días',
    description: 'Haz la Práctica diaria 7 días seguidos',
  ),
];

int _asInt(dynamic value, [int fallback = 0]) {
  return (value as num?)?.toInt() ?? fallback;
}

/// Lecciones completadas (`nDone`, `src/main.js:1715`):
/// registros de `done` sin `placed` o con `times > 0`.
int completedLessonCount(UserProgress progress) {
  var count = 0;
  for (final entry in progress.done.values) {
    if (entry is! Map) continue;
    if (entry['placed'] != true || _asInt(entry['times']) > 0) {
      count++;
    }
  }
  return count;
}

/// Media de pronunciación de un sonido (`soundAvg`,
/// `src/state.js:76`): promedio redondeado de los últimos 10
/// intentos; `null` sin intentos.
int? soundAverage(UserProgress progress, String soundId) {
  final attempts = progress.snd[soundId];
  if (attempts is! List || attempts.isEmpty) return null;
  final last = attempts.length > 10
      ? attempts.sublist(attempts.length - 10)
      : attempts;
  var sum = 0;
  var count = 0;
  for (final attempt in last) {
    if (attempt is Map && attempt['s'] is num) {
      sum += (attempt['s'] as num).toInt();
      count++;
    }
  }
  if (count == 0) return null;
  return (sum / count).round();
}

/// Racha de Práctica diaria (`pdStreak`, `src/ui.js:2397`):
/// días consecutivos con `pd.days[dayKey].done`, contando desde
/// hoy (si hoy aún no está hecho, se empieza desde ayer).
int pdStreak(Map<String, dynamic> pdDays, int nowMs) {
  var count = 0;
  var date = DateTime.fromMillisecondsSinceEpoch(nowMs);
  final todayKey = dayKeyFromMs(nowMs);
  while (true) {
    final key = dayKeyFromMs(date.millisecondsSinceEpoch);
    final rec = pdDays[key];
    final done = rec is Map && rec['done'] != null && rec['done'] != 0;
    if (!done) {
      if (count == 0 && key == todayKey) {
        date = date.subtract(const Duration(days: 1));
        continue;
      }
      break;
    }
    count++;
    date = date.subtract(const Duration(days: 1));
  }
  return count;
}

/// Frases de TC dominadas (`tcMasteredCount`, `src/ui.js:1657-1658`):
/// registros de `tc.items` con `st >= 2`. Las frases sin registro
/// no están dominadas, así que contar sobre `items` equivale a
/// contar sobre el banco completo.
int tcMasteredCount(UserProgress progress) {
  final items = progress.tc['items'];
  if (items is! Map) return 0;
  var count = 0;
  for (final rec in items.values) {
    if (rec is Map && _asInt(rec['st']) >= 2) count++;
  }
  return count;
}

/// ¿Cumple el progreso la condición de la insignia [id]?
/// (Port de cada `c: () => …` de `BADGES`.)
///
/// [unitLessonGroups] son las lecciones de cada unidad
/// (`[[u0…], [u1…], …]`): la insignia `unit` exige una unidad con
/// TODAS sus lecciones hechas (`times > 0`). Sin grupos, se usa el
/// invariante de `finishLesson` (`unitsDone` solo se escribe al
/// completar una unidad, `src/main.js:764-772`).
bool isBadgeEarned(
  String id,
  UserProgress progress, {
  required int nowMs,
  List<List<String>>? unitLessonGroups,
}) {
  bool doneTimes(String lessonId) {
    final rec = progress.done[lessonId];
    return rec is Map && _asInt(rec['times']) > 0;
  }

  switch (id) {
    case 'first':
      return completedLessonCount(progress) >= 1;
    case 'five':
      return completedLessonCount(progress) >= 5;
    case 'fifteen':
      return completedLessonCount(progress) >= 15;
    case 'unit':
      final groups = unitLessonGroups;
      if (groups == null) return progress.unitsDone.isNotEmpty;
      return groups.any((ids) => ids.isNotEmpty && ids.every(doneTimes));
    case 'streak3':
      return progress.bestStreak >= 3;
    case 'streak7':
      return progress.bestStreak >= 7;
    case 'streak30':
      return progress.bestStreak >= 30;
    case 'voice50':
      return progress.spoken >= 50;
    case 'voice300':
      return progress.spoken >= 300;
    case 'perfect':
      for (final attempts in progress.snd.values) {
        if (attempts is! List) continue;
        for (final attempt in attempts) {
          if (attempt is Map &&
              attempt['s'] is num &&
              (attempt['s'] as num) >= 100) {
            return true;
          }
        }
      }
      return false;
    case 'th':
      final voiceless = soundAverage(progress, 'th-voiceless');
      final voiced = soundAverage(progress, 'th-voiced');
      return voiceless != null &&
          voiced != null &&
          voiceless >= 85 &&
          voiced >= 85;
    case 'cards50':
      return progress.reviewed >= 50;
    case 'chat':
      return progress.chats >= 1;
    case 'live':
      return progress.lives >= 1;
    case 'plan5':
      return progress.plans.length >= 5;
    case 'placement':
      // `S.placement && typeof S.placement === 'object'`
      // (`'legacy'`/`'skipped'` son texto y NO cuentan).
      return progress.placement is Map;
    case 'goal':
      final goal = _asInt(progress.settings['goal'], dailyGoalDefault);
      for (final day in progress.days.values) {
        if (day is Map && _asInt(day['xp']) >= goal) return true;
      }
      return false;
    case 'ch1':
      return progress.challenges.isNotEmpty;
    case 'ch7':
      return progress.challenges.length >= 7;
    case 'ch30':
      return progress.challenges.length >= 30;
    case 'iv1':
      return progress.interviews.isNotEmpty;
    case 'tc1':
      return _asInt(progress.tc['sessions']) >= 1;
    case 'tc25':
      return tcMasteredCount(progress) >= 25;
    case 'pd7':
      final pd = progress.pd;
      final days = pd['days'];
      final best = _asInt(pd['best']);
      final streak = days is Map
          ? pdStreak(Map<String, dynamic>.from(days), nowMs)
          : 0;
      return best >= 7 || streak >= 7;
    default:
      throw ArgumentError.value(id, 'id', 'Insignia desconocida.');
  }
}

/// Port de `checkBadges()` (`src/main.js:1736-1740`).
///
/// Devuelve las insignias recién ganadas (`{id: nowMs}`) — solo
/// las que aún NO están en `progress.badges` y cuya condición se
/// cumple. No muta el progreso: el llamador funde el resultado en
/// `badges` (una sola escritura por mutación).
Map<String, int> checkBadges(
  UserProgress progress, {
  required int nowMs,
  List<List<String>>? unitLessonGroups,
}) {
  final fresh = <String, int>{};
  for (final badge in badgeCatalog) {
    if (progress.badges.containsKey(badge.id)) continue;
    if (isBadgeEarned(
      badge.id,
      progress,
      nowMs: nowMs,
      unitLessonGroups: unitLessonGroups,
    )) {
      fresh[badge.id] = nowMs;
    }
  }
  return fresh;
}
