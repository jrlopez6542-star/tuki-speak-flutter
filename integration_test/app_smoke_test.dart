// Smoke test de la app (I-09, ACCEPTANCE-001 F0-T15): abrir →
// 3 destinos → Perfil, sin crash. Sin TTS ni micrófono.
//
// `package:integration_test` es del SDK pero debe declararse en
// `dev_dependencies` (`sdk: flutter`) para que resuelva. Se ejecuta
// con `flutter test -d flutter-tester integration_test` (binding en
// vivo, async real: aquí SÍ carga el JSON real desde assets).

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tukispeak/core/config/env.dart';
import 'package:tukispeak/features/content/presentation/content_bloc.dart';
import 'package:tukispeak/features/learn/presentation/unit_card.dart';
import 'package:tukispeak/l10n/es_419.dart';
import 'package:tukispeak/main.dart' as app;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('smoke: abrir → 3 destinos → Perfil, sin crash', (tester) async {
    app.main();
    await tester.pumpAndSettle();

    // Inicio.
    expect(find.textContaining(Es419.homeTitle), findsOneWidget);

    // Aprender: el contenido real cargó (17 unidades desde JSON).
    await tester.tap(find.byIcon(Icons.school_outlined));
    await tester.pumpAndSettle();
    final context = tester.element(find.text(Es419.appTitle).first);
    final state = context.read<ContentBloc>().state;
    expect(state, isA<ContentLoaded>());
    final units = (state as ContentLoaded).content.units;
    expect(units.length, 17);
    expect(find.byType(UnitCard), findsWidgets);
    // La lista es desplazable hasta la última unidad.
    await tester.scrollUntilVisible(find.text(units.last.title), 400);
    expect(find.text(units.last.title), findsOneWidget);

    // Tutor IA: «Próximamente».
    await tester.tap(find.byIcon(Icons.smart_toy_outlined));
    await tester.pumpAndSettle();
    expect(find.text(Es419.tutorComingSoon), findsOneWidget);

    // Perfil: versión y entorno.
    await tester.tap(find.byTooltip(Es419.navProfile));
    await tester.pumpAndSettle();
    expect(find.text(Es419.appVersion), findsOneWidget);
    expect(find.text(Env.env), findsOneWidget);

    // Volver a Inicio.
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.home_outlined));
    await tester.pumpAndSettle();
    expect(find.text(Es419.homeStartLearning), findsOneWidget);
  });
}
