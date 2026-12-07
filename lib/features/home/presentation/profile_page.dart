import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:tukispeak/core/config/env.dart';
import 'package:tukispeak/core/widgets/tuki_avatar.dart';
import 'package:tukispeak/features/account/presentation/account_page.dart';
import 'package:tukispeak/features/account/presentation/auth_cubit.dart';
import 'package:tukispeak/features/progress/domain/badges.dart';
import 'package:tukispeak/features/progress/presentation/badges_page.dart';
import 'package:tukispeak/features/progress/presentation/progress_cubit.dart';
import 'package:tukispeak/l10n/es_419.dart';

/// Perfil (F0): versión, entorno e ID de aplicación.
///
/// La sección Cuenta (F2-3) muestra el estado real de la sesión y abre
/// la pantalla Cuenta ([AccountPage], única pantalla de cuenta: no se
/// duplica). En F2 (I-F2-06) se añade la entrada a las insignias
/// (F2-T44: insignias visibles en Perfil además de en Inicio).
class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context) {
    final badgesCount = context.select(
      (ProgressCubit cubit) => cubit.state.badges.length,
    );
    return Scaffold(
      appBar: AppBar(title: const Text(Es419.profileTitle)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          const Center(child: TukiAvatar(size: 96)),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  _InfoRow(
                    label: Es419.profileVersionLabel,
                    value: Es419.appVersion,
                  ),
                  const Divider(),
                  _InfoRow(label: Es419.profileEnvLabel, value: Env.env),
                  const Divider(),
                  _InfoRow(
                    label: Es419.profileAppIdLabel,
                    value: Es419.applicationId,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    Es419.badgesHeader(badgesCount, badgeCatalog.length),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: () =>
                        Navigator.of(context).push(BadgesPage.route()),
                    child: const Text(Es419.badgesTitle),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    Es419.profileAccountTitle,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  BlocBuilder<AuthCubit, AuthState>(
                    builder: (context, state) {
                      final user = state is AuthAuthenticated
                          ? state.user
                          : state is AuthError
                          ? state.user
                          : null;
                      return Text(user?.email ?? Es419.accountNoSession);
                    },
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: () =>
                        Navigator.of(context).push(AccountPage.route()),
                    child: const Text(Es419.accountOpen),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodyMedium),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w800)),
      ],
    );
  }
}
