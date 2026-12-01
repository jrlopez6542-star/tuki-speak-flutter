// F2-T44 (widget): pantalla de insignias.
//
// Verifica: conteo obtenido/total, insignia obtenida con fecha,
// insignia bloqueada, y que las 24 del catálogo se listan.

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tukispeak/features/progress/domain/date_utils.dart';
import 'package:tukispeak/features/progress/domain/badges.dart';
import 'package:tukispeak/features/progress/domain/user_progress.dart';
import 'package:tukispeak/features/progress/presentation/badges_page.dart';
import 'package:tukispeak/features/progress/presentation/progress_cubit.dart';
import 'package:tukispeak/l10n/es_419.dart';

Future<void> pumpBadges(WidgetTester tester, ProgressCubit progress) async {
  // Viewport alto: las 24 filas quedan visibles sin desplazar.
  tester.view.physicalSize = const Size(800, 4000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
  await tester.pumpWidget(
    BlocProvider<ProgressCubit>.value(
      value: progress,
      child: const MaterialApp(home: BadgesPage()),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('muestra conteo, obtenidas con fecha y bloqueadas', (
    tester,
  ) async {
    const earnedAt = 1795176000000;
    final progress = ProgressCubit(
      initial: UserProgress(badges: <String, dynamic>{'first': earnedAt}),
    );
    await pumpBadges(tester, progress);

    expect(
      find.text(Es419.badgesHeader(1, badgeCatalog.length)),
      findsOneWidget,
    );
    expect(find.text('Primer paso'), findsOneWidget);
    expect(
      find.textContaining(Es419.badgeEarnedOn(dayKeyFromMs(earnedAt))),
      findsOneWidget,
    );
    expect(find.text('Unidad completa'), findsOneWidget);
    expect(find.textContaining(Es419.badgeLocked), findsWidgets);
  });

  testWidgets('lista las 24 insignias del catálogo', (tester) async {
    final progress = ProgressCubit(initial: const UserProgress());
    await pumpBadges(tester, progress);
    for (final badge in badgeCatalog) {
      expect(find.text(badge.title), findsOneWidget);
    }
    expect(find.text(Es419.badgesHeader(0, 24)), findsOneWidget);
  });

  testWidgets('ruta: BadgesPage.route() abre la pantalla', (tester) async {
    final progress = ProgressCubit(initial: const UserProgress());
    await tester.pumpWidget(
      BlocProvider<ProgressCubit>.value(
        value: progress,
        child: MaterialApp(
          home: Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () =>
                    Navigator.of(tester.element(find.byType(ElevatedButton)))
                        .push(BadgesPage.route()),
                child: const Text('Abrir'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    expect(find.text(Es419.badgesTitle), findsWidgets);
    expect(find.text('Primer paso'), findsOneWidget);
  });
}
