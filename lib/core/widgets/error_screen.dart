import 'package:material_ui/material_ui.dart';
import 'package:tukispeak/core/widgets/tuki_avatar.dart';
import 'package:tukispeak/l10n/es_419.dart';

/// Pantalla de error de arranque (JSON corrupto / fallo fatal).
///
/// Nunca se arranca con contenido a medias: mensaje en es-419 y acción
/// de reintento cuando [onRetry] está presente.
class ErrorScreen extends StatelessWidget {
  const ErrorScreen({required this.message, this.onRetry, super.key});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const TukiAvatar(size: 120),
                const SizedBox(height: 16),
                Text(
                  Es419.errorTitle,
                  style: Theme.of(context).textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  message,
                  style: Theme.of(context).textTheme.bodyMedium,
                  textAlign: TextAlign.center,
                ),
                if (onRetry != null) ...[
                  const SizedBox(height: 24),
                  ElevatedButton(
                    onPressed: onRetry,
                    child: const Text(Es419.errorRetry),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
