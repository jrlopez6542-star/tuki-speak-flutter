// Aprender: lista las 17 unidades desde JSON (PLAN-001 §A.1, F0-4).
//
// Lee el estado de [ContentBloc]: carga → [LoadingView], error →
// [ErrorScreen] con reintento si el fallo lo permite, cargado → lista
// de [UnitCard]. NINGUNA unidad es jugable en F0: no hay botón de
// inicio de lección (eso es F1: u0 + novice-greetings).

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tukispeak/core/widgets/error_screen.dart';
import 'package:tukispeak/core/widgets/loading_view.dart';
import 'package:tukispeak/features/content/presentation/content_bloc.dart';
import 'package:tukispeak/features/learn/domain/unit.dart';
import 'package:tukispeak/features/learn/presentation/learn_cubit.dart';
import 'package:tukispeak/features/learn/presentation/unit_card.dart';
import 'package:tukispeak/l10n/es_419.dart';

/// Destino Aprender.
class LearnPage extends StatelessWidget {
  const LearnPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ContentBloc, ContentState>(
      builder: (context, state) {
        return switch (state) {
          ContentInitial() || ContentLoading() => const LoadingView(),
          ContentError(:final failure) => ErrorScreen(
            message: failure.messageEs,
            onRetry: failure.retryable
                ? () =>
                      context.read<ContentBloc>().add(const ContentRequested())
                : null,
          ),
          ContentLoaded(:final content) => _UnitList(units: content.units),
        };
      },
    );
  }
}

class _UnitList extends StatelessWidget {
  const _UnitList({required this.units});

  final List<Unit> units;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<LearnCubit, LearnState>(
      builder: (context, learnState) {
        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
          itemCount: units.length + 1,
          itemBuilder: (context, index) {
            if (index == 0) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      Es419.learnTitle,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 4),
                    const Text(Es419.learnSubtitle),
                  ],
                ),
              );
            }
            final unit = units[index - 1];
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: UnitCard(
                unit: unit,
                selected: learnState.isSelected(unit.id),
                onTap: () => context.read<LearnCubit>().selectUnit(unit.id),
              ),
            );
          },
        );
      },
    );
  }
}
