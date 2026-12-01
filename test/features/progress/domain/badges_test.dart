// F2-T17 — insignias (`checkBadges`).
//
// Fuentes (tuki-speak, main 6c96a03c): 17 base
// (`src/main.js:1716-1735`), 4 reto/entrevista (`main.js:2207-2212`),
// 2 TC (`main.js:2462-2465`), 1 PD (`main.js:2532`).
// Las 7 fuera de F2 (ch1, ch7, ch30, iv1, tc1, tc25, pd7) se evalúan
// igual pero son inalcanzables en F2 (sin Plan/TC/PD/entrevista;
// PLAN-001 §A.2): aquí se verifica su CONDICIÓN contra fixtures,
// no su obtención por juego.

import 'package:flutter_test/flutter_test.dart';
import 'package:tukispeak/features/progress/domain/date_utils.dart'
    show dayKeyFromMs;
import 'package:tukispeak/features/progress/domain/badges.dart';
import 'package:tukispeak/features/progress/domain/user_progress.dart';

int dayMs(int year, int month, int day) =>
    DateTime(year, month, day, 12).millisecondsSinceEpoch;

String keyOf(int year, int month, int day) =>
    dayKeyFromMs(dayMs(year, month, day));

Map<String, dynamic> doneRec({int times = 1, int best = 0}) =>
    <String, dynamic>{'times': times, 'best': best, 'last': 0};

UserProgress progressWith({
  Map<String, dynamic> done = const <String, dynamic>{},
  Map<String, dynamic> unitsDone = const <String, dynamic>{},
  int bestStreak = 0,
  int spoken = 0,
  Map<String, dynamic> snd = const <String, dynamic>{},
  int reviewed = 0,
  int chats = 0,
  int lives = 0,
  Map<String, dynamic> plans = const <String, dynamic>{},
  Object? placement,
  Map<String, dynamic> days = const <String, dynamic>{},
  Map<String, dynamic> challenges = const <String, dynamic>{},
  List<dynamic> interviews = const <dynamic>[],
  Map<String, dynamic> tc = const <String, dynamic>{
    'items': <String, dynamic>{},
    'ai': <dynamic>[],
    'sessions': 0,
    'xp': 0,
    'ok': 0,
    'first': 0,
  },
  Map<String, dynamic> pd = const <String, dynamic>{
    'days': <String, dynamic>{},
    'recent': <dynamic>[],
    'best': 0,
  },
  Map<String, dynamic> settings = defaultProgressSettings,
  Map<String, dynamic> badges = const <String, dynamic>{},
}) {
  return UserProgress(
    done: done,
    unitsDone: unitsDone,
    bestStreak: bestStreak,
    spoken: spoken,
    snd: snd,
    reviewed: reviewed,
    chats: chats,
    lives: lives,
    plans: plans,
    placement: placement,
    days: days,
    challenges: challenges,
    interviews: interviews,
    tc: tc,
    pd: pd,
    settings: settings,
    badges: badges,
  );
}

