// Aviso de migración F2 (I-F2-07, PLAN-001 §B.5).
//
// Se muestra una sola vez al arrancar, solo si la migración de
// `shared_preferences` a `sqflite` no se completó (cuarentena, versión
// más nueva o fallo). El progreso queda solo en memoria y no se escribe
// nada hasta que el usuario decida:
// - «Intentar reparar»: re-ejecuta la migración; si completa, levanta
//   el bloqueo de escrituras y recarga el progreso desde el almacén.
// - «Ver respaldo»: muestra la información del respaldo guardado
//   (`tuki_flutter.v1.backup-f2`); el original nunca se borra.
// - «Entendido»: cierra el aviso; el progreso sigue solo en memoria.

import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tukispeak/core/storage/migrate_prefs_to_sqflite.dart';
import 'package:tukispeak/features/progress/presentation/progress_cubit.dart';
import 'package:tukispeak/l10n/es_419.dart';

/// Envuelve el contenido de la app y avisa si la migración F2 no
/// se completó. Sin [result] (o con un resultado sin atención
/// pendiente) solo renderiza [child].
class MigrationNotice extends StatefulWidget {
  const MigrationNotice({
    super.key,
    required this.child,
    this.result,
    this.onRetryMigration,
    this.backupInfo,
  });

  final Widget child;

  /// Resultado de la migración ejecutada en `main.dart`.
  final MigrationResult? result;

  /// Re-ejecuta la migración (acción «Intentar reparar»).
  final Future<MigrationResult> Function()? onRetryMigration;

  /// Texto del respaldo para «Ver respaldo», o `null` si no hay.
  final String? backupInfo;

  @override
  State<MigrationNotice> createState() => _MigrationNoticeState();
}

class _MigrationNoticeState extends State<MigrationNotice> {
  late MigrationResult? _current = widget.result;
  bool _shown = false;

  static bool _needsAttention(MigrationResult result) =>
      result.outcome == MigrationOutcome.quarantined ||
      result.outcome == MigrationOutcome.notMigratedNewerVersion ||
      result.outcome == MigrationOutcome.failed;

  bool get _canRetry =>
      _current?.outcome == MigrationOutcome.quarantined ||
      _current?.outcome == MigrationOutcome.failed;

  @override
  void initState() {
    super.initState();
    final current = _current;
    if (current != null && _needsAttention(current)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _show());
    }
  }

  Future<void> _show() async {
    final current = _current;
    if (_shown || !mounted || current == null) return;
    _shown = true;
    final retried = await showDialog<MigrationResult>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text(Es419.migrationNoticeTitle),
        content: Text(current.message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text(Es419.migrationDismiss),
          ),
          TextButton(
            onPressed: () => _showBackup(dialogContext),
            child: const Text(Es419.migrationViewBackup),
          ),
          if (_canRetry)
            TextButton(
              onPressed: () async {
                final retry = widget.onRetryMigration;
                if (retry == null) {
                  Navigator.of(dialogContext).pop();
                  return;
                }
                final outcome = await retry();
                if (dialogContext.mounted) {
                  Navigator.of(dialogContext).pop(outcome);
                }
              },
              child: const Text(Es419.migrationRetry),
            ),
        ],
      ),
    );
    if (!mounted) return;
    if (retried == null) return;
    setState(() => _current = retried);
    if (retried.outcome == MigrationOutcome.migrated ||
        retried.outcome == MigrationOutcome.alreadyDone) {
      // Migración completada en el reintento: levantar el bloqueo y
      // recargar el progreso desde el almacén estructurado.
      final cubit = context.read<ProgressCubit>();
      cubit.resumeWrites();
      unawaited(cubit.load());
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text(Es419.migrationRestored)));
      }
    } else {
      // El reintento falló igual: volver a avisar con el nuevo mensaje.
      _shown = false;
      unawaited(_show());
    }
  }

  Future<void> _showBackup(BuildContext dialogContext) async {
    await showDialog<void>(
      context: dialogContext,
      builder: (backupContext) => AlertDialog(
        title: const Text(Es419.migrationBackupTitle),
        content: Text(widget.backupInfo ?? Es419.migrationBackupMissing),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(backupContext).pop(),
            child: const Text(Es419.migrationDismiss),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
