// F0-T15 (ACCEPTANCE-001): navegación por los 3 destinos + Perfil
// sin crash; Perfil muestra versión `0.1.0+1` y `ENV`.
//
// El contenido se precarga en `setUpAll` y se inyecta con
// [FakeContentRepository]: `rootBundle` no completa dentro de
// `testWidgets` (ver `test_helpers.dart`).

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tukispeak/core/config/env.dart';
import 'package:tukispeak/features/learn/data/content_repository.dart';
import 'package:tukispeak/features/learn/presentation/unit_card.dart';
import 'package:tukispeak/l10n/es_419.dart';

import '../test_helpers.dart';

void main() {
  late CourseContent realContent;

  setUpAll(() async {
    realContent = await loadRealContent();
  });

  testWidgets('F0-T15: 3 destinos + Perfil sin crash', (tester) async {
    setTallSurface(tester);
    await pumpApp(tester, repository: FakeContentRepository(realContent));
    await tester.pumpAndSettle();

    // Inicio: saludo de Tuki + botón a Aprender.
    expect(find.textContaining(Es419.homeTitle), findsOneWidget);
    expect(find.text(Es419.homeStartLearning), findsOneWidget);

    // Aprender: 17 tarjetas de unidad.
    await tester.tap(find.byIcon(Icons.school_outlined));
    await tester.pumpAndSettle();
    expect(find.byType(UnitCard), findsNWidgets(17));

    // Tutor IA: destino vacío «Próximamente», sin chat falso.
    await tester.tap(find.byIcon(Icons.smart_toy_outlined));
    await tester.pumpAndSettle();
    expect(find.text(Es419.tutorBody), findsOneWidget);
    expect(find.text(Es419.tutorComingSoon), findsOneWidget);

    // Perfil: versión y entorno visibles.
    await tester.tap(find.byTooltip(Es419.navProfile));
    await tester.pumpAndSettle();
    expect(find.text(Es419.profileTitle), findsOneWidget);
    expect(find.text(Es419.appVersion), findsOneWidget);
    expect(find.text(Env.env), findsOneWidget);
    expect(find.text(Es419.applicationId), findsOneWidget);

    // Volver a Inicio sin crash.
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.home_outlined));
    await tester.pumpAndSettle();
    expect(find.text(Es419.homeStartLearning), findsOneWidget);
  });

  testWidgets('Inicio: «Empezar a aprender» lleva a Aprender', (tester) async {
    setTallSurface(tester);
    await pumpApp(tester, repository: FakeContentRepository(realContent));
    await tester.pumpAndSettle();

    await tester.tap(find.text(Es419.homeStartLearning));
    await tester.pumpAndSettle();
    expect(find.byType(UnitCard), findsNWidgets(17));
  });
}
