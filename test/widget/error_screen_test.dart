// Tests de `ErrorScreen` (I-05/I-09): título, mensaje y botón de
// reintento solo cuando hay acción.

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tukispeak/core/widgets/error_screen.dart';
import 'package:tukispeak/l10n/es_419.dart';

void main() {
  testWidgets('muestra título y mensaje', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: ErrorScreen(message: 'Algo falló en la prueba')),
    );

    expect(find.text(Es419.errorTitle), findsOneWidget);
    expect(find.text('Algo falló en la prueba'), findsOneWidget);
    expect(find.text(Es419.errorRetry), findsNothing);
  });

  testWidgets('con onRetry: botón que ejecuta la acción', (tester) async {
    var retried = false;
    await tester.pumpWidget(
      MaterialApp(
        home: ErrorScreen(
          message: 'Algo falló en la prueba',
          onRetry: () => retried = true,
        ),
      ),
    );

    await tester.tap(find.text(Es419.errorRetry));
    expect(retried, isTrue);
  });
}
