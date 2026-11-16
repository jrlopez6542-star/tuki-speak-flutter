// F0-T11 (ACCEPTANCE-001): desbloqueo secuencial.
// Port de `isUnlocked` (`src/main.js:568`): freeMode || idx==0 ||
// done(prev) || done(self).

import 'package:flutter_test/flutter_test.dart';
import 'package:tukispeak/features/learn/domain/unlock.dart';

void main() {
  group('isUnlocked', () {
    test('freeMode desbloquea todo', () {
      expect(
        isUnlocked(
          freeMode: true,
          idx: 5,
          isDone: (_) => false,
          id: 'x',
          previousId: 'prev',
        ),
        isTrue,
      );
    });

    test('idx 0 siempre desbloqueado (novice-greetings)', () {
      expect(
        isUnlocked(
          freeMode: false,
          idx: 0,
          isDone: (_) => false,
          id: 'novice-greetings',
          previousId: null,
        ),
        isTrue,
      );
    });

    test('segunda lección bloqueada sin nada hecho', () {
      expect(
        isUnlocked(
          freeMode: false,
          idx: 1,
          isDone: (_) => false,
          id: 'novice-courtesy',
          previousId: 'novice-greetings',
        ),
        isFalse,
      );
    });

    test('segunda lección desbloqueada con la anterior hecha', () {
      final done = {'novice-greetings'};
      expect(
        isUnlocked(
          freeMode: false,
          idx: 1,
          isDone: done.contains,
          id: 'novice-courtesy',
          previousId: 'novice-greetings',
        ),
        isTrue,
      );
    });

    test('lección desbloqueada si ella misma está hecha', () {
      final done = {'novice-courtesy'};
      expect(
        isUnlocked(
          freeMode: false,
          idx: 1,
          isDone: done.contains,
          id: 'novice-courtesy',
          previousId: 'novice-greetings',
        ),
        isTrue,
      );
    });

    test('lección 3 bloqueada si solo está hecha la 1', () {
      final done = {'novice-greetings'};
      expect(
        isUnlocked(
          freeMode: false,
          idx: 2,
          isDone: done.contains,
          id: 'novice-survival',
          previousId: 'novice-courtesy',
        ),
        isFalse,
      );
    });
  });
}
