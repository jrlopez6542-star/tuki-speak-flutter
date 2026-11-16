import 'package:material_ui/material_ui.dart';

/// Tuki, el tucán, desde `assets/tuki/`.
///
/// [pose] es el nombre del archivo (p. ej. `tuki-neutral.webp`,
/// `tuki-waves.webp`, `tuki-celebrates.webp`). Por defecto, neutral.
class TukiAvatar extends StatelessWidget {
  const TukiAvatar({this.pose = poseNeutral, this.size = 96, super.key});

  static const String poseNeutral = 'tuki-neutral.webp';
  static const String poseWaves = 'tuki-waves.webp';
  static const String poseCelebrates = 'tuki-celebrates.webp';
  static const String poseExplains = 'tuki-explains.webp';
  static const String poseFriendly = 'tuki-friendly.webp';
  static const String poseMotivates = 'tuki-motivates.webp';

  final String pose;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/tuki/$pose',
      width: size,
      height: size,
      fit: BoxFit.contain,
      semanticLabel: 'Tuki',
    );
  }
}
