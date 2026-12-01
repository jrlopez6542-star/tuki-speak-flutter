// F2-T14, F2-T14b, F2-T22: sesión de repaso (ReviewCubit).
//
// Fuentes (tuki-speak, main 6c96a03c):
// - Cola (`src/main.js:1623-1626`): vencidas barajadas, máx. 20;
//   sin vencidas, 10 con `ef` más bajo.
// - Respuesta (`main.js:1654`): `sm2(card, q)`, `reviewed++` por
//   tarjeta, `q < 3` reencola al final.
// - Fin de sesión (`main.js:1634`): +5 XP exactos.
// - Botones q = 1/3/4/5 (`main.js:1653`); q=2 solo por voz
//   (`lessons.js:660`).

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:tukispeak/features/progress/domain/user_progress.dart';
import 'package:tukispeak/features/progress/presentation/progress_cubit.dart';
import 'package:tukispeak/features/progress/presentation/review_cubit.dart';

Map<String, dynamic> card({
  int due = 0,
  int reps = 0,
  double ef = 2.5,
  int interval = 0,
  int lapses = 0,
  String en = 'hello',
  String es = 'hola',
  String kind = 'palabra',
  String lesson = 'novice-greetings',
}) {
  return <String, dynamic>{
    'en': en,
    'es': es,
    'kind': kind,
    'lesson': lesson,
    'ef': ef,
    'int': interval,
    'reps': reps,
    'due': due,
    'lapses': lapses,
    'added': 0,
  };
}

