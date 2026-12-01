// Tests de `finishLesson` (I-F1-07).
//
// F1-T07 (media `pron`), F1-T08 (scoring vía `finishLesson`, sin
// duplicar `scoring_test.dart` de F0), F1-T11 (`done`, mazo,
// `sessions`, `sec`/`days`, racha), F1-T13 (ninguna llamada a la
// fusión nube↔local desde el motor ni desde `finishLesson`) y F1-T14
// (sin repetición espaciada en lecciones; el mazo solo crece con
// `addToDeck`).
//
// F1-T13/T14 se verifican también por inspección estática del código
// (patrón de llamada, no mención en comentarios): es la única forma
// de probar una AUSENCIA de llamada. Las rutas son relativas a la
// raíz del paquete, que es el cwd de `flutter test`.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tukispeak/core/audio/score_speech.dart';
import 'package:tukispeak/features/lesson/domain/finish_lesson.dart';
import 'package:tukispeak/features/progress/domain/user_progress.dart';

/// Instante fijo de finalización: 2026-11-16 10:30 (hora local).
final DateTime _now = DateTime(2026, 11, 16, 10, 30);
final int _nowMs = _now.millisecondsSinceEpoch;
const String _today = '2026-11-16';
const String _yesterday = '2026-11-15';

/// Ítems del mazo de `novice-greetings` (6 palabras + 3 frases).
List<DeckItem> get _greetingsDeckItems => lessonDeckItems(const {
  'ex': [
    ['hello', 'hola'],
    ['hi', 'hola (informal)'],
    ['good morning', 'buenos días'],
    ['goodbye', 'adiós'],
    ['see you', 'nos vemos'],
    ['bye', 'chao'],
  ],
  'sents': [
    ['Hello, good morning!', '¡Hola, buenos días!'],
    ['Hi, see you later.', 'Hola, nos vemos luego.'],
    ['Goodbye, have a nice day.', 'Adiós, ten un buen día.'],
  ],
}, 'novice-greetings');

WordScore _word(String token, double score) =>
    WordScore(token: token, score: score, color: colorOf(score), heard: token);

/// Finalización típica de `novice-greetings`: perfecta, 3 intentos de
/// voz (80, 90, 100), 5 aciertos de oído, 95 s, primera vez.
LessonCompletion _completion({
  String lessonId = 'novice-greetings',
  String mode = 'lesson',
  int mistakes = 0,
  int seconds = 95,
  List<VoiceAttempt>? voiceAttempts,
  int earOk = 5,
  int earN = 5,
  List<DeckItem>? deckItems,
  String? unitId = 'u0',
  List<String> unitLessonIds = const [
    'novice-greetings',
    'novice-courtesy',
    'novice-survival',
  ],
  int? nowMs,
}) {
  return LessonCompletion(
    lessonId: lessonId,
    mode: mode,
    mistakes: mistakes,
    seconds: seconds,
    voiceAttempts:
        voiceAttempts ??
        const [
          VoiceAttempt(pct: 80),
          VoiceAttempt(pct: 90),
          VoiceAttempt(pct: 100),
        ],
    earOk: earOk,
    earN: earN,
    deckItems: deckItems ?? _greetingsDeckItems,
    unitId: unitId,
    unitLessonIds: unitLessonIds,
    nowMs: nowMs ?? _nowMs,
  );
}

