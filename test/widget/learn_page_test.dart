// F0-T16, F0-T17, F0-T18 (ACCEPTANCE-001): Aprender lista las 17
// unidades (en F1 u0 es jugable: su meta pierde «· Próximamente»,
// INC-04), estado loading con repositorio lento y estado error con
// repositorio que falla (mocktail).
//
// El contenido real se precarga en `setUpAll` y se inyecta con
// [FakeContentRepository]: `rootBundle` no completa dentro de
// `testWidgets` (ver `test_helpers.dart`).

import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:tukispeak/features/learn/data/content_repository.dart';
import 'package:tukispeak/features/learn/presentation/unit_card.dart';
import 'package:tukispeak/l10n/es_419.dart';

import '../test_helpers.dart';

class MockContentRepository extends Mock implements ContentRepository {}

void main() {
  late CourseContent realContent;

  setUpAll(() async {
    realContent = await loadRealContent();
  });

  testWidgets('F0-T16: Aprender lista 17 tarjetas; solo u0 sin '
      '«Próximamente»', (tester) async {
    setTallSurface(tester);
    await pumpApp(tester, repository: FakeContentRepository(realContent));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.school_outlined));
    await tester.pumpAndSettle();

    expect(find.byType(UnitCard), findsNWidgets(17));
    expect(find.text(realContent.units.first.title), findsOneWidget);
    expect(find.text(realContent.units.last.title), findsOneWidget);
    // Ningún botón de inicio de lección en Aprender (la apertura es
    // por fila de lección, no por tarjeta).
    expect(find.byType(ElevatedButton), findsNothing);
    // INC-04 (F1): u0 contiene `novice-greetings` (jugable), así que
    // su meta es solo «3 lecciones», sin «· Próximamente». Las otras
    // 16 unidades conservan el sufijo. El conteo de tarjetas (17)
    // no cambia.
    expect(find.textContaining(Es419.learnComingSoon), findsNWidgets(16));
  });

  testWidgets('F0-T16: tocar una unidad la selecciona y muestra su guía', (
    tester,
  ) async {
    setTallSurface(tester);
    await pumpApp(tester, repository: FakeContentRepository(realContent));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.school_outlined));
    await tester.pumpAndSettle();

    await tester.tap(find.text(realContent.units.first.title));
    await tester.pump();
    expect(find.text(realContent.units.first.guide.t), findsOneWidget);

    // Tocar de nuevo la deselecciona.
    await tester.tap(find.text(realContent.units.first.title));
    await tester.pump();
    expect(find.text(realContent.units.first.guide.t), findsNothing);
  });

  testWidgets('F0-T17: carga lenta muestra indicador, no pantalla en blanco', (
    tester,
  ) async {
    setTallSurface(tester);
    final repository = MockContentRepository();
    final completer = Completer<CourseContent>();
    when(() => repository.load()).thenAnswer((_) => completer.future);

    await pumpApp(tester, repository: repository);
    await tester.tap(find.byIcon(Icons.school_outlined));
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    completer.complete(realContent);
    await tester.pumpAndSettle();
    expect(find.byType(UnitCard), findsNWidgets(17));
  });

  testWidgets('F0-T18: repo que falla muestra error con reintento', (
    tester,
  ) async {
    setTallSurface(tester);
    final repository = MockContentRepository();
    var calls = 0;
    when(() => repository.load()).thenAnswer((_) async {
      calls++;
      if (calls == 1) throw const SocketException('sin red');
      return realContent;
    });

    await pumpApp(tester, repository: repository);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.school_outlined));
    await tester.pumpAndSettle();

    // Pantalla de error (sin crash) con acción de reintento.
    expect(find.text(Es419.errorTitle), findsOneWidget);
    expect(find.text(Es419.errorRetry), findsOneWidget);
    expect(find.byType(UnitCard), findsNothing);

    await tester.tap(find.text(Es419.errorRetry));
    await tester.pumpAndSettle();
    expect(find.byType(UnitCard), findsNWidgets(17));
    expect(calls, 2);
  });
}
