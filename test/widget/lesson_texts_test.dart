// F1-T25 (ACCEPTANCE-001): todos los textos nuevos de lección/voz/
// victoria viven en `l10n/es_419.dart` (ningún string suelto en los
// widgets de lección).
//
// Dos comprobaciones:
// 1. Escaneo de fuentes: en `lib/features/lesson/presentation/` ningún
//    `Text` se construye con un literal que contenga letras (los
//    emojis `🔊`/`🐢`/`🏆` son glifos de icono, no copy), y ningún
//    `tooltip:` lleva un literal. Las interpolaciones (`'$x'`,
//    `'+$xp'`) son valores dinámicos, no copy, y el escaneo las excluye.
// 2. Tiempo de ejecución: los textos clave del flujo son exactamente
//    las constantes de [Es419] (no copias literales en los widgets).

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tukispeak/features/learn/data/content_repository.dart';
import 'package:tukispeak/features/lesson/presentation/lesson_bloc.dart';
import 'package:tukispeak/l10n/es_419.dart';

import '../test_helpers.dart';
import 'lesson_test_driver.dart';

void main() {
  late CourseContent realContent;

  setUpAll(() async {
    realContent = await loadRealContent();
  });

  test('F1-T25: sin strings sueltos en los widgets de lección', () {
    final dir = Directory('lib/features/lesson/presentation');
    final files = dir
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'))
        .toList();
    expect(files, isNotEmpty);
    // Literal con letras, sin interpolación (`$`): copy suelto.
    final textSingle = RegExp(r"Text\(\s*'[^'$]*[A-Za-zÁÉÍÓÚÜÑáéíóúüñ][^']*'");
    final textDouble = RegExp(r'Text\(\s*"[^"$]*[A-Za-zÁÉÍÓÚÜÑáéíóúüñ][^"]*"');
    final tooltipSingle = RegExp(r"tooltip:\s*'[^'$]*[A-Za-zÁÉÍÓÚÜÑáéíóúüñ]");
    final tooltipDouble = RegExp(r'tooltip:\s*"[^"$]*[A-Za-zÁÉÍÓÚÜÑáéíóúüñ]');
    for (final file in files) {
      var src = file.readAsStringSync();
      src = src.replaceAll(RegExp(r'//.*'), '');
      src = src.replaceAll(RegExp(r'/\*.*?\*/', dotAll: true), '');
      expect(
        textSingle.hasMatch(src) || textDouble.hasMatch(src),
        isFalse,
        reason: '${file.path}: Text con literal',
      );
      expect(
        tooltipSingle.hasMatch(src) || tooltipDouble.hasMatch(src),
        isFalse,
        reason: '${file.path}: tooltip con literal',
      );
    }
  });

  testWidgets('F1-T25: los textos del flujo son las constantes Es419', (
    tester,
  ) async {
    final driver = LessonWidgetDriver();
    addTearDown(() async => driver.bloc.close());
    await driver.start(tester, realContent);

    expect(find.text(Es419.lessonExamplesTitle), findsOneWidget);
    expect(find.text(Es419.lessonUnderstood), findsOneWidget);

    await driver.runToEnd(tester);

    expect(driver.bloc.state, isA<LessonComplete>());
    expect(find.text(Es419.victoryTitle), findsOneWidget);
    expect(find.text(Es419.victoryFinish), findsOneWidget);
  });
}
