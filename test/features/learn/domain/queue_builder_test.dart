// Cola de ejercicios de una lección (port determinista de `buildLesson`,
// `src/lessons.js:22-52`, y `buildVocabLesson`, `src/ui.js:1234-1251`).
// Se prueba contra lecciones REALES del JSON exportado.

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tukispeak/features/learn/domain/queue_builder.dart';

Future<Map<String, Map<String, dynamic>>> loadLessons() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final raw = await rootBundle.loadString('assets/content/course.json');
  final doc = jsonDecode(raw) as Map<String, dynamic>;
  final out = <String, Map<String, dynamic>>{};
  for (final unit in doc['units'] as List) {
    for (final lesson in (unit as Map)['lessons'] as List) {
      final map = lesson as Map<String, dynamic>;
      out[map['id'] as String] = map;
    }
  }
  return out;
}

List<String> kindsOf(List<QueueItem> queue) =>
    queue.map((q) => q.kind).toList();

void main() {
  late Map<String, Map<String, dynamic>> lessons;

  setUpAll(() async {
    lessons = await loadLessons();
  });

  group('fonética (novice-greetings: quiz, sin pares)', () {
    test('modo lesson: 10 pasos en el orden de la PWA', () {
      final queue = buildQueue(lessons['novice-greetings']!);
      // Sin pairs, earEx/sayPair caen a quiz (src/lessons.js:20,43,47).
      expect(kindsOf(queue), [
        'learn',
        'quiz',
        'quiz',
        'speak',
        'quiz',
        'speak',
        'speak',
        'order',
        'shadow',
        'quiz',
      ]);
      expect(queue[0].data['lessonId'], 'novice-greetings');
      expect(queue[1].data['question']['q'], '¿Cómo suena la «H» en «Hello»?');
      expect(queue[3].data['variant'], 'word');
      expect(queue[3].data['text'], 'hello');
      expect(queue[6].data['variant'], 'sentence');
      expect(queue[6].data['text'], 'Hello, good morning!');
      expect(queue[7].data['pool'], contains('Hello, good morning!'));
    });

    test('modo practice: sin learn, speak extra al final', () {
      final queue = buildQueue(lessons['novice-greetings']!, mode: 'practice');
      expect(kindsOf(queue), [
        'quiz',
        'quiz',
        'speak',
        'quiz',
        'speak',
        'speak',
        'order',
        'shadow',
        'quiz',
        'speak',
      ]);
      expect(queue.last.data['text'], 'good morning');
    });
  });

  test('fonética sin quiz (ih-ee): pick/saypair desde pairs', () {
    final queue = buildQueue(lessons['ih-ee']!);
    expect(kindsOf(queue), [
      'learn',
      'pick',
      'pick',
      'speak',
      'saypair',
      'speak',
      'speak',
      'order',
      'shadow',
      'saypair',
    ]);
    expect(queue[1].data['pair'], ['ship', 'sheep']);
  });

  group('diálogo', () {
    test('c-greet (4 líneas B): learn + 4 dialog + ltype + order + shadow', () {
      final queue = buildQueue(lessons['c-greet']!);
      expect(kindsOf(queue), [
        'learn',
        'dialog',
        'dialog',
        'ltype',
        'dialog',
        'order',
        'dialog',
        'shadow',
      ]);
      expect(queue[1].data['lineIndex'], 1);
      expect(queue[2].data['lineIndex'], 3);
      expect(queue[3].data['text'], isNotEmpty);
      expect(queue[5].data['pool'], hasLength(8));
    });

    test('c-debate (3 líneas B): 7 pasos', () {
      final queue = buildQueue(lessons['c-debate']!);
      expect(kindsOf(queue), [
        'learn',
        'dialog',
        'dialog',
        'ltype',
        'dialog',
        'order',
        'shadow',
      ]);
    });

    test('modo practice: sin learn', () {
      final queue = buildQueue(lessons['c-greet']!, mode: 'practice');
      expect(queue.first.kind, 'dialog');
      expect(queue.length, 7);
    });
  });

  group('vocabulario (pv-daily)', () {
    test('modo lesson: 9 pasos en el orden de la PWA', () {
      final queue = buildQueue(lessons['pv-daily']!);
      expect(kindsOf(queue), [
        'learn',
        'quiz',
        'quiz',
        'speak',
        'quiz',
        'speak',
        'order',
        'shadow',
        'quiz',
      ]);
      // meaningQ: la respuesta correcta es la primera opción.
      expect(queue[1].data['question'], '¿Qué significa «wake up»?');
      expect(queue[1].data['options'][0], 'despertarse');
      expect(queue[1].data['answer'], 0);
      // enQ: ¿cómo se dice ... en inglés?
      expect(queue[4].data['question'], '¿Cómo se dice «encender» en inglés?');
      expect(queue[4].data['options'][0], 'turn on');
      // speak de palabra y de frase ejemplo.
      expect(queue[3].data['text'], 'wake up');
      expect(queue[5].data['text'], 'I get up right after my alarm.');
      // order con el pool de frases ejemplo.
      expect(queue[6].data['pool'], hasLength(6));
    });

    test('falsos amigos: el distractor entra en las opciones', () {
      final queue = buildQueue(lessons['ff-1']!);
      final first = queue[1].data;
      expect(first['options'], contains('actualmente'));
      expect(
        first['explanation'],
        contains('Ojo: NO significa «actualmente».'),
      );
    });

    test('modo practice: sin learn, speak extra al final', () {
      final queue = buildQueue(lessons['pv-daily']!, mode: 'practice');
      expect(queue.first.kind, 'quiz');
      expect(queue.length, 9);
      expect(queue.last.kind, 'speak');
      expect(queue.last.data['text'], 'look for');
    });
  });

  test('lección sin datos suficientes no lanza', () {
    // Sin ex/sents/pairs/quiz no hay pasos construibles, salvo `learn`
    // en modo lesson (la PWA también lo añade siempre en modo lesson).
    expect(buildQueue({'id': 'vacia'}).map((q) => q.kind).toList(), ['learn']);
    expect(buildQueue({'id': 'vacia'}, mode: 'practice'), isEmpty);
  });
}