void main() {
  group('F1-T07: media pron', () {
    test('promedio de los ejercicios de voz intentados', () {
      final outcome = finishLesson(const UserProgress(), _completion());
      expect(outcome.pronScore, 90);
      expect(outcome.progress.done['novice-greetings']?['best'], 90);
    });

    test('saltados excluidos: un solo intento da su puntaje', () {
      final outcome = finishLesson(
        const UserProgress(),
        _completion(voiceAttempts: const [VoiceAttempt(pct: 80)]),
      );
      expect(outcome.pronScore, 80);
    });

    test('null si ninguno intentado; sin bonus de pron', () {
      final outcome = finishLesson(
        const UserProgress(),
        _completion(voiceAttempts: const []),
      );
      expect(outcome.pronScore, isNull);
      expect(outcome.xp, 15); // perfecta sin voz: 10 + 5
      expect(outcome.progress.done['novice-greetings']?['best'], 0);
    });

    test('redondeo: media 80.5 → 81 (como Math.round)', () {
      expect(pronAverage(const [80, 81]), 81);
      expect(pronAverage(const []), isNull);
    });

    test('bonus XP con pron >= 85; 84 no lo da', () {
      final at85 = finishLesson(
        const UserProgress(),
        _completion(voiceAttempts: const [VoiceAttempt(pct: 85)]),
      );
      expect(at85.pronScore, 85);
      expect(at85.xp, 20); // 10 + 5 perfecta + 5 pron
      final at84 = finishLesson(
        const UserProgress(),
        _completion(voiceAttempts: const [VoiceAttempt(pct: 84)]),
      );
      expect(at84.xp, 15);
    });

    test('oro >= 88 es solo insignia: mismo XP que 85', () {
      final gold = finishLesson(
        const UserProgress(),
        _completion(voiceAttempts: const [VoiceAttempt(pct: 88)]),
      );
      expect(gold.isGoldPron, isTrue);
      expect(gold.xp, 20);
      final almost = finishLesson(
        const UserProgress(),
        _completion(voiceAttempts: const [VoiceAttempt(pct: 87)]),
      );
      expect(almost.isGoldPron, isFalse);
      expect(almost.xp, 20); // bonus por >= 85 sí, oro no
      expect(almost.pronScore, 87);
    });
  });

  group('F1-T08: scoring vía finishLesson (regresión, sin duplicar F0)', () {
    test('perfecta sin voz: 15 XP, 25 monedas', () {
      final outcome = finishLesson(
        const UserProgress(),
        _completion(voiceAttempts: const []),
      );
      expect(outcome.xp, 15);
      expect(outcome.coins, 25);
      expect(outcome.progress.xp, 15);
      expect(outcome.progress.coins, 75); // 50 iniciales + 25
    });

    test('con 1 error: 10 XP, 15 monedas (sin bonus de perfecta)', () {
      final outcome = finishLesson(
        const UserProgress(),
        _completion(mistakes: 1, voiceAttempts: const []),
      );
      expect(outcome.perfect, isFalse);
      expect(outcome.xp, 10);
      expect(outcome.coins, 15);
    });

    test('trofeo de unidad: +25 XP y +50 monedas solo al completarla', () {
      final progress = UserProgress(
        done: {
          'novice-courtesy': {'times': 1, 'best': 90, 'last': _nowMs},
          'novice-survival': {'times': 1, 'best': 80, 'last': _nowMs},
        },
      );
      final outcome = finishLesson(
        progress,
        _completion(voiceAttempts: const []),
      );
      expect(outcome.unitCompleted, isTrue);
      expect(outcome.xp, 40); // 15 lección + 25 trofeo
      expect(outcome.coins, 75); // 25 lección + 50 trofeo
      expect(outcome.progress.unitsDone['u0'], _nowMs);
      expect(outcome.progress.days[_today]?['xp'], 40);
    });

    test('trofeo NO se dispara en F1: u0 tiene 3 lecciones', () {
      final outcome = finishLesson(const UserProgress(), _completion());
      expect(outcome.unitCompleted, isFalse);
      expect(outcome.progress.unitsDone, isEmpty);
      expect(outcome.xp, 20); // perfecta + pron 90, sin trofeo
    });

    test('trofeo solo la primera vez (ya en unitsDone no repite)', () {
      final progress = UserProgress(
        done: {
          'novice-courtesy': {'times': 1, 'best': 90, 'last': _nowMs},
          'novice-survival': {'times': 1, 'best': 80, 'last': _nowMs},
        },
        unitsDone: {'u0': _nowMs - 1000},
      );
      final outcome = finishLesson(progress, _completion());
      expect(outcome.unitCompleted, isFalse);
      expect(outcome.xp, 20);
      expect(outcome.progress.unitsDone['u0'], _nowMs - 1000);
    });
  });

  group('F1-T11: finishLesson', () {
    test('done primera vez: {times: 1, best: pron, last: ahora}', () {
      final outcome = finishLesson(const UserProgress(), _completion());
      expect(outcome.firstTime, isTrue);
      expect(outcome.progress.done['novice-greetings'], {
        'times': 1,
        'best': 90,
        'last': _nowMs,
      });
    });

    test('done segunda vez: times +1 y best es el máximo', () {
      final first = finishLesson(
        const UserProgress(),
        _completion(voiceAttempts: const [VoiceAttempt(pct: 90)]),
      ).progress;
      expect(first.done['novice-greetings']?['times'], 1);
      final worse = finishLesson(
        first,
        _completion(voiceAttempts: const [VoiceAttempt(pct: 70)]),
      ).progress;
      expect(worse.done['novice-greetings']?['times'], 2);
      expect(worse.done['novice-greetings']?['best'], 90);
      final better = finishLesson(
        first,
        _completion(voiceAttempts: const [VoiceAttempt(pct: 95)]),
      ).progress;
      expect(better.done['novice-greetings']?['best'], 95);
    });

    test('done preserva otras claves del registro (placed)', () {
      const progress = UserProgress(
        done: {
          'novice-greetings': {
            'times': 2,
            'best': 60,
            'last': 1000,
            'placed': true,
          },
        },
      );
      final outcome = finishLesson(
        progress,
        _completion(voiceAttempts: const [VoiceAttempt(pct: 70)]),
      );
      expect(outcome.progress.done['novice-greetings'], {
        'times': 3,
        'best': 70,
        'last': _nowMs,
        'placed': true,
      });
    });

    test('mazo primera vez: 6 w: + 3 s: con forma SM-2 inicial', () {
      final outcome = finishLesson(const UserProgress(), _completion());
      final deck = outcome.progress.deck;
      expect(deck.length, 9);
      expect(deck.keys.toSet(), {
        'w:hello',
        'w:hi',
        'w:good morning',
        'w:goodbye',
        'w:see you',
        'w:bye',
        's:Hello, good morning!',
        's:Hi, see you later.',
        's:Goodbye, have a nice day.',
      });
      expect(deck['w:hello'], {
        'en': 'hello',
        'es': 'hola',
        'kind': 'palabra',
        'lesson': 'novice-greetings',
        'ef': 2.5,
        'int': 0,
        'reps': 0,
        'due': _nowMs,
        'lapses': 0,
        'added': _nowMs,
      });
      expect(deck['s:Hello, good morning!']?['kind'], 'frase');
    });

    test('mazo segunda vez: sin cambios (addToDeck solo crea)', () {
      final first = finishLesson(const UserProgress(), _completion()).progress;
      final second = finishLesson(first, _completion()).progress;
      expect(second.deck, first.deck);
      expect(second.deck.length, 9);
    });

    test('mazo no sobrescribe tarjetas existentes', () {
      const progress = UserProgress(
        deck: {
          'w:hello': {
            'en': 'hello',
            'es': 'hola',
            'kind': 'palabra',
            'lesson': 'novice-greetings',
            'ef': 1.3,
            'int': 3,
            'reps': 2,
            'due': 123,
            'lapses': 1,
            'added': 100,
          },
        },
      );
      final outcome = finishLesson(progress, _completion());
      expect(outcome.progress.deck['w:hello']?['ef'], 1.3);
      expect(outcome.progress.deck['w:hello']?['due'], 123);
      expect(outcome.progress.deck.length, 9);
    });

    test('mazo rechaza claves prohibidas (__proto__/constructor)', () {
      final outcome = finishLesson(
        const UserProgress(),
        _completion(
          deckItems: const [
            DeckItem(
              key: '__proto__',
              en: 'x',
              es: 'x',
              kind: 'palabra',
              lesson: 'novice-greetings',
            ),
            DeckItem(
              key: 'constructor',
              en: 'x',
              es: 'x',
              kind: 'palabra',
              lesson: 'novice-greetings',
            ),
            DeckItem(
              key: 'w:hello',
              en: 'hello',
              es: 'hola',
              kind: 'palabra',
              lesson: 'novice-greetings',
            ),
          ],
        ),
      );
      expect(outcome.progress.deck.keys, ['w:hello']);
    });

    test('sessions++ en cada finalización', () {
      final first = finishLesson(const UserProgress(), _completion()).progress;
      expect(first.sessions, 1);
      final second = finishLesson(first, _completion()).progress;
      expect(second.sessions, 2);
    });

    test('sec del día: se suma y se acumula entre lecciones', () {
      final first = finishLesson(const UserProgress(), _completion()).progress;
      expect(first.days[_today]?['sec'], 95);
      final second = finishLesson(first, _completion(seconds: 60)).progress;
      expect(second.days[_today]?['sec'], 155);
      expect(second.days[_today]?['xp'], 40); // 20 + 20
    });

    test('racha: primer día → 1, lastDay hoy, bestStreak 1', () {
      final outcome = finishLesson(const UserProgress(), _completion());
      expect(outcome.streakUp, isTrue);
      expect(outcome.progress.streak, 1);
      expect(outcome.progress.lastDay, _today);
      expect(outcome.progress.bestStreak, 1);
    });

    test('racha: al día siguiente de actividad → +1', () {
      const progress = UserProgress(
        streak: 3,
        bestStreak: 3,
        lastDay: _yesterday,
      );
      final outcome = finishLesson(progress, _completion());
      expect(outcome.progress.streak, 4);
      expect(outcome.progress.bestStreak, 4);
      expect(outcome.progress.lastDay, _today);
    });

    test('racha: hueco de 3 días → a 1, bestStreak se conserva', () {
      const progress = UserProgress(
        streak: 5,
        bestStreak: 5,
        lastDay: '2026-11-13',
      );
      final outcome = finishLesson(progress, _completion());
      expect(outcome.progress.streak, 1);
      expect(outcome.progress.bestStreak, 5);
    });

    test('racha: mismo día → no cambia, streakUp false', () {
      const progress = UserProgress(streak: 2, bestStreak: 2, lastDay: _today);
      final outcome = finishLesson(progress, _completion());
      expect(outcome.streakUp, isFalse);
      expect(outcome.progress.streak, 2);
      expect(outcome.progress.lastDay, _today);
    });

    test('spoken y snd: +1 por ejercicio de voz intentado', () {
      final outcome = finishLesson(const UserProgress(), _completion());
      expect(outcome.progress.spoken, 3);
      expect(outcome.progress.snd['novice-greetings'], [
        {'t': _nowMs, 's': 80},
        {'t': _nowMs, 's': 90},
        {'t': _nowMs, 's': 100},
      ]);
      expect(outcome.progress.days[_today]?['n'], 3);
      expect(outcome.progress.days[_today]?['sum'], 270);
    });

    test('snd con cap 40: se quedan los últimos 40', () {
      final seeded = List<Map<String, dynamic>>.generate(
        39,
        (i) => {'t': 1000 + i, 's': 50},
      );
      final progress = UserProgress(snd: {'novice-greetings': seeded});
      final outcome = finishLesson(
        progress,
        _completion(
          voiceAttempts: const [VoiceAttempt(pct: 80), VoiceAttempt(pct: 90)],
        ),
      );
      final snd = outcome.progress.snd['novice-greetings'] as List<dynamic>;
      expect(snd.length, 40);
      expect(snd.first, {'t': 1001, 's': 50});
      expect(snd.last, {'t': _nowMs, 's': 90});
    });

    test('wd por palabra: {n, sum, last, t, disp}', () {
      final outcome = finishLesson(
        const UserProgress(),
        _completion(
          voiceAttempts: [
            VoiceAttempt(
              pct: 90,
              words: [_word('hello', 1.0), _word('morning!', 0.5)],
            ),
          ],
        ),
      );
      expect(outcome.progress.wd['hello'], {
        'n': 1,
        'sum': 100.0,
        'last': 100,
        't': _nowMs,
        'disp': 'hello',
      });
      expect(outcome.progress.wd['morning'], {
        'n': 1,
        'sum': 50.0,
        'last': 50,
        't': _nowMs,
        'disp': 'morning',
      });
    });

    test('wd acumula entre lecciones y salta claves de < 2 letras', () {
      final first = finishLesson(
        const UserProgress(),
        _completion(
          voiceAttempts: [
            VoiceAttempt(
              pct: 90,
              words: [_word('hello', 1.0), _word('a', 1.0)],
            ),
          ],
        ),
      ).progress;
      expect(first.wd.containsKey('a'), isFalse);
      final second = finishLesson(
        first,
        _completion(
          voiceAttempts: [
            VoiceAttempt(pct: 80, words: [_word('hello', 0.5)]),
          ],
        ),
      ).progress;
      expect(second.wd['hello'], {
        'n': 2,
        'sum': 150.0,
        'last': 50,
        't': _nowMs,
        'disp': 'hello',
      });
    });

    test('ear: {r, w} acumulados por lección', () {
      final outcome = finishLesson(const UserProgress(), _completion());
      expect(outcome.progress.ear['novice-greetings'], {'r': 5, 'w': 0});
      final withFail = finishLesson(
        const UserProgress(),
        _completion(earOk: 5, earN: 6),
      );
      expect(withFail.progress.ear['novice-greetings'], {'r': 5, 'w': 1});
    });

    test('ear sin intentos: sin entrada', () {
      final outcome = finishLesson(
        const UserProgress(),
        _completion(earOk: 0, earN: 0),
      );
      expect(outcome.progress.ear, isEmpty);
    });

    test('hearts/heartTs se preservan como vienen', () {
      const progress = UserProgress(hearts: 3, heartTs: 123456);
      final outcome = finishLesson(progress, _completion());
      expect(outcome.progress.hearts, 3);
      expect(outcome.progress.heartTs, 123456);
    });

    test('campos fuera del MVP se preservan opacos (unknownFields)', () {
      final progress = UserProgress.fromJson({
        'xp': 0,
        'futureField': {'a': 1},
      });
      final outcome = finishLesson(progress, _completion());
      expect(outcome.progress.unknownFields, {
        'futureField': {'a': 1},
      });
      expect(outcome.progress.toJson()['futureField'], {'a': 1});
    });

    test('no muta el progreso de entrada', () {
      const progress = UserProgress();
      finishLesson(progress, _completion());
      expect(progress.done, isEmpty);
      expect(progress.deck, isEmpty);
      expect(progress.sessions, 0);
      expect(progress.xp, 0);
    });

    test('modo distinto de lesson lanza ArgumentError', () {
      expect(
        () => finishLesson(const UserProgress(), _completion(mode: 'practice')),
        throwsArgumentError,
      );
    });
  });

  group('lessonDeckItems', () {
    test('novice-greetings: 6 palabras + 3 frases', () {
      final items = _greetingsDeckItems;
      expect(items.length, 9);
      expect(items.map((i) => i.key).toList(), [
        'w:hello',
        'w:hi',
        'w:good morning',
        'w:goodbye',
        'w:see you',
        'w:bye',
        's:Hello, good morning!',
        's:Hi, see you later.',
        's:Goodbye, have a nice day.',
      ]);
      expect(items.first.kind, 'palabra');
      expect(items.last.kind, 'frase');
      expect(items.every((i) => i.lesson == 'novice-greetings'), isTrue);
    });

    test('diálogo: solo líneas de B', () {
      final items = lessonDeckItems(const {
        'type': 'dialog',
        'lines': [
          ['A', 'Hello!', '¡Hola!'],
          ['B', 'Hi there!', '¡Hola!'],
          ['B', 'Nice to meet you.', 'Mucho gusto.'],
        ],
      }, 'dlg-1');
      expect(items.map((i) => i.key).toList(), [
        's:Hi there!',
        's:Nice to meet you.',
      ]);
      expect(items.every((i) => i.kind == 'frase'), isTrue);
    });
  });

  group('F1-T13/T14: ausencias (inspección estática)', () {
    String readLib(String path) {
      final file = File('lib/$path');
      expect(file.existsSync(), isTrue, reason: 'falta $path');
      return file.readAsStringSync();
    }

    test(
      'F1-T13: ninguna llamada a la fusión desde el motor ni finishLesson',
      () {
        final callPattern = RegExp(r'mergeStates\s*\(');
        final mapsPattern = RegExp(r'mergeStateMaps\s*\(');
        for (final path in [
          'features/lesson/domain/finish_lesson.dart',
          'features/lesson/domain/lesson_engine.dart',
          'features/lesson/presentation/lesson_bloc.dart',
          'features/progress/presentation/progress_cubit.dart',
        ]) {
          final source = readLib(path);
          expect(callPattern.hasMatch(source), isFalse, reason: path);
          expect(mapsPattern.hasMatch(source), isFalse, reason: path);
        }
      },
    );

    test('F1-T14: finishLesson no llama a la repetición espaciada', () {
      final source = readLib('features/lesson/domain/finish_lesson.dart');
      expect(RegExp(r'\bsm2\s*\(').hasMatch(source), isFalse);
      expect(source.contains('import'), isTrue); // cordura: se leyó
    });

    test('F1-T14: el mazo solo crece con addToDeck (sin tocar tarjetas)', () {
      const progress = UserProgress(
        deck: {
          'w:hello': {
            'en': 'hello',
            'es': 'hola',
            'kind': 'palabra',
            'lesson': 'novice-greetings',
            'ef': 1.3,
            'int': 3,
            'reps': 2,
            'due': 123,
            'lapses': 1,
            'added': 100,
          },
        },
      );
      final outcome = finishLesson(progress, _completion());
      // La tarjeta existente sale idéntica: ni ef, ni int, ni reps,
      // ni due, ni lapses se tocaron (eso sería SM-2).
      expect(outcome.progress.deck['w:hello'], {
        'en': 'hello',
        'es': 'hola',
        'kind': 'palabra',
        'lesson': 'novice-greetings',
        'ef': 1.3,
        'int': 3,
        'reps': 2,
        'due': 123,
        'lapses': 1,
        'added': 100,
      });
    });
  });

  group('F2-T16: racha con protectores vía lección (unificación con '
      'applyAddXp, Q1 de I-F2-06)', () {
    test('hueco de 2 días con 1 protector → racha se mantiene y '
        'se consume el protector', () {
      const progress = UserProgress(
        streak: 5,
        bestStreak: 5,
        freezes: 1,
        lastDay: '2026-11-14',
      );
      final outcome = finishLesson(progress, _completion());
      expect(outcome.streakUp, isTrue);
      expect(outcome.progress.streak, 6);
      expect(outcome.progress.freezes, 0);
      expect(outcome.progress.lastDay, _today);
    });

    test('hueco de 3 días con 1 protector → no alcanza, racha a 1 '
        'y el protector queda', () {
      const progress = UserProgress(
        streak: 5,
        bestStreak: 5,
        freezes: 1,
        lastDay: '2026-11-13',
      );
      final outcome = finishLesson(progress, _completion());
      expect(outcome.progress.streak, 1);
      expect(outcome.progress.freezes, 1);
    });

    test('hueco de 2 días sin protectores → racha a 1 '
        '(comportamiento previo)', () {
      const progress = UserProgress(
        streak: 5,
        bestStreak: 5,
        freezes: 0,
        lastDay: '2026-11-14',
      );
      final outcome = finishLesson(progress, _completion());
      expect(outcome.progress.streak, 1);
      expect(outcome.progress.freezes, 0);
    });

    test('racha llega a 7 → +1 protector', () {
      const progress = UserProgress(
        streak: 6,
        bestStreak: 6,
        freezes: 0,
        lastDay: _yesterday,
      );
      final outcome = finishLesson(progress, _completion());
      expect(outcome.progress.streak, 7);
      expect(outcome.progress.freezes, 1);
    });

    test('racha llega a 14 con 2 protectores → no pasa de 2', () {
      const progress = UserProgress(
        streak: 13,
        bestStreak: 13,
        freezes: 2,
        lastDay: _yesterday,
      );
      final outcome = finishLesson(progress, _completion());
      expect(outcome.progress.streak, 14);
      expect(outcome.progress.freezes, 2);
    });
  });
}
