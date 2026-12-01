// F2-T14, F2-T14b: repaso — vencidas, estadísticas y cola.
//
// Fuentes (tuki-speak, main 6c96a03c):
// - `dueCards` (`src/state.js:87`): `due <= ahora`.
// - `srsStats` (`src/ui.js:2953-2958`): `{total, due, learn, mature}`.
// - Cola (`src/main.js:1623-1626`): vencidas barajadas, máx. 20; sin
//   vencidas, 10 con `ef` más bajo.

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:tukispeak/features/progress/domain/sm2.dart';
import 'package:tukispeak/features/progress/domain/srs_stats.dart';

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

  group('F2-T14 — dueCards', () {
    test('due <= ahora, incluido due == ahora', () {
      final deck = <String, dynamic>{
        'w:past': card(due: nowMs - 1),
        'w:now': card(due: nowMs),
        'w:future': card(due: nowMs + 1),
      };
      final due = dueCards(deck, nowMs);
      expect(due.map((e) => e.key), containsAll(['w:past', 'w:now']));
      expect(due.map((e) => e.key), isNot(contains('w:future')));
    });

    test('mazo vacío → sin vencidas', () {
      expect(dueCards(<String, dynamic>{}, nowMs), isEmpty);
    });

    test('el inglés no es clave única (R-F2-20): mismo texto, '
        'claves distintas, dos tarjetas', () {
      final deck = <String, dynamic>{
        'w:hello': card(en: 'hello', due: 0, lesson: 'novice-greetings'),
        'hw:hello': card(en: 'hello', due: 0, lesson: 'novice-courtesy'),
      };
      final due = dueCards(deck, nowMs);
      expect(due.length, 2);
      expect(due.map((e) => e.key), containsAll(['w:hello', 'hw:hello']));
    });
  });

  group('F2-T14 — srsStats', () {
    test('{total, due, learn: reps<3, mature: reps>=3}', () {
      final deck = <String, dynamic>{
        'w:a': card(due: 0, reps: 0),
        'w:b': card(due: 0, reps: 2),
        'w:c': card(due: nowMs + 1000, reps: 3),
        'w:d': card(due: nowMs + 1000, reps: 5),
      };
      expect(
        srsStats(deck, nowMs),
        const SrsStats(total: 4, due: 2, learn: 2, mature: 2),
      );
    });

    test('mazo vacío → todo a cero', () {
      expect(
        srsStats(<String, dynamic>{}, nowMs),
        const SrsStats(total: 0, due: 0, learn: 0, mature: 0),
      );
    });
  });

  group('F2-T14 — buildReviewQueue con vencidas', () {
    test('devuelve solo vencidas, barajadas, máx. 20', () {
      final deck = <String, dynamic>{
        for (var i = 0; i < 25; i++) 'w:due$i': card(due: 0, en: 'due$i'),
        'w:future': card(due: nowMs + 1000, en: 'future'),
      };
      final queue = buildReviewQueue(deck, nowMs, random: Random(7));
      expect(queue.length, reviewSessionMaxCards);
      expect(queue.map((e) => e.key), isNot(contains('w:future')));
    });

    test('menos de 20 vencidas → todas', () {
      final deck = <String, dynamic>{'w:a': card(due: 0), 'w:b': card(due: 0)};
      final queue = buildReviewQueue(deck, nowMs, random: Random(7));
      expect(queue.length, 2);
      expect(queue.map((e) => e.key), containsAll(['w:a', 'w:b']));
    });
  });

  group('F2-T14 — buildReviewQueue sin vencidas (fallback)', () {
    test('10 tarjetas con ef más bajo', () {
      final deck = <String, dynamic>{
        for (var i = 0; i < 12; i++)
          'w:w$i': card(due: nowMs + 1000, ef: 1.3 + i * 0.1, en: 'w$i'),
      };
      final queue = buildReviewQueue(deck, nowMs, random: Random(7));
      expect(queue.length, reviewFallbackCount);
      expect(
        queue.map((e) => e.key),
        containsAll([for (var i = 0; i < 10; i++) 'w:w$i']),
      );
      expect(queue.map((e) => e.key), isNot(contains('w:w10')));
      expect(queue.map((e) => e.key), isNot(contains('w:w11')));
    });

    test('desempate por due más antiguo', () {
      // 11 tarjetas con el mismo ef: el corte a 10 deja fuera la de
      // due más nuevo.
      final big = <String, dynamic>{
        for (var i = 0; i < 10; i++)
          'w:t$i': card(due: nowMs + 100 + i, ef: 2.0, en: 't$i'),
        'w:last': card(due: nowMs + 9999, ef: 2.0, en: 'last'),
      };
      final queue = buildReviewQueue(big, nowMs, random: Random(7));
      expect(queue.length, 10);
      expect(queue.map((e) => e.key), isNot(contains('w:last')));
    });

    test('menos de 10 tarjetas → todas', () {
      final deck = <String, dynamic>{'w:a': card(due: nowMs + 1000, ef: 2.5)};
      expect(buildReviewQueue(deck, nowMs).length, 1);
    });
  });

  test('F2-T14b — mazo vacío → cola vacía', () {
    expect(buildReviewQueue(<String, dynamic>{}, nowMs), isEmpty);
  });

  test('DeckEntry y SrsStats: igualdad por valor y hashCode', () {
    final a = DeckEntry(
      key: 'w:a',
      card: SrsCard.fromJson(card(due: 0, reps: 1)),
    );
    final b = DeckEntry(
      key: 'w:a',
      card: SrsCard.fromJson(card(due: 0, reps: 1)),
    );
    final different = DeckEntry(
      key: 'w:a',
      card: SrsCard.fromJson(card(due: 0, reps: 1, ef: 1.3)),
    );
    expect(a, b);
    expect(a.hashCode, b.hashCode);
    expect(a, isNot(different));
    expect(a, isNot('w:a'));
    const stats = SrsStats(total: 1, due: 1, learn: 1, mature: 0);
    expect(stats, const SrsStats(total: 1, due: 1, learn: 1, mature: 0));
    expect(
      stats.hashCode,
      const SrsStats(total: 1, due: 1, learn: 1, mature: 0).hashCode,
    );
    expect(stats, isNot(const SrsStats(total: 2, due: 1, learn: 1, mature: 0)));
  });
}
