// F0-T07, F0-T08, F0-T09 (ACCEPTANCE-001): el validador acepta el JSON
// real y rechaza versión no soportada, conteos incorrectos e IDs
// duplicados; el JSON corrupto no parsea.

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tukispeak/features/content/domain/content_validator.dart';

Future<Map<String, dynamic>> loadCourseJson() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final raw = await rootBundle.loadString('assets/content/course.json');
  return jsonDecode(raw) as Map<String, dynamic>;
}

/// Copia profunda del JSON (para mutar sin tocar el original).
Map<String, dynamic> deepCopy(Map<String, dynamic> json) =>
    jsonDecode(jsonEncode(json)) as Map<String, dynamic>;

void main() {
  late Map<String, dynamic> valid;

  setUpAll(() async {
    valid = await loadCourseJson();
  });

  test('JSON válido: sin errores', () {
    expect(validateContent(valid), isEmpty);
  });

  test('F0-T08: contentVersion 99 rechazada', () {
    final bad = deepCopy(valid)..['contentVersion'] = 99;
    final errors = validateContent(bad);
    expect(errors, isNotEmpty);
    expect(errors.join(' '), contains('99'));
  });

  test('contentVersion ausente rechazada', () {
    final bad = deepCopy(valid)..remove('contentVersion');
    expect(validateContent(bad), isNotEmpty);
  });

  test('F0-T09: falta 1 lección en u0 rechazada', () {
    final bad = deepCopy(valid);
    final units = bad['units'] as List;
    (units[0]['lessons'] as List).removeAt(0);
    final errors = validateContent(bad);
    expect(errors, isNotEmpty);
    expect(errors.join(' '), contains('50'));
  });

  test('id de lección duplicado rechazado', () {
    final bad = deepCopy(valid);
    final units = bad['units'] as List;
    final u0lessons = units[0]['lessons'] as List;
    final copy = jsonDecode(jsonEncode(u0lessons[0])) as Map<String, dynamic>;
    (units[1]['lessons'] as List).add(copy);
    final errors = validateContent(bad);
    expect(errors, isNotEmpty);
    expect(errors.join(' '), contains('duplicada'));
  });

  test('falta 1 modismo rechazado', () {
    final bad = deepCopy(valid);
    (bad['idioms'] as List).removeLast();
    expect(validateContent(bad), isNotEmpty);
  });

  test('modismos fuera de orden rechazados', () {
    final bad = deepCopy(valid);
    final idioms = bad['idioms'] as List;
    final first = idioms.removeAt(0);
    idioms.add(first);
    expect(validateContent(bad), isNotEmpty);
  });

  test('quiz de historia con 2 opciones rechazado', () {
    final bad = deepCopy(valid);
    final stories = bad['stories'] as List;
    (stories[0]['qs'][0]['opts'] as List).removeLast();
    expect(validateContent(bad), isNotEmpty);
  });

  test('quiz de lección con 2 opciones ACEPTADO (dato real de la PWA)', () {
    // 10 preguntas reales tienen 2 opciones (ver content_validator.dart).
    // El JSON válido ya las contiene y valida sin errores.
    expect(validateContent(valid), isEmpty);
    final bad = deepCopy(valid);
    final units = bad['units'] as List;
    final lesson = (units[0]['lessons'] as List)[0] as Map<String, dynamic>;
    (lesson['quiz'][0]['opts'] as List).removeLast();
    expect(validateContent(bad), isEmpty);
  });

  test('F0-T07: JSON corrupto (sintaxis) no parsea', () {
    expect(() => jsonDecode('{"contentVersion": 1,}'), throwsFormatException);
    expect(() => jsonDecode('{"units": [}'), throwsFormatException);
  });

  test('mouths con clave que no es lección rechazado', () {
    final bad = deepCopy(valid);
    (bad['mouths'] as Map<String, dynamic>)['no-existe'] = [
      {'t': 'x', 'lips': 'y', 'o': 0.1, 'v': 1, 'cap': 'z'},
    ];
    expect(validateContent(bad), isNotEmpty);
  });
}
