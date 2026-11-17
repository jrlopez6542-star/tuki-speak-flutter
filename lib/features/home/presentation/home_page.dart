import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:tukispeak/core/widgets/tuki_avatar.dart';
import 'package:tukispeak/features/home/presentation/home_cubit.dart';
import 'package:tukispeak/l10n/es_419.dart';

/// Inicio: saludo de Tuki + resumen simple del progreso.
///
/// En F0 el resumen es estático (sin progreso persistido todavía);
/// la navegación a Aprender la resuelve el shell con [onStartLearning].
class HomePage extends StatelessWidget {
  const HomePage({this.onStartLearning, super.key});

  final VoidCallback? onStartLearning;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => HomeCubit(),
      child: _HomeView(onStartLearning: onStartLearning),
    );
  }
}

class _HomeView extends StatelessWidget {
  const _HomeView({this.onStartLearning});

  final VoidCallback? onStartLearning;

  @override
  Widget build(BuildContext context) {
    final String greeting = context.select(
      (HomeCubit cubit) => cubit.state.greeting,
    );
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const TukiAvatar(pose: TukiAvatar.poseWaves, size: 88),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$greeting. ${Es419.homeTitle}',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 4),
                  const Text(Es419.homeSubtitle),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  Es419.homeSummaryTitle,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                const Text(Es419.homeSummaryEmpty),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        ElevatedButton(
          onPressed: onStartLearning,
          child: const Text(Es419.homeStartLearning),
        ),
      ],
    );
  }
}
