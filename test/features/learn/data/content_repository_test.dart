// Tests de `ContentRepository` (I-07): carga el JSON real, cachea,
// resuelve por ID y rechaza JSON corrupto o con versión no soportada.

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tukispeak/features/content/domain/content_validator.dart';
import 'package:tukispeak/features/learn/data/content_repository.dart';

/// AssetBundle falso que devuelve siempre [json].
class FakeBundle extends AssetBundle {
  FakeBundle(this.json);

  final String json;

  @override
  Future<ByteData> load(String key) async {
    return ByteData.view(Uint8List.fromList(utf8.encode(json)).buffer);
  }
}

Future<Map<String, dynamic>> loadRealJson() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final raw = await rootBundle.loadString('assets/content/course.json');
  return jsonDecode(raw) as Map<String, dynamic>;
}

Map<String, dynamic> deepCopy(Map<String, dynamic> json) =>
    jsonDecode(jsonEncode(json)) as Map<String, dynamic>;

void main() {
  late Map<String, dynamic> realJson;

  setUpAll(() async {
    realJson = await loadRealJson();
  });

  test('carga el JSON real: 17 unidades, 50 lecciones, 12/8/101', () async {
    final repository = ContentRepository();
    final content = await repository.load();

    expect(content.contentVersion, 1);
    expect(content.units.length, 17);
    expect(content.lessons.length, 50);
    expect(content.stories.length, 12);
    expect(content.radio.length, 8);
    expect(content.idioms.length, 101);
    expect(content.mouths.length, 18);
    expect(content.mouthGuides.keys, {'th', 'v', 'r', 'l', 'sh'});
  });

  test('cachea: la segunda carga devuelve la misma instancia', () async {
    final repository = ContentRepository();
    final first = await repository.load();
    final second = await repository.load();
    expect(identical(first, second), isTrue);
  });

  test('resuelve unidades y lecciones por ID estable', () async {
    final repository = ContentRepository();
    final content = await repository.load();

    expect(content.unitById('u0')?.title, isNotEmpty);
    expect(content.unitById('u16')?.lessons, isNotEmpty);
    expect(content.unitById('u99'), isNull);
    expect(content.lessonById('novice-greetings')?.unitId, 'u0');
    expect(content.lessonById('no-existe'), isNull);
  });

  test('JSON corrupto: lanza FormatException', () async {
    final repository = ContentRepository(bundle: FakeBundle('{"units": ['));
    await expectLater(repository.load(), throwsFormatException);
  });

  test('versión no soportada: lanza ContentValidationException', () async {
    final invalid = deepCopy(realJson)..['contentVersion'] = 99;
    final repository = ContentRepository(
      bundle: FakeBundle(jsonEncode(invalid)),
    );
    await expectLater(
      repository.load(),
      throwsA(isA<ContentValidationException>()),
    );
  });

  test('conteos incorrectos: lanza ContentValidationException', () async {
    final invalid = deepCopy(realJson);
    (invalid['units'] as List).removeLast();
    final repository = ContentRepository(
      bundle: FakeBundle(jsonEncode(invalid)),
    );
    await expectLater(
      repository.load(),
      throwsA(isA<ContentValidationException>()),
    );
  });
}
