// Pantalla de insignias (I-F2-06).
//
// Lista las 24 insignias del catálogo (`badges.dart`, port de
// `BADGES`, `src/main.js:1716-1735, 2207-2212, 2462-2465, 2532`):
// obtenidas (con fecha) y bloqueadas. En la PWA van plegadas bajo
// un `<details>` en Progreso (`src/main.js:1827-1830`); aquí son
// pantalla propia porque Flutter no tiene destino Progreso (los
// 3 destinos son Inicio / Aprender / Tutor IA + Perfil).
//
// Solo lee el [ProgressCubit] del contexto; no escribe progreso.

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tukispeak/features/progress/domain/date_utils.dart'
    show dayKeyFromMs;
import 'package:tukispeak/features/progress/domain/badges.dart';
import 'package:tukispeak/features/progress/presentation/progress_cubit.dart';
import 'package:tukispeak/l10n/es_419.dart';

/// Destino de insignias.
class BadgesPage extends StatelessWidget {
  const BadgesPage({super.key});

  /// Ruta de la pantalla de insignias.
  static Route<void> route() =>
      MaterialPageRoute<void>(builder: (_) => const BadgesPage());

  @override
  Widget build(BuildContext context) {
    final badges = context.select((ProgressCubit cubit) => cubit.state.badges);
    final earnedCount = badges.length;
    return Scaffold(
      appBar: AppBar(title: const Text(Es419.badgesTitle)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Text(
            Es419.badgesHeader(earnedCount, badgeCatalog.length),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          for (final badge in badgeCatalog)
            _BadgeRow(badge: badge, earnedAt: badges[badge.id]),
        ],
      ),
    );
  }
}

class _BadgeRow extends StatelessWidget {
  const _BadgeRow({required this.badge, required this.earnedAt});

  final BadgeDefinition badge;

  /// Timestamp (ms) de primera obtención, o `null` si bloqueada.
  final dynamic earnedAt;

  @override
  Widget build(BuildContext context) {
    final earned = earnedAt is num;
    final subtitle = earned
        ? Es419.badgeEarnedOn(dayKeyFromMs((earnedAt as num).toInt()))
        : Es419.badgeLocked;
    return Card(
      child: Opacity(
        opacity: earned ? 1 : 0.55,
        child: ListTile(
          leading: Text(badge.icon, style: const TextStyle(fontSize: 28)),
          title: Text(badge.title),
          subtitle: Text('${badge.description}\n$subtitle'),
          isThreeLine: true,
        ),
      ),
    );
  }
}
