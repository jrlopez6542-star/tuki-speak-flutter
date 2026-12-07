// Ayudantes de fecha (`src/utils.js`, PWA).
//
// Viven aquí (y no en `finish_lesson.dart`) porque los usan varios
// dominios: `finishLesson` (lección), `applyAddXp`/`currentStreak`
// (`streak.dart`), `checkBadges` (`badges.dart`) y las pantallas de
// Inicio/Insignias. Si `finish_lesson.dart` los definiera, `streak.dart`
// tendría que importarlo y `finishLesson` no podría usar `applyAddXp`
// sin un ciclo de imports.

/// `dayKey` (`src/utils.js`, `dayKey(d)`): `YYYY-MM-DD` en hora local.
String dayKeyFor(DateTime date) {
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '${date.year}-$month-$day';
}

/// `dayKey` del instante [nowMs] (ms desde epoch).
String dayKeyFromMs(int nowMs) {
  return dayKeyFor(DateTime.fromMillisecondsSinceEpoch(nowMs));
}

/// `dayDiff(a, b)` (`src/utils.js`): días entre dos claves `YYYY-MM-DD`,
/// con el truco del mediodía local de la PWA
/// (`new Date(x + 'T12:00')`, redondeado).
int dayDiffDays(String a, String b) {
  DateTime noon(String key) {
    final parts = key.split('-');
    return DateTime(
      int.parse(parts[0]),
      int.parse(parts[1]),
      int.parse(parts[2]),
      12,
    );
  }

  final diffMinutes = noon(b).difference(noon(a)).inMinutes;
  return (diffMinutes / 1440).round();
}