void main() {
  const nowMs = 1000000;

  ProgressCubit progressWith(Map<String, dynamic> deck, {int xp = 0}) {
    return ProgressCubit(
      initial: UserProgress(deck: deck, xp: xp),
    );
  }

  ReviewCubit reviewWith(ProgressCubit progress, {int Function()? nowMsFn}) {
    return ReviewCubit(
      progressCubit: progress,
      nowMs: nowMsFn ?? () => nowMs,
      random: Random(7),
    );
  }

  group('F2-T14 — inicio de sesión', () {
    test('mazo vacío → estado empty', () {
      final cubit = reviewWith(progressWith(<String, dynamic>{}));
      expect(cubit.state.status, ReviewStatus.empty);
      expect(cubit.state.current, isNull);
    });

    test('con vencidas → active, total = vencidas', () {
      final progress = progressWith(<String, dynamic>{
        'w:a': card(due: 0, en: 'a'),
        'w:b': card(due: 0, en: 'b'),
        'w:future': card(due: nowMs + 1000, en: 'future'),
      });
      final cubit = reviewWith(progress);
      expect(cubit.state.status, ReviewStatus.active);
      expect(cubit.state.total, 2);
      expect(cubit.state.remaining, 2);
      expect(cubit.state.answered, 0);
    });

    test('sin vencidas → fallback con las 10 de menor ef', () {
      final deck = <String, dynamic>{
        for (var i = 0; i < 12; i++)
          'w:w$i': card(due: nowMs + 1000, ef: 1.3 + i * 0.1, en: 'w$i'),
      };
      final cubit = reviewWith(progressWith(deck));
      expect(cubit.state.status, ReviewStatus.active);
      expect(cubit.state.total, 10);
    });
  });

  group('F2-T14 — responder', () {
    test('q=4: sm2 actualiza la tarjeta, reviewed++, avanza', () async {
      final progress = progressWith(<String, dynamic>{
        'w:a': card(due: 0, en: 'a'),
        'w:b': card(due: 0, en: 'b'),
      });
      final cubit = reviewWith(progress);
      final firstKey = cubit.state.current!.key;
      await cubit.answer(4);
      final updated = progress.state.deck[firstKey] as Map<String, dynamic>;
      expect(updated['reps'], 1);
      expect(updated['int'], 1);
      expect(updated['due'], nowMs + 86400000);
      expect(progress.state.reviewed, 1);
      expect(cubit.state.status, ReviewStatus.active);
      expect(cubit.state.answered, 1);
      expect(cubit.state.remaining, 1);
      expect(cubit.state.current!.key, isNot(firstKey));
    });

    test(
      'F2-T22 — q=2 por voz: aceptado, reps 0, due +60 s, reencola',
      () async {
        final progress = progressWith(<String, dynamic>{
          'w:a': card(due: 0, reps: 2, interval: 6, en: 'a'),
          'w:b': card(due: 0, en: 'b'),
        });
        final cubit = reviewWith(progress);
        final firstKey = cubit.state.current!.key;
        await cubit.answer(2);
        final updated = progress.state.deck[firstKey] as Map<String, dynamic>;
        expect(updated['reps'], 0);
        expect(updated['int'], 0);
        expect(updated['due'], nowMs + 60000);
        expect(updated['lapses'], 1);
        // Reencolada: tras responder la otra, vuelve a aparecer.
        expect(cubit.state.current!.key, isNot(firstKey));
        await cubit.answer(4);
        expect(cubit.state.current!.key, firstKey);
        expect(cubit.state.status, ReviewStatus.active);
      },
    );

    test('q<3 reencola al final: con 1 tarjeta la sesión no termina', () async {
      final progress = progressWith(<String, dynamic>{
        'w:a': card(due: 0, en: 'a'),
      });
      final cubit = reviewWith(progress);
      await cubit.answer(1);
      expect(cubit.state.status, ReviewStatus.active);
      expect(cubit.state.current!.key, 'w:a');
      expect(cubit.state.answered, 1);
      expect(progress.state.reviewed, 1);
      await cubit.answer(4);
      expect(cubit.state.status, ReviewStatus.finished);
    });

    test('q fuera de 1..5 lanza ArgumentError', () async {
      final progress = progressWith(<String, dynamic>{
        'w:a': card(due: 0, en: 'a'),
      });
      final cubit = reviewWith(progress);
      await expectLater(cubit.answer(0), throwsArgumentError);
      await expectLater(cubit.answer(6), throwsArgumentError);
    });

    test('responder sin sesión no hace nada', () async {
      final progress = progressWith(<String, dynamic>{});
      final cubit = reviewWith(progress);
      await cubit.answer(4);
      expect(progress.state.reviewed, 0);
      expect(progress.state.xp, 0);
    });
  });

  group('F2-T14b — fin de sesión', () {
    test('cola vacía: +5 XP exactos, reviewed acumulado, resumen', () async {
      final progress = progressWith(<String, dynamic>{
        'w:a': card(due: 0, en: 'a'),
      }, xp: 10);
      final cubit = reviewWith(progress);
      await cubit.answer(5);
      expect(cubit.state.status, ReviewStatus.finished);
      expect(cubit.state.xpEarned, 5);
      expect(cubit.state.answered, 1);
      expect(progress.state.xp, 15);
      expect(progress.state.reviewed, 1);
    });

    test('responder tras terminar no hace nada', () async {
      final progress = progressWith(<String, dynamic>{
        'w:a': card(due: 0, en: 'a'),
      }, xp: 10);
      final cubit = reviewWith(progress);
      await cubit.answer(4);
      await cubit.answer(4);
      expect(progress.state.xp, 15);
      expect(progress.state.reviewed, 1);
    });

    test('la siguiente sesión vuelve a aplicar el fallback si no hay '
        'vencidas', () async {
      final progress = progressWith(<String, dynamic>{
        'w:a': card(due: 0, en: 'a'),
      });
      final first = reviewWith(progress);
      await first.answer(4);
      // La tarjeta ya no está vencida (due = ahora + 1 día).
      final second = reviewWith(progress);
      expect(second.state.status, ReviewStatus.active);
      expect(second.state.total, 1);
      expect(second.state.current!.key, 'w:a');
    });
  });
}
