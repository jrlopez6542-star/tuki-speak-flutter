import 'package:material_ui/material_ui.dart';
import 'package:tukispeak/core/widgets/tuki_avatar.dart';
import 'package:tukispeak/l10n/es_419.dart';

/// Tutor IA (F0): destino vacío con "Próximamente".
///
/// No finge chat ni conversación: el Tutor IA real llega en F4/F5.
class TutorPlaceholderPage extends StatelessWidget {
  const TutorPlaceholderPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const TukiAvatar(pose: TukiAvatar.poseExplains, size: 120),
            const SizedBox(height: 16),
            Text(
              Es419.tutorTitle,
              style: Theme.of(context).textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            const Text(
              Es419.tutorComingSoon,
              style: TextStyle(fontWeight: FontWeight.w800),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            const Text(Es419.tutorBody, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}
