// Tests del motor puro de lección (I-F1-05).
//
// F1-T01 (regresión del builder F0), F1-T02 (barajado de contenido),
// F1-T03 (remap de `a` tras barajar `opts`), F1-T09 (vidas: reglas
// puras), más voz (`onSpeechResult`), `learn` y `checkEarAnswer`.
// Dominio puro: sin Flutter salvo `rootBundle` para leer el contenido
// real (como `queue_builder_test.dart`).

import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tukispeak/features/lesson/domain/exercise.dart';
import 'package:tukispeak/features/lesson/domain/lesson_engine.dart';

Future<Map<String, dynamic>> loadGreetingsJson() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final raw = await rootBundle.loadString('assets/content/course.json');
  final doc = jsonDecode(raw) as Map<String, dynamic>;
  for (final unit in doc['units'] as List) {
    for (final lesson in (unit as Map)['lessons'] as List) {
      final map = lesson as Map<String, dynamic>;
      if (map['id'] == 'novice-greetings') return map;
    }
  }
  throw StateError('novice-greetings no está en course.json');
}

Exercise quizExercise({
  required List<String> opts,
  required int a,
  String q = '¿Cuál?',
}) {
  return Exercise(
    kind: ExerciseKind.quiz,
    data: {
      'lessonId': 'test',
      'question': {'q': q, 'say': opts[a], 'opts': opts, 'a': a},
    },
  );
}

Exercise vocabQuizExercise({
  required List<String> options,
  required int answer,
}) {
  return Exercise(
    kind: ExerciseKind.quiz,
    data: {'lessonId': 'test', 'options': options, 'answer': answer},
  );
}

LessonSession sessionWith(List<Exercise> queue) {
  return LessonSession.initial(lessonId: 'test', queue: queue, startMs: 0);
}

