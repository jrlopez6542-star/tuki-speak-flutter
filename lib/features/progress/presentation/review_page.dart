// Pantalla de repaso SRS (I-F2-05).
//
// Muestra la tarjeta actual (inglés en grande, español, tipo) y los
// 4 botones de calidad q = 1 'Otra vez', 3 'Difícil', 4 'Bien',
// 5 'Fácil' (`src/main.js:1653`, tuki-speak, main 6c96a03c), cada uno
// con su etiqueta de intervalo (`sm2IntervalLabel`, port de
// `sm2Preview` + `intervalLabel`, `src/state.js:89-90`) visible ANTES
// de pulsar. `q < 3` reencola la tarjeta al final y `reviewed++`
// (`main.js:1654`); al vaciarse la cola, resumen con +5 XP
// (`main.js:1634`). Mazo vacío → estado «sin tarjetas vencidas»
// (nunca pantalla en blanco).
//
// La sesión la conduce [ReviewCubit], creado aquí desde el
// [ProgressCubit] del contexto. Esta página no escribe progreso
// directamente: todo pasa por `ReviewCubit.answer()` → `update()`.

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart' hide Feedback;
import 'package:tukispeak/features/progress/domain/sm2.dart';
import 'package:tukispeak/features/progress/presentation/progress_cubit.dart';
import 'package:tukispeak/features/progress/presentation/review_cubit.dart';
import 'package:tukispeak/l10n/es_419.dart';

/// Destino de repaso SRS.
class ReviewPage extends StatelessWidget {
  const ReviewPage({super.key});

  /// Ruta de la pantalla de repaso.
  static Route<void> route() =>
      MaterialPageRoute<void>(builder: (_) => const ReviewPage());

  @override
  Widget build(BuildContext context) {
    return BlocProvider<ReviewCubit>(
      create: (context) =>
          ReviewCubit(progressCubit: context.read<ProgressCubit>()),
      child: const _ReviewView(),
    );
  }
}

class _ReviewView extends StatelessWidget {
  const _ReviewView();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text(Es419.reviewTitle)),
      body: BlocBuilder<ReviewCubit, ReviewState>(
        builder: (context, state) {
          return switch (state.status) {
            ReviewStatus.empty => _EmptyReview(
              onClose: () => Navigator.of(context).pop(),
            ),
            ReviewStatus.finished => _FinishedReview(
              answered: state.answered,
              onClose: () => Navigator.of(context).pop(),
            ),
            ReviewStatus.active => _ActiveReview(state: state),
          };
        },
      ),
    );
  }
}

/// Mazo vacío: nunca pantalla en blanco.
class _EmptyReview extends StatelessWidget {
  const _EmptyReview({required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(Es419.reviewEmptyTitle, style: TextStyle(fontSize: 20)),
            const SizedBox(height: 8),
            const Text(Es419.reviewEmptyBody, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: onClose,
              child: const Text(Es419.reviewEmptyClose),
            ),
          ],
        ),
      ),
    );
  }
}

/// Fin de sesión: resumen con +5 XP (`main.js:1634`).
class _FinishedReview extends StatelessWidget {
  const _FinishedReview({required this.answered, required this.onClose});

  final int answered;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(Es419.reviewDoneTitle, style: TextStyle(fontSize: 20)),
            const SizedBox(height: 8),
            Text(Es419.reviewDoneBody(answered), textAlign: TextAlign.center),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: onClose,
              child: const Text(Es419.reviewDoneContinue),
            ),
          ],
        ),
      ),
    );
  }
}

/// Tarjeta actual + botones de calidad.
class _ActiveReview extends StatelessWidget {
  const _ActiveReview({required this.state});

  final ReviewState state;

  @override
  Widget build(BuildContext context) {
    final current = state.current;
    if (current == null) return const SizedBox.shrink();
    final card = current.card;
    final en = card.extra['en']?.toString() ?? '';
    final es = card.extra['es']?.toString() ?? '';
    final kind = card.extra['kind']?.toString() ?? '';
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            Es419.reviewRemaining(state.remaining),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            kind == 'frase' ? Es419.reviewPhraseLabel : Es419.reviewWordLabel,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          const Text(Es419.reviewWhatDoesItMean, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          Text(
            en,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 32),
          ),
          const SizedBox(height: 16),
          Text(es, textAlign: TextAlign.center),
          const SizedBox(height: 8),
          Text(
            Es419.reviewAnswered(state.answered),
            textAlign: TextAlign.center,
          ),
          const Spacer(),
          _RateButtons(card: card),
        ],
      ),
    );
  }
}

/// Los 4 botones q con su etiqueta de intervalo visible antes de
/// pulsar (`src/main.js:1653` + `intervalLabel`, `src/state.js:89-90`).
class _RateButtons extends StatelessWidget {
  const _RateButtons({required this.card});

  final SrsCard card;

  @override
  Widget build(BuildContext context) {
    const buttons = <(int, String)>[
      (1, Es419.reviewAgain),
      (3, Es419.reviewHard),
      (4, Es419.reviewGood),
      (5, Es419.reviewEasy),
    ];
    return Row(
      children: [
        for (final (quality, label) in buttons)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: ElevatedButton(
                key: Key('review-rate-$quality'),
                onPressed: () => context.read<ReviewCubit>().answer(quality),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(label),
                    Text(
                      sm2IntervalLabel(card, quality),
                      style: const TextStyle(fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
