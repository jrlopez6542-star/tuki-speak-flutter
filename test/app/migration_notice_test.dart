// Tests del aviso de migración F2 (I-F2-07, PLAN-001 §B.5).
//
// El aviso solo aparece al arrancar cuando la migración no se completó
// (cuarentena, versión más nueva o fallo). El progreso queda solo en
// memoria hasta que el usuario decida: «Intentar reparar» re-ejecuta
// la migración, «Ver respaldo» muestra el respaldo guardado.

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tukispeak/app/migration_notice.dart';
import 'package:tukispeak/core/storage/migrate_prefs_to_sqflite.dart';
import 'package:tukispeak/features/progress/presentation/progress_cubit.dart';
import 'package:tukispeak/l10n/es_419.dart';

const _quarantined = MigrationResult(
  outcome: MigrationOutcome.quarantined,
  message: 'El progreso guardado no se pudo leer.',
  quarantined: true,
);

const _migrated = MigrationResult(
  outcome: MigrationOutcome.migrated,
  message: 'Migración completada.',
);

Future<void> _pumpNotice(
  WidgetTester tester, {
  required MigrationResult? result,
  Future<MigrationResult> Function()? onRetry,
  String? backupInfo,
  ProgressCubit? cubit,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: BlocProvider<ProgressCubit>.value(
        value: cubit ?? ProgressCubit(writesSuspended: true),
        child: MigrationNotice(
          result: result,
          onRetryMigration: onRetry,
          backupInfo: backupInfo,
          child: const Scaffold(body: Text('contenido')),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

void main() {
  group('MigrationNotice', () {
    testWidgets('cuarentena: muestra el aviso con mensaje y acciones', (
      tester,
    ) async {
      await _pumpNotice(tester, result: _quarantined);
      expect(find.text(Es419.migrationNoticeTitle), findsOneWidget);
      expect(
        find.text('El progreso guardado no se pudo leer.'),
        findsOneWidget,
      );
      expect(find.text(Es419.migrationRetry), findsOneWidget);
      expect(find.text(Es419.migrationViewBackup), findsOneWidget);
      expect(find.text(Es419.migrationDismiss), findsOneWidget);
    });

    testWidgets('«Ver respaldo» muestra la información del respaldo', (
      tester,
    ) async {
      await _pumpNotice(
        tester,
        result: _quarantined,
        backupInfo: 'Respaldo del 2026-11-25 (120 caracteres).',
      );
      await tester.tap(find.text(Es419.migrationViewBackup));
      await tester.pumpAndSettle();
      expect(find.text(Es419.migrationBackupTitle), findsOneWidget);
      expect(
        find.text('Respaldo del 2026-11-25 (120 caracteres).'),
        findsOneWidget,
      );
    });

    testWidgets('«Intentar reparar» con éxito levanta el bloqueo y '
        'avisa con SnackBar', (tester) async {
      final cubit = ProgressCubit(writesSuspended: true);
      await _pumpNotice(
        tester,
        result: _quarantined,
        onRetry: () async => _migrated,
        cubit: cubit,
      );
      await tester.tap(find.text(Es419.migrationRetry));
      await tester.pumpAndSettle();
      expect(cubit.writesSuspended, isFalse);
      expect(find.text(Es419.migrationNoticeTitle), findsNothing);
      expect(find.text(Es419.migrationRestored), findsOneWidget);
    });

    testWidgets('migración completada: no muestra ningún aviso', (
      tester,
    ) async {
      await _pumpNotice(tester, result: _migrated);
      expect(find.text(Es419.migrationNoticeTitle), findsNothing);
      expect(find.text('contenido'), findsOneWidget);
    });

    testWidgets('sin resultado: no muestra ningún aviso', (tester) async {
      await _pumpNotice(tester, result: null);
      expect(find.text(Es419.migrationNoticeTitle), findsNothing);
      expect(find.text('contenido'), findsOneWidget);
    });
  });
}