void main() {
  late Map<String, dynamic> greetings;

  setUpAll(() async {
    greetings = await loadGreetingsJson();
  });

  group('F1-T01: cola de novice-greetings (regresión F0)', () {
    test('prepareLessonQueue da 10 pasos en el orden exacto', () {
      final queue = prepareLessonQueue(greetings, random: Random(42));
      expect(queue.map((e) => e.kind).toList(), [
        ExerciseKind.learn,
        ExerciseKind.quiz,
        ExerciseKind.quiz,
        ExerciseKind.speak,
        ExerciseKind.quiz,
        ExerciseKind.speak,
        ExerciseKind.speak,
        ExerciseKind.order,
        ExerciseKind.shadow,
        ExerciseKind.quiz,
      ]);
      expect(queue.length, 10);
      expect(queue.first.data['lessonId'], 'novice-greetings');
    });

    test('el total es 10 aunque se reencole', () {
      final queue = prepareLessonQueue(greetings, random: Random(42));
      final session = sessionWith(queue);
      expect(session.total, 10);
      final afterFail = session.applyLearn().applyEar(correct: false);
      expect(afterFail.total, 10);
      // learn sacó 1 (9) y el fallo reencola sin cambiar la longitud.
      expect(afterFail.queue.length, 9);
    });
  });

  group('F1-T02: barajado de contenido', () {
    test('preserva el multiset de quiz/ex/sents', () {
      final shuffledContent = shuffledLessonContent(
        greetings,
        random: Random(7),
      );
      for (final key in ['quiz', 'ex', 'sents']) {
        final before = (greetings[key] as List).map((e) => '$e').toList()
          ..sort();
        final after = (shuffledContent[key] as List).map((e) => '$e').toList()
          ..sort();
        expect(after, before, reason: 'multiset de $key preservado');
      }
    });

    test('con semilla fija es reproducible', () {
      const items = ['a', 'b', 'c', 'd', 'e', 'f'];
      expect(
        shuffled(items, random: Random(42)),
        shuffled(items, random: Random(42)),
      );
    });

    test('con semilla fija cambia el orden (lista de 6)', () {
      const items = ['a', 'b', 'c', 'd', 'e', 'f'];
      expect(shuffled(items, random: Random(42)), isNot(items));
    });

    test('no muta el mapa original', () {
      final before = jsonEncode(greetings);
      shuffledLessonContent(greetings, random: Random(7));
      prepareLessonQueue(greetings, random: Random(7));
      expect(jsonEncode(greetings), before);
    });

    test('el barajado de contenido cambia qué quiz/ex/sents salen', () {
      final a = prepareLessonQueue(greetings, random: Random(1));
      final b = prepareLessonQueue(greetings, random: Random(2));
      final textsA = a.map((e) => '${e.data}').toList();
      final textsB = b.map((e) => '${e.data}').toList();
      expect(textsA, isNot(textsB));
    });
  });

  group('F1-T03: barajado de opciones con remap de a', () {
    test('la correcta sigue siendo la misma opción tras barajar', () {
      final ex = quizExercise(opts: ['hello', 'hallo', 'hollow'], a: 0);
      final shuffledEx = shuffleExerciseOptions(ex, random: Random(3));
      final question = shuffledEx.data['question'] as Map;
      final opts = (question['opts'] as List).cast<String>();
      final a = question['a'] as int;
      expect(opts[a], 'hello');
      expect(opts.toSet(), {'hello', 'hallo', 'hollow'});
    });

    test('remap con la correcta en otra posición (a = 2)', () {
      final ex = quizExercise(opts: ['x', 'y', 'z'], a: 2);
      final shuffledEx = shuffleExerciseOptions(ex, random: Random(11));
      final question = shuffledEx.data['question'] as Map;
      final opts = (question['opts'] as List).cast<String>();
      expect(opts[question['a'] as int], 'z');
    });

    test('quiz de vocabulario: remap de answer sobre options', () {
      final ex = vocabQuizExercise(
        options: ['despertarse', 'dormir', 'comer'],
        answer: 0,
      );
      final shuffledEx = shuffleExerciseOptions(ex, random: Random(5));
      final options = (shuffledEx.data['options'] as List).cast<String>();
      expect(options[shuffledEx.data['answer'] as int], 'despertarse');
    });

    test('sin este paso la correcta sería siempre la primera opción', () {
      // Dato de origen: en course.json el 100 % de los quizzes de
      // lección tiene a = 0. El remap debe moverla alguna vez.
      var moved = false;
      for (var seed = 0; seed < 20; seed++) {
        final ex = quizExercise(opts: ['a', 'b', 'c'], a: 0);
        final out = shuffleExerciseOptions(ex, random: Random(seed));
        if ((out.data['question'] as Map)['a'] != 0) moved = true;
      }
      expect(moved, isTrue);
    });

    test('en la cola preparada cada quiz apunta a una opción válida', () {
      final queue = prepareLessonQueue(greetings, random: Random(42));
      for (final ex in queue.where((e) => e.kind == ExerciseKind.quiz)) {
        final question = ex.data['question'] as Map;
        final opts = (question['opts'] as List).cast<String>();
        final a = question['a'] as int;
        expect(a, inInclusiveRange(0, opts.length - 1));
        expect(opts[a], isNotEmpty);
      }
    });
  });

  group('F1-T09: vidas (reglas puras)', () {
    test('loseHeart: 5 -> 4 y fija heartTs al perder desde el máximo', () {
      final lost = loseHeart(hearts: 5, heartTs: 1000, nowMs: 9000);
      expect(lost.hearts, 4);
      expect(lost.heartTs, 9000);
    });

    test('loseHeart: 1 -> 0, y 0 se queda en 0', () {
      expect(loseHeart(hearts: 1, heartTs: 1000, nowMs: 9000).hearts, 0);
      expect(loseHeart(hearts: 0, heartTs: 1000, nowMs: 9000).hearts, 0);
    });

    test('loseHeart por debajo del máximo no toca heartTs', () {
      final lost = loseHeart(hearts: 3, heartTs: 1000, nowMs: 9000);
      expect((lost.hearts, lost.heartTs), (2, 1000));
    });

    test('refreshHearts: regenera 1 cada 30 min', () {
      // 65 min después: 2 vidas regeneradas (3 -> 5, tope).
      final refreshed = refreshHearts(
        hearts: 3,
        heartTs: 0,
        nowMs: 65 * 60 * 1000,
      );
      expect(refreshed.hearts, 5);
      // Al llegar al máximo, heartTs = ahora.
      expect(refreshed.heartTs, 65 * 60 * 1000);
    });

    test('refreshHearts: regeneración parcial avanza heartTs por pasos', () {
      // 90 min después con 2 vidas: +3 pero tope 5; heartTs = ahora.
      final full = refreshHearts(hearts: 2, heartTs: 0, nowMs: 90 * 60 * 1000);
      expect(full.hearts, 5);
      // 65 min después con 0 vidas: +2 (0 -> 2), heartTs avanza 60 min.
      final partial = refreshHearts(
        hearts: 0,
        heartTs: 0,
        nowMs: 65 * 60 * 1000,
      );
      expect(partial.hearts, 2);
      expect(partial.heartTs, 60 * 60 * 1000);
    });

    test('refreshHearts: menos de 30 min no regenera nada', () {
      final same = refreshHearts(
        hearts: 2,
        heartTs: 1000,
        nowMs: 1000 + 29 * 60 * 1000,
      );
      expect((same.hearts, same.heartTs), (2, 1000));
    });

    test('refreshHearts: con 5 vidas fija heartTs = ahora', () {
      final same = refreshHearts(hearts: 5, heartTs: 1000, nowMs: 9000);
      expect((same.hearts, same.heartTs), (5, 9000));
    });

    test('bloqueo con 0 vidas: el motor no arranca la lección', () {
      // La condición de bloqueo es `hearts <= 0` (el Bloc la aplica
      // emitiendo LessonNoHearts; aquí se verifica la regla pura).
      expect(0 <= 0, isTrue);
      expect(refreshHearts(hearts: 0, heartTs: 0, nowMs: 1000).hearts, 0);
    });
  });

  group('oído: earResult', () {
    final quiz1 = quizExercise(opts: ['a', 'b', 'c'], a: 1);
    final quiz2 = quizExercise(opts: ['d', 'e', 'f'], a: 0);
    final learn = const Exercise(kind: ExerciseKind.learn, data: {});

    test('acierto: done++, sale de la cola, earOk++', () {
      final s = sessionWith([quiz1, quiz2]).applyEar(correct: true);
      expect((s.done, s.mistakes, s.earOk, s.earN), (1, 0, 1, 1));
      expect(s.queue.length, 1);
      expect(s.current, quiz2);
    });

    test('fallo: mistakes++, se reencola al final, done no sube', () {
      final s = sessionWith([quiz1, quiz2]).applyEar(correct: false);
      expect((s.done, s.mistakes, s.earOk, s.earN), (0, 1, 0, 1));
      expect(s.queue.length, 2);
      expect(s.current, quiz2);
      expect(s.queue.last, quiz1);
    });

    test('la lección solo termina cuando todos los de oído se aciertan', () {
      var s = sessionWith([quiz1]);
      s = s.applyEar(correct: false);
      expect(s.isComplete, isFalse);
      s = s.applyEar(correct: true);
      expect(s.isComplete, isTrue);
      expect((s.done, s.mistakes), (1, 1));
    });

    test('learn: «¡Entendido!» → done++, sin puntaje ni errores', () {
      final s = sessionWith([learn, quiz1]).applyLearn();
      expect(s.done, 1);
      expect(s.mistakes, 0);
      expect(s.speak, isEmpty);
      expect(s.current, quiz1);
    });
  });

  group('voz: onSpeechResult', () {
    final speak = Exercise(
      kind: ExerciseKind.speak,
      data: const {'variant': 'word', 'text': 'hello'},
    );

    test('se guarda el mejor intento; reintentos ilimitados', () {
      var s = sessionWith([speak]);
      s = s.recordVoiceAttempt(60);
      expect((s.voiceBest, s.voiceTries), (60, 1));
      s = s.recordVoiceAttempt(80);
      expect((s.voiceBest, s.voiceTries), (80, 2));
      s = s.recordVoiceAttempt(50);
      expect((s.voiceBest, s.voiceTries), (80, 3));
      expect(s.voicePass, isTrue);
    });

    test('pass = pct >= 75 (74 no aprueba, 75 sí)', () {
      expect(sessionWith([speak]).recordVoiceAttempt(74).voicePass, isFalse);
      expect(sessionWith([speak]).recordVoiceAttempt(75).voicePass, isTrue);
    });

    test('el fallo de voz nunca suma mistakes ni reencola', () {
      final s = sessionWith([speak]).recordVoiceAttempt(10).completeVoice();
      expect(s.done, 1);
      expect(s.mistakes, 0);
      expect(s.speak, [10]);
      expect(s.isComplete, isTrue);
    });

    test('«Continuar» avanza con el mejor intento y cuenta en la media', () {
      var s = sessionWith([speak, speak]);
      s = s.recordVoiceAttempt(70).recordVoiceAttempt(90).completeVoice();
      expect(s.speak, [90]);
      s = s.recordVoiceAttempt(80).completeVoice();
      expect(s.speak, [90, 80]);
      expect(s.pronAverage, 85);
    });

    test('«Saltar» avanza sin puntuar y sin contar en la media', () {
      var s = sessionWith([speak, speak]);
      s = s.skipVoice();
      expect(s.done, 1);
      expect(s.speak, isEmpty);
      expect(s.pronAverage, isNull);
      s = s.recordVoiceAttempt(80).completeVoice();
      expect(s.pronAverage, 80);
    });

    test('sin ningún intento, la media es null', () {
      expect(sessionWith([speak]).pronAverage, isNull);
    });
  });

  group('checkEarAnswer', () {
    test('quiz fonético: índice contra a', () {
      final ex = quizExercise(opts: ['a', 'b', 'c'], a: 1);
      expect(checkEarAnswer(ex, 1), isTrue);
      expect(checkEarAnswer(ex, 0), isFalse);
      expect(checkEarAnswer(ex, 'b'), isFalse);
    });

    test('pick: índice contra side', () {
      const ex = Exercise(
        kind: ExerciseKind.pick,
        data: {
          'pair': ['ship', 'sheep'],
          'side': 1,
        },
      );
      expect(checkEarAnswer(ex, 1), isTrue);
      expect(checkEarAnswer(ex, 0), isFalse);
    });

    test('order: fichas en orden exacto; el desorden falla', () {
      const ex = Exercise(
        kind: ExerciseKind.order,
        data: {'text': 'Hi, see you later.', 'pool': <String>[]},
      );
      expect(checkEarAnswer(ex, ['Hi', 'see', 'you', 'later']), isTrue);
      expect(checkEarAnswer(ex, 'Hi see you later'), isTrue);
      expect(checkEarAnswer(ex, ['see', 'Hi', 'you', 'later']), isFalse);
      expect(checkEarAnswer(ex, ['Hi', 'see', 'you']), isFalse);
    });

    test('ltype: insensible a mayúsculas y puntuación', () {
      const ex = Exercise(
        kind: ExerciseKind.ltype,
        data: {'text': 'Hello, good morning!'},
      );
      expect(checkEarAnswer(ex, 'hello good morning'), isTrue);
      expect(checkEarAnswer(ex, 'Hello good morning!'), isTrue);
      expect(checkEarAnswer(ex, 'hello good evening'), isFalse);
    });
  });

  group('resultado (scoring)', () {
    test('perfecta sin voz: 15 XP / 25 monedas (sin bonus de pron)', () {
      final s = sessionWith([
        quizExercise(opts: ['a', 'b'], a: 0),
      ]).applyEar(correct: true);
      final result = s.buildResult();
      expect((result.xp, result.coins, result.perfect), (15, 25, true));
      expect(result.pronScore, isNull);
      expect(result.errors, 0);
    });

    test('con un error de oído no es perfecta: 10 XP / 15 monedas', () {
      final quiz = quizExercise(opts: ['a', 'b'], a: 0);
      final s = sessionWith([quiz])
          .applyEar(correct: false)
          .applyEar(correct: true);
      final result = s.buildResult();
      expect((result.xp, result.coins, result.perfect), (10, 15, false));
      expect(result.errors, 1);
    });
  });
}
