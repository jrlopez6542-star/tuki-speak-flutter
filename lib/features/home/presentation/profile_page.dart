import 'package:material_ui/material_ui.dart';
import 'package:tukispeak/core/config/env.dart';
import 'package:tukispeak/core/widgets/tuki_avatar.dart';
import 'package:tukispeak/l10n/es_419.dart';

/// Perfil (F0): versión, entorno e ID de aplicación.
///
/// Sin cuenta real todavía: el inicio de sesión es "Próximamente"
/// (llega en F2 con Firebase/Auth).
class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context) {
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
                    Es419.profileAccountTitle,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  const Text(Es419.profileLoginComingSoon),
                  const SizedBox(height: 4),
                  const Text(Es419.profileLoginBody),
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
