// F0-T13: SM-2 variante propia (port de `src/state.js:73-86`).
//
// Los valores esperados se calcularon contra el código fuente, no contra
// la implementación de `sm2.dart`:
// - `ef` tras `q`: `2.5 + (0.1 - (5-q) * (0.08 + (5-q) * 0.02))`.
//   q=5 → 2.6; q=4 → 2.5; q=3 → 2.36; q=2 → 2.18; q=0 → 1.7.
// - `reps == 0`: q=3 → int 1; q=4 → int 1; q=5 → int 3.
// - `reps == 1`: q=3 → int 3; q=4/q=5 → int 6.
// - `reps >= 2`: `round(int * ef * factor)`, factor 0.8 (q=3), 1 (q=4),
//   1.3 (q=5), con el `ef` ANTERIOR a la actualización.

import 'package:flutter_test/flutter_test.dart';
import 'package:tukispeak/features/progress/domain/sm2.dart';

void main() {
  const nowMs = 1000000;

  group('sm2 — fallo (q < 3)', () {
    test('q=2: reps 0, int 0, due +60 s, lapses 1, ef 2.18', () {
      const card = SrsCard(reps: 2, interval: 6, due: 500, ef: 2.5);
      final next = sm2(card, 2, nowMs: nowMs);
      expect(next.reps, 0);
      expect(next.interval, 0);
      expect(next.due, nowMs + 60000);
      expect(next.lapses, 1);
      expect(next.ef, closeTo(2.18, 0.0001));
    });

    test('q=0: ef no baja del mínimo 1.3', () {
      const card = SrsCard(ef: 1.3);
      final next = sm2(card, 0, nowMs: nowMs);
      expect(next.ef, 1.3);
      expect(next.due, nowMs + 60000);
    });

    test('el fallo también actualiza ef (línea 80, no solo el éxito)', () {
      const card = SrsCard(ef: 2.5);
      final next = sm2(card, 1, nowMs: nowMs);
      // 2.5 + (0.1 - 4 * (0.08 + 4 * 0.02)) = 2.5 - 0.54 = 1.96
      expect(next.ef, closeTo(1.96, 0.0001));
    });
  });

  group('sm2 — reps 0 (variante propia 1/3, no 1/6 estándar)', () {
    test('q=3 → int 1', () {
      final next = sm2(const SrsCard(), 3, nowMs: nowMs);
      expect(next.interval, 1);
      expect(next.reps, 1);
      expect(next.due, nowMs + 1 * sm2DayMs);
      expect(next.ef, closeTo(2.36, 0.0001));
    });

    test('q=4 → int 1 (no 2 ni 3)', () {
      final next = sm2(const SrsCard(), 4, nowMs: nowMs);
      expect(next.interval, 1);
      expect(next.ef, closeTo(2.5, 0.0001));
    });

    test('q=5 → int 3', () {
      final next = sm2(const SrsCard(), 5, nowMs: nowMs);
      expect(next.interval, 3);
      expect(next.due, nowMs + 3 * sm2DayMs);
      expect(next.ef, closeTo(2.6, 0.0001));
    });
  });

  group('sm2 — reps 1 (variante propia 3/6)', () {
    test('q=3 → int 3', () {
      const card = SrsCard(reps: 1, interval: 1, ef: 2.5);
      final next = sm2(card, 3, nowMs: nowMs);
      expect(next.interval, 3);
      expect(next.reps, 2);
    });

    test('q=4 → int 6', () {
      const card = SrsCard(reps: 1, interval: 1, ef: 2.5);
      expect(sm2(card, 4, nowMs: nowMs).interval, 6);
    });

    test('q=5 → int 6', () {
      const card = SrsCard(reps: 1, interval: 1, ef: 2.5);
      expect(sm2(card, 5, nowMs: nowMs).interval, 6);
    });
  });

  group('sm2 — reps >= 2 (round(int * ef * factor), ef anterior)', () {
    test('q=4, int 6, ef 2.5 → 15', () {
      const card = SrsCard(reps: 2, interval: 6, ef: 2.5);
      final next = sm2(card, 4, nowMs: nowMs);
      expect(next.interval, 15);
      expect(next.due, nowMs + 15 * sm2DayMs);
    });

    test('q=3, int 6, ef 2.5 → 12 (factor 0.8)', () {
      const card = SrsCard(reps: 2, interval: 6, ef: 2.5);
      expect(sm2(card, 3, nowMs: nowMs).interval, 12);
    });

    test('q=5, int 6, ef 2.5 → 20 (factor 1.3; 19.5 redondea a 20)', () {
      const card = SrsCard(reps: 2, interval: 6, ef: 2.5);
      expect(sm2(card, 5, nowMs: nowMs).interval, 20);
    });
  });

  test('sm2 no muta la tarjeta original', () {
    const card = SrsCard(reps: 1, interval: 1, ef: 2.5);
    sm2(card, 5, nowMs: nowMs);
    expect(card.reps, 1);
    expect(card.interval, 1);
    expect(card.ef, 2.5);
  });

  test('quality fuera de 0-5 lanza ArgumentError', () {
    expect(() => sm2(const SrsCard(), 6, nowMs: nowMs), throwsArgumentError);
    expect(() => sm2(const SrsCard(), -1, nowMs: nowMs), throwsArgumentError);
  });

  group('sm2IntervalLabel (port de sm2Preview + intervalLabel)', () {
    test('q < 3 → 1 min', () {
      expect(sm2IntervalLabel(const SrsCard(), 2), '1 min');
    });

    test('tarjeta nueva, q=5 → 3 días', () {
      expect(sm2IntervalLabel(const SrsCard(), 5), '3 días');
    });

    test('tarjeta nueva, q=3 → 1 día', () {
      expect(sm2IntervalLabel(const SrsCard(), 3), '1 día');
    });

    test('reps 1, q=3 → 3 días', () {
      const card = SrsCard(reps: 1, interval: 1);
      expect(sm2IntervalLabel(card, 3), '3 días');
    });
  });

  test('SrsCard conserva campos extra y hace round-trip JSON', () {
    final card = SrsCard.fromJson(<String, dynamic>{
      'reps': 1,
      'int': 3,
      'due': 123,
      'ef': 2.5,
      'lapses': 0,
      'en': 'hello',
      'es': 'hola',
      'kind': 'word',
      'lesson': 'novice-greetings',
    });
    expect(card.interval, 3);
    expect(card.extra['en'], 'hello');
    final json = card.toJson();
    expect(json['int'], 3);
    expect(json['en'], 'hello');
    expect(SrsCard.fromJson(json).extra['lesson'], 'novice-greetings');
  });
}
