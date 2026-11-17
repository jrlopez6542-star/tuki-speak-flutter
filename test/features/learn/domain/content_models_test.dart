// F0-T04, F0-T05, F0-T06, F0-T10 (ACCEPTANCE-001):
// parseo de `course.json`, IDs únicos y estables, conteos de contenido
// (17/50/12/8/101, 76 quiz de lección) y derivación de vocabulario.
//
// Carga el JSON REAL con rootBundle (no una copia de juguete).

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tukispeak/features/learn/domain/content_models.dart';
import 'package:tukispeak/features/learn/domain/lesson.dart';
import 'package:tukispeak/features/learn/domain/unit.dart';

Future<Map<String, dynamic>> loadCourseJson() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final raw = await rootBundle.loadString('assets/content/course.json');
  return jsonDecode(raw) as Map<String, dynamic>;
}

void main() {
  late Map<String, dynamic> doc;
  late List<Unit> units;
  late List<Lesson> lessons;
  late List<Story> stories;
  late List<RadioEpisode> radio;
  late List<Idiom> idioms;
  late Map<String, List<MouthDiagram>> mouths;
  late Map<String, MouthGuide> mouthGuides;

  setUpAll(() async {
    doc = await loadCourseJson();
    units = (doc['units'] as List)
        .map((u) => Unit.fromJson(u as Map<String, dynamic>))
        .toList();
    lessons = units.expand((u) => u.lessons).toList();
    stories = (doc['stories'] as List)
        .map((s) => Story.fromJson(s as Map<String, dynamic>))
        .toList();
    radio = (doc['radio'] as List)
        .map((r) => RadioEpisode.fromJson(r as Map<String, dynamic>))
        .toList();
    idioms = (doc['idioms'] as List)
        .map((i) => Idiom.fromJson(i as Map<String, dynamic>))
        .toList();
    mouths = (doc['mouths'] as Map<String, dynamic>).map(
      (k, v) => MapEntry(
        k,
        (v as List)
            .map((d) => MouthDiagram.fromJson(d as Map<String, dynamic>))
            .toList(),
      ),
    );
    mouthGuides = (doc['mouthGuides'] as Map<String, dynamic>).map(
      (k, v) => MapEntry(k, MouthGuide.fromJson(v as Map<String, dynamic>)),
    );
  });

  test('F0-T04: el JSON parsea y contentVersion es 1', () {
    expect(doc['contentVersion'], 1);
    expect(doc['appVersion'], '2.45.1');
    expect(units, isNotEmpty);
  });

  test('F0-T06: conteos 17/50/12/8/101 y 76 quiz de lección', () {
    expect(units.length, 17);
    expect(lessons.length, 50);
    expect(stories.length, 12);
    expect(radio.length, 8);
    expect(idioms.length, 101);
    final quizTotal = lessons
        .expand((l) => l.quiz ?? const <QuizQuestion>[])
        .length;
    expect(quizTotal, 76);
    // Historias y radio: 3 preguntas cada una.
    expect(stories.expand((s) => s.qs).length, 36);
    expect(radio.expand((r) => r.qs).length, 24);
    // Tipos: 28 fonética, 12 diálogo, 10 vocabulario.
    expect(lessons.where((l) => l.type == null).length, 28);
    expect(lessons.where((l) => l.type == 'dialog').length, 12);
    expect(lessons.where((l) => l.type == 'vocab').length, 10);
  });

  test('F0-T05: IDs únicos y estables', () {
    expect(units.map((u) => u.id).toSet().length, 17);
    expect(units.map((u) => u.id).toList(), List.generate(17, (i) => 'u$i'));
    expect(lessons.map((l) => l.id).toSet().length, 50);
    expect(
      stories.map((s) => s.id).toList(),
      List.generate(12, (i) => 's${i + 1}'),
    );
    expect(
      radio.map((r) => r.id).toList(),
      List.generate(8, (i) => 'r${i + 1}'),
    );
    // idx global 0..49 en orden; li y unitId coherentes.
    for (var i = 0; i < lessons.length; i++) {
      expect(lessons[i].idx, i);
    }
    for (final unit in units) {
      for (var li = 0; li < unit.lessons.length; li++) {
        expect(unit.lessons[li].unitId, unit.id);
        expect(unit.lessons[li].li, li);
      }
    }
  });

  test('spot-checks: u0, novice-greetings, idiom 0..100', () {
    final u0 = units.first;
    expect(u0.id, 'u0');
    expect(u0.title, 'Primeros pasos: Frases esenciales');
    expect(u0.lessons.length, 3);
    final greetings = lessons.firstWhere((l) => l.id == 'novice-greetings');
    expect(greetings.unitId, 'u0');
    expect(greetings.idx, 0);
    expect(greetings.li, 0);
    expect(greetings.type, isNull);
    expect(greetings.ex?.length, 6);
    expect(greetings.sents?.length, 3);
    expect(greetings.quiz?.length, 3);
    expect(greetings.pairLabels, ['H suave (inglés)', 'J fuerte (español)']);
    // Modismos en orden exacto, index 0..100.
    for (var i = 0; i < idioms.length; i++) {
      expect(idioms[i].index, i);
    }
    expect(idioms.first.en, 'Break the ice');
    expect(idioms.first.reg, 'idiom');
    expect(idioms.map((i) => i.reg).toSet(), containsAll(['idiom', 'slang']));
    // Historias y radio: niveles y duraciones.
    expect(stories.map((s) => s.level).toSet(), {'A1', 'A2', 'B1', 'B2'});
    expect(radio.every((r) => r.mins == 2 || r.mins == 3), isTrue);
    expect(stories.every((s) => s.qs.length == 3), isTrue);
    expect(radio.every((r) => r.qs.length == 3), isTrue);
  });

  test('boca: MOUTHS (18) y MOUTH_GUIDES (5)', () {
    expect(mouths.length, 18);
    expect(mouths['ih-ee']?.length, 2);
    expect(mouths['ih-ee']?.first.cap, '/ɪ/ corta: relajada');
    expect(mouths['novice-greetings']?.length, 2);
    expect(mouthGuides.keys.toSet(), {'th', 'v', 'r', 'l', 'sh'});
    expect(mouthGuides['th']?.words.length, 5);
  });

  test('F0-T10: derivación de vocabulario (main.js:553)', () {
    for (final lesson in lessons.where((l) => l.type == 'vocab')) {
      final items = lesson.items!;
      expect(items.length, 6);
      expect(
        lesson.ex,
        items.map((i) => [i[0], i[1]]).toList(),
        reason: '${lesson.id}: ex = items.map([i0,i1])',
      );
      expect(
        lesson.sents,
        items.map((i) => [i[2], i[3]]).toList(),
        reason: '${lesson.id}: sents = items.map([i2,i3])',
      );
    }
    // El 5.º elemento (distractor) solo existe en falsos amigos.
    final ff1 = lessons.firstWhere((l) => l.id == 'ff-1');
    expect(ff1.items?.first.length, 5);
    expect(ff1.items?.first[4], 'actualmente');
  });

  test('round-trip: Unit toJson/fromJson preserva los datos', () {
    final u0 = units.first;
    final back = Unit.fromJson(u0.toJson());
    expect(back.id, u0.id);
    expect(
      back.lessons.map((l) => l.id).toList(),
      u0.lessons.map((l) => l.id).toList(),
    );
    final story = stories.first;
    expect(Story.fromJson(story.toJson()).id, story.id);
    final idiom = idioms.first;
    expect(Idiom.fromJson(idiom.toJson()).en, idiom.en);
  });
}
