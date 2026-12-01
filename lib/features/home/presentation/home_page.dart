import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:tukispeak/core/widgets/tuki_avatar.dart';
import 'package:tukispeak/features/home/presentation/home_cubit.dart';
import 'package:tukispeak/features/progress/domain/date_utils.dart'
    show dayKeyFromMs;
import 'package:tukispeak/features/progress/domain/badges.dart';
import 'package:tukispeak/features/progress/domain/srs_stats.dart';
import 'package:tukispeak/features/progress/domain/streak.dart';
import 'package:tukispeak/features/progress/domain/user_progress.dart';
import 'package:tukispeak/features/progress/presentation/badges_page.dart';
import 'package:tukispeak/features/progress/presentation/progress_cubit.dart';
import 'package:tukispeak/features/progress/presentation/review_page.dart';
import 'package:tukispeak/l10n/es_419.dart';

/// Inicio: saludo de Tuki + resumen simple del progreso.
///
/// En F0 el resumen es estático (sin progreso persistido todavía);
/// la navegación a Aprender la resuelve el shell con [onStartLearning].
///
/// En F2 (I-F2-06) se añade la tarjeta de gamificación visible
/// (racha, meta diaria, cofre, retos, repaso e insignias) como UN
/// solo bloque: Inicio queda en 4 bloques (saludo, resumen,
/// gamificación, empezar), dentro del techo de 10 (PLAN-001 §A.1,
/// informe de densidad). El cofre y los retos viven en Aprender en
/// la PWA (`src/ui.js:4427`, `src/main.js:2820`); aquí van en Inicio
/// porque Flutter no tiene destino Progreso y Aprender muestra el
/// camino de lecciones — la tarjeta no añade pestañas ni destinos.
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
        const _GamificationCard(),
        const SizedBox(height: 16),
        ElevatedButton(
          onPressed: onStartLearning,
          child: const Text(Es419.homeStartLearning),
        ),
      ],
    );
  }
}

/// Tarjeta de gamificación visible (I-F2-06): racha + protectores,
/// meta diaria, cofre diario, retos diarios, entrada al repaso y
/// entrada a las insignias.
///
/// Lee el [ProgressCubit] del contexto (provisto en `main.dart` por
/// encima del shell). Los botones reclaman/canjean vía el Cubit
/// (una sola escritura por acción, con `checkBadges` encima).
class _GamificationCard extends StatelessWidget {
  const _GamificationCard();

  @override
  Widget build(BuildContext context) {
    final progress = context.select((ProgressCubit cubit) => cubit.state);
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final goal = dailyGoalOf(progress);
    final today = dayRecord(progress, dayKeyFromMs(nowMs));
    final todayXp = _asInt(today['xp']);
    final stats = srsStats(progress.deck, nowMs);
    final chestClaimed = progress.chests['dailyClaimed'] == dayKeyFromMs(nowMs);
    final chestReady = canClaimDailyChest(progress, nowMs: nowMs);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              Es419.gamificationTitle,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(Es419.streakDays(currentStreak(progress, nowMs: nowMs))),
            Text(Es419.bestStreak(progress.bestStreak)),
            Text(Es419.freezesCount(progress.freezes)),
            const SizedBox(height: 4),
            const Text(Es419.redeemFreezeHint),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: canRedeemFreeze(progress)
                  ? () => context.read<ProgressCubit>().redeemFreeze()
                  : null,
              child: const Text(Es419.redeemFreeze),
            ),
            const Divider(height: 24),
            Text(Es419.todayXp(todayXp, goal)),
            const SizedBox(height: 4),
            LinearProgressIndicator(
              value: goal <= 0 ? 0 : math.min(1.0, todayXp / goal),
            ),
            const Divider(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(Es419.chestTitle),
                      Text(
                        chestClaimed
                            ? Es419.chestClaimed
                            : chestReady
                            ? Es419.chestReward
                            : Es419.chestLocked,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: chestReady
                      ? () => context.read<ProgressCubit>().claimDailyChest()
                      : null,
                  child: Text(
                    chestClaimed ? Es419.chestClaimed : Es419.chestClaim,
                  ),
                ),
              ],
            ),
            const Divider(height: 24),
            const Text(Es419.questsTitle),
            const SizedBox(height: 8),
            _QuestRow(progress: progress, questId: 'q1', nowMs: nowMs),
            _QuestRow(progress: progress, questId: 'q2', nowMs: nowMs),
            _QuestRow(progress: progress, questId: 'q3', nowMs: nowMs),
            const Divider(height: 24),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () =>
                        Navigator.of(context).push(ReviewPage.route()),
                    child: Text(
                      stats.due > 0
                          ? '${Es419.reviewEntry} · '
                                '${Es419.reviewDue(stats.due)}'
                          : '${Es419.reviewEntry} · ${Es419.reviewNoDue}',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () =>
                        Navigator.of(context).push(BadgesPage.route()),
                    child: Text(
                      '${Es419.badgesTitle} '
                      '(${Es419.badgesCount(progress.badges.length, badgeCatalog.length)})',
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

int _asInt(dynamic value, [int fallback = 0]) {
  return (value as num?)?.toInt() ?? fallback;
}

/// Una fila de reto diario (I-F2-06): título, recompensa, barra de
/// progreso y botón Reclamar (habilitado solo si está cumplido y no
/// reclamado, `src/ui.js:4453-4478`).
class _QuestRow extends StatelessWidget {
  const _QuestRow({
    required this.progress,
    required this.questId,
    required this.nowMs,
  });

  final UserProgress progress;
  final String questId;
  final int nowMs;

  @override
  Widget build(BuildContext context) {
    final today = dayRecord(progress, dayKeyFromMs(nowMs));
    final goal = dailyGoalOf(progress);
    final (String title, String reward, double fraction) = switch (questId) {
      'q1' => (
        Es419.questQ1,
        Es419.questRewardQ1,
        math.min(1.0, _asInt(today['n']) / 3.0),
      ),
      'q2' => (
        Es419.questQ2,
        Es419.questRewardQ2,
        goal <= 0 ? 0.0 : math.min(1.0, _asInt(today['xp']) / goal),
      ),
      'q3' => (
        Es419.questQ3,
        Es419.questRewardQ3,
        math.min(1.0, _asInt(today['sec']) / 60.0),
      ),
      _ => ('', '', 0.0),
    };
    final done = isQuestComplete(progress, questId, nowMs: nowMs);
    final claimed = isQuestClaimed(progress, questId, nowMs: nowMs);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(child: Text(title)),
                    Text(reward),
                  ],
                ),
                const SizedBox(height: 4),
                LinearProgressIndicator(value: fraction),
              ],
            ),
          ),
          const SizedBox(width: 8),
          ElevatedButton(
            onPressed: done && !claimed
                ? () => context.read<ProgressCubit>().claimQuest(questId)
                : null,
            child: Text(claimed ? Es419.questClaimed : Es419.questClaim),
          ),
        ],
      ),
    );
  }
}