void main() {
  const nowMs = 1793000000000; // Fecha fija, solo marca temporal.

  test(
    'catálogo: 24 insignias (17 base + 4 reto/entrevista + 2 TC + 1 PD)',
    () {
      expect(badgeCatalog.length, 24);
      expect(badgeCatalog.map((b) => b.id).toSet(), <String>{
        'first',
        'five',
        'fifteen',
        'unit',
        'streak3',
        'streak7',
        'streak30',
        'voice50',
        'voice300',
        'perfect',
        'th',
        'cards50',
        'chat',
        'live',
        'plan5',
        'placement',
        'goal',
        'ch1',
        'ch7',
        'ch30',
        'iv1',
        'tc1',
        'tc25',
        'pd7',
      });
    },
  );

  test('progreso nuevo: checkBadges no otorga nada', () {
    expect(checkBadges(progressWith(), nowMs: nowMs), isEmpty);
  });

  test('first/five/fifteen: por lecciones completadas', () {
    final one = progressWith(done: {'a': doneRec()});
    expect(isBadgeEarned('first', one, nowMs: nowMs), isTrue);
    expect(isBadgeEarned('five', one, nowMs: nowMs), isFalse);
    final five = progressWith(
      done: {for (var i = 0; i < 5; i++) 'l$i': doneRec()},
    );
    expect(isBadgeEarned('five', five, nowMs: nowMs), isTrue);
    expect(isBadgeEarned('fifteen', five, nowMs: nowMs), isFalse);
    final fifteen = progressWith(
      done: {for (var i = 0; i < 15; i++) 'l$i': doneRec()},
    );
    expect(isBadgeEarned('fifteen', fifteen, nowMs: nowMs), isTrue);
  });

  test('nDone: un registro placed sin times NO cuenta', () {
    final placed = progressWith(
      done: {
        'a': <String, dynamic>{'placed': true, 'times': 0},
      },
    );
    expect(completedLessonCount(placed), 0);
    expect(isBadgeEarned('first', placed, nowMs: nowMs), isFalse);
    final placedDone = progressWith(
      done: {
        'a': <String, dynamic>{'placed': true, 'times': 2},
      },
    );
    expect(completedLessonCount(placedDone), 1);
  });

  test('unit: con grupos de unidad, todas las lecciones hechas', () {
    final groups = [
      ['a', 'b', 'c'],
    ];
    final two = progressWith(done: {'a': doneRec(), 'b': doneRec()});
    expect(
      isBadgeEarned('unit', two, nowMs: nowMs, unitLessonGroups: groups),
      isFalse,
    );
    final all = progressWith(
      done: {'a': doneRec(), 'b': doneRec(), 'c': doneRec()},
    );
    expect(
      isBadgeEarned('unit', all, nowMs: nowMs, unitLessonGroups: groups),
      isTrue,
    );
  });

  test('unit: sin grupos, usa unitsDone (invariante finishLesson)', () {
    expect(isBadgeEarned('unit', progressWith(), nowMs: nowMs), isFalse);
    expect(
      isBadgeEarned(
        'unit',
        progressWith(unitsDone: {'u0': nowMs}),
        nowMs: nowMs,
      ),
      isTrue,
    );
  });

  test('streak3/streak7/streak30: por bestStreak', () {
    final p = progressWith(bestStreak: 7);
    expect(isBadgeEarned('streak3', p, nowMs: nowMs), isTrue);
    expect(isBadgeEarned('streak7', p, nowMs: nowMs), isTrue);
    expect(isBadgeEarned('streak30', p, nowMs: nowMs), isFalse);
  });

  test('voice50/voice300: por intentos de voz (spoken)', () {
    final p = progressWith(spoken: 300);
    expect(isBadgeEarned('voice50', p, nowMs: nowMs), isTrue);
    expect(isBadgeEarned('voice300', p, nowMs: nowMs), isTrue);
    expect(
      isBadgeEarned('voice300', progressWith(spoken: 299), nowMs: nowMs),
      isFalse,
    );
  });

  test('perfect: algún intento de voz al 100%', () {
    final p = progressWith(
      snd: {
        'l1': [
          {'t': 0, 's': 99},
          {'t': 1, 's': 100},
        ],
      },
    );
    expect(isBadgeEarned('perfect', p, nowMs: nowMs), isTrue);
    expect(
      isBadgeEarned(
        'perfect',
        progressWith(
          snd: {
            'l1': [
              {'t': 0, 's': 99},
            ],
          },
        ),
        nowMs: nowMs,
      ),
      isFalse,
    );
  });

  test('th: ≥85% en th-voiceless y th-voiced (media últimos 10)', () {
    final ok = progressWith(
      snd: {
        'th-voiceless': [
          {'t': 0, 's': 90},
          {'t': 1, 's': 80},
        ],
        'th-voiced': [
          {'t': 0, 's': 85},
        ],
      },
    );
    expect(isBadgeEarned('th', ok, nowMs: nowMs), isTrue);
    final low = progressWith(
      snd: {
        'th-voiceless': [
          {'t': 0, 's': 84},
        ],
        'th-voiced': [
          {'t': 0, 's': 95},
        ],
      },
    );
    expect(isBadgeEarned('th', low, nowMs: nowMs), isFalse);
    final missing = progressWith(
      snd: {
        'th-voiceless': [
          {'t': 0, 's': 95},
        ],
      },
    );
    expect(isBadgeEarned('th', missing, nowMs: nowMs), isFalse);
  });

  test('cards50/chat/live/plan5: reviewed, chats, lives, planes', () {
    final p = progressWith(
      reviewed: 50,
      chats: 1,
      lives: 1,
      plans: {for (var i = 0; i < 5; i++) '2026-11-0$i': 1},
    );
    expect(isBadgeEarned('cards50', p, nowMs: nowMs), isTrue);
    expect(isBadgeEarned('chat', p, nowMs: nowMs), isTrue);
    expect(isBadgeEarned('live', p, nowMs: nowMs), isTrue);
    expect(isBadgeEarned('plan5', p, nowMs: nowMs), isTrue);
    expect(
      isBadgeEarned('cards50', progressWith(reviewed: 49), nowMs: nowMs),
      isFalse,
    );
  });

  test('placement: solo si es objeto (legacy/skipped no cuentan)', () {
    expect(
      isBadgeEarned(
        'placement',
        progressWith(placement: {'date': 0, 'start': 0, 'score': 80}),
        nowMs: nowMs,
      ),
      isTrue,
    );
    expect(
      isBadgeEarned(
        'placement',
        progressWith(placement: 'legacy'),
        nowMs: nowMs,
      ),
      isFalse,
    );
    expect(isBadgeEarned('placement', progressWith(), nowMs: nowMs), isFalse);
  });

  test('goal: algún día con xp >= meta (20 por defecto)', () {
    final p = progressWith(
      days: {
        keyOf(2026, 11, 20): {'xp': 20, 'n': 0, 'sum': 0},
      },
    );
    expect(isBadgeEarned('goal', p, nowMs: nowMs), isTrue);
    final under = progressWith(
      days: {
        keyOf(2026, 11, 20): {'xp': 19, 'n': 0, 'sum': 0},
      },
    );
    expect(isBadgeEarned('goal', under, nowMs: nowMs), isFalse);
  });

  test('ch1/ch7/ch30/iv1 (fuera de F2): condiciones sobre challenges '
      'e interviews', () {
    final p = progressWith(
      challenges: {for (var i = 0; i < 7; i++) 'c$i': 1},
      interviews: [
        {'role': 'x'},
      ],
    );
    expect(isBadgeEarned('ch1', p, nowMs: nowMs), isTrue);
    expect(isBadgeEarned('ch7', p, nowMs: nowMs), isTrue);
    expect(isBadgeEarned('ch30', p, nowMs: nowMs), isFalse);
    expect(isBadgeEarned('iv1', p, nowMs: nowMs), isTrue);
    expect(isBadgeEarned('iv1', progressWith(), nowMs: nowMs), isFalse);
  });

  test('tc1/tc25 (fuera de F2): sesiones y frases dominadas (st>=2)', () {
    final one = progressWith(
      tc: <String, dynamic>{
        'items': <String, dynamic>{},
        'ai': <dynamic>[],
        'sessions': 1,
        'xp': 0,
        'ok': 0,
        'first': 0,
      },
    );
    expect(isBadgeEarned('tc1', one, nowMs: nowMs), isTrue);
    expect(isBadgeEarned('tc25', one, nowMs: nowMs), isFalse);
    final mastered = progressWith(
      tc: <String, dynamic>{
        'items': <String, dynamic>{
          for (var i = 0; i < 25; i++) 'tc$i': {'st': 2},
          'tcX': {'st': 1},
        },
        'ai': <dynamic>[],
        'sessions': 3,
        'xp': 0,
        'ok': 0,
        'first': 0,
      },
    );
    expect(tcMasteredCount(mastered), 25);
    expect(isBadgeEarned('tc25', mastered, nowMs: nowMs), isTrue);
  });

  test('pd7 (fuera de F2): 7 días seguidos de PD o best >= 7', () {
    final days = <String, dynamic>{
      for (var d = 14; d <= 20; d++) keyOf(2026, 11, d): {'done': 1},
    };
    final week = progressWith(
      pd: <String, dynamic>{'days': days, 'recent': <dynamic>[], 'best': 0},
    );
    expect(pdStreak(days, dayMs(2026, 11, 20)), 7);
    expect(isBadgeEarned('pd7', week, nowMs: dayMs(2026, 11, 20)), isTrue);
    final six = progressWith(
      pd: <String, dynamic>{
        'days': <String, dynamic>{
          for (var d = 15; d <= 20; d++) keyOf(2026, 11, d): {'done': 1},
        },
        'recent': <dynamic>[],
        'best': 0,
      },
    );
    expect(isBadgeEarned('pd7', six, nowMs: dayMs(2026, 11, 20)), isFalse);
    final best = progressWith(
      pd: <String, dynamic>{
        'days': <String, dynamic>{},
        'recent': <dynamic>[],
        'best': 7,
      },
    );
    expect(isBadgeEarned('pd7', best, nowMs: dayMs(2026, 11, 20)), isTrue);
  });

  test('checkBadges: solo las nuevas, con timestamp = nowMs; '
      'las ya ganadas no se repiten', () {
    final p = progressWith(
      done: {'a': doneRec()},
      spoken: 50,
      badges: {'first': 1000},
    );
    final fresh = checkBadges(p, nowMs: nowMs);
    expect(fresh, {'voice50': nowMs});
    expect(fresh.containsKey('first'), isFalse);
  });

  test('id desconocido lanza ArgumentError', () {
    expect(
      () => isBadgeEarned('nope', progressWith(), nowMs: nowMs),
      throwsArgumentError,
    );
  });
}
