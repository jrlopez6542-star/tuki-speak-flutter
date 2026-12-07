import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:tukispeak/app/migration_notice.dart';
import 'package:tukispeak/app/router.dart';
import 'package:tukispeak/core/storage/migrate_prefs_to_sqflite.dart';
import 'package:tukispeak/core/theme/tuki_theme.dart';
import 'package:tukispeak/l10n/es_419.dart';

/// Raíz de UI: MaterialApp + tema Liquid Glass + shell con navegación.
///
/// [migrationResult] es el resultado de la migración F2 ejecutada en
/// `main.dart` (I-F2-07): si la migración no se completó, [MigrationNotice]
/// avisa al arrancar y el progreso queda solo en memoria hasta que el
/// usuario decida. Sin él (tests, arranque sin migración) no hay aviso.
class App extends StatelessWidget {
  const App({
    super.key,
    this.migrationResult,
    this.onRetryMigration,
    this.backupInfo,
  });

  final MigrationResult? migrationResult;

  /// Re-ejecuta la migración (acción «Intentar reparar» del aviso).
  final Future<MigrationResult> Function()? onRetryMigration;

  /// Texto del respaldo para «Ver respaldo», o `null` si no hay.
  final String? backupInfo;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: Es419.appTitle,
      theme: TukiTheme.light,
      home: MigrationNotice(
        result: migrationResult,
        onRetryMigration: onRetryMigration,
        backupInfo: backupInfo,
        child: const AppShell(),
      ),
      debugShowCheckedModeBanner: false,
    );
  }
}
