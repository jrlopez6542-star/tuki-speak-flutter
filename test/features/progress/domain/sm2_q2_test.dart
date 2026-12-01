// F2-T13b: SM-2 regresión q=2 + suelo de ef.
//
// q=2 existe solo por voz (`src/lessons.js:660`:
// `pct >= threshold ? 4 : 2`); la UI de repaso nunca lo ofrece
// (`src/main.js:1653`: botones 1/3/4/5). Port: `src/state.js:73-86`.
//
// El caso central (q=2 → reps=0, int=0, lapses++, due=ahora+60 s,
// ef 2.18) ya lo cubre `sm2_test.dart` (F0-T13); aquí se cierra
// F2-T13b con el suelo de ef: q=2 con ef bajo llega a 1.3, y
// encadenar q=1 nunca baja de 1.3.

import 'package:flutter_test/flutter_test.dart';
import 'package:tukispeak/features/progress/domain/sm2.dart';

void main() {
  const nowMs = 1000000;

  group('F2-T13b — q=2 por voz', () {
    test('q=2: reps 0, int 0, lapses++, due ahora+60 s, ef −0.32', () {
      const card = SrsCard(reps: 2, interval: 6, due: 500, ef: 2.5);
      final next = sm2(card, 2, nowMs: nowMs);
      expect(next.reps, 0);
      expect(next.interval, 0);
      expect(next.due, nowMs + 60000);
      expect(next.lapses, 1);
      // 2.5 + (0.1 - 3 * (0.08 + 3 * 0.02)) = 2.5 - 0.32 = 2.18
      expect(next.ef, closeTo(2.18, 0.0001));
    });

    test('q=2 con ef bajo llega al suelo 1.3', () {
      const card = SrsCard(reps: 1, interval: 1, ef: 1.4);
      final next = sm2(card, 2, nowMs: nowMs);
      // 1.4 - 0.32 = 1.08 → suelo 1.3
      expect(next.ef, 1.3);
      expect(next.reps, 0);
      expect(next.due, nowMs + 60000);
    });
  });

  test('F2-T13b — ef nunca baja de 1.3 aunque se encadenen q=1', () {
    var card = const SrsCard(ef: 1.5);
    for (var i = 0; i < 10; i++) {
      card = sm2(card, 1, nowMs: nowMs + i * 1000);
      expect(card.ef, greaterThanOrEqualTo(1.3));
    }
    expect(card.ef, 1.3);
  });
}
