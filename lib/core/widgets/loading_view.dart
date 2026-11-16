import 'package:material_ui/material_ui.dart';
import 'package:tukispeak/l10n/es_419.dart';

/// Vista de carga centrada (spinner + texto opcional).
class LoadingView extends StatelessWidget {
  const LoadingView({this.message, super.key});

  final String? message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 16),
          Text(message ?? Es419.loading),
        ],
      ),
    );
  }
}
