import 'package:material_ui/material_ui.dart';

/// Paleta REAL de la PWA (Liquid Glass, mockup G — `src/styles/app.css`,
/// sección TUKI-IMPL-G-001) + paleta clásica (`:root`).
///
/// El vidrio solo va en navegación (topbar + tabbar); el contenido de
/// lección nunca lleva vidrio detrás del texto. Sin `backdrop-filter`
/// el vidrio cae a tarjeta sólida (fallback obligatorio de la PWA).
abstract final class TukiColors {
  // ---- Tokens Liquid Glass (G) ----
  static const Color plum = Color(0xFF4B2868);
  static const Color plum2 = Color(0xFF603584);
  static const Color deep = Color(0xFF2B1741);
  static const Color lime = Color(0xFFD7F36A);
  static const Color coral = Color(0xFFFF705B);
  static const Color cyan = Color(0xFF37D2DC);
  static const Color lav = Color(0xFFB98CFF);
  static const Color paper = Color(0xFFECE7F4);
  static const Color card2 = Color(0xFFF8F5FC);

  /// Vidrio claro: rgba(255,255,255,.55).
  static const Color glass = Color(0x8CFFFFFF);

  /// Borde de vidrio: rgba(255,255,255,.65).
  static const Color glassBorder = Color(0xA6FFFFFF);

  /// Fondo y tinta G.
  static const Color background = Color(0xFFECE7F4);
  static const Color ink = Color(0xFF261536);
  static const Color mute = Color(0xFF6F6480);

  /// Línea: rgba(75,40,104,.14).
  static const Color line = Color(0x244B2868);

  // ---- Paleta clásica (PWA :root) ----
  static const Color green = Color(0xFF1FA463);
  static const Color greenDark = Color(0xFF0E6B3D);
  static const Color greenLight = Color(0xFFD9F5E6);
  static const Color orange = Color(0xFFFF9F1C);
  static const Color orangeDark = Color(0xFFB45309);
  static const Color red = Color(0xFFFF4B4B);
  static const Color redDark = Color(0xFFC1272D);
  static const Color redLight = Color(0xFFFFE1E1);
  static const Color blue = Color(0xFF1CB0F6);
  static const Color blueDark = Color(0xFF0B6FA3);
  static const Color yellow = Color(0xFFFFD23F);

  // ---- Aurora ambiental (solo fondo de página, nunca detrás de texto) ----
  static const Color auroraLav = Color(0x8CB78CFF);
  static const Color auroraCyan = Color(0x6637D2DC);
  static const Color auroraLime = Color(0x73D7F36A);

  // ---- Radios (G: --rad 22px) ----
  static const double radiusCard = 22;
  static const double radiusMedium = 18;
  static const double radiusSmall = 12;
  static const double radiusPill = 999;
}

/// Tema Liquid Glass de Tuki Speak.
///
/// Techos de densidad (informe tuki-ui-density, vigentes en F0):
/// Aprender ≤ 10 bloques, Práctica ≤ 12 tarjetas, Ajustes ≤ 12,
/// Progreso ≤ 10. Nada nuevo añade carga: sin pestañas ni tarjetas nuevas.
abstract final class TukiTheme {
  static ThemeData get light {
    const colorScheme = ColorScheme.light(
      primary: TukiColors.plum,
      onPrimary: Colors.white,
      secondary: TukiColors.lime,
      onSecondary: TukiColors.deep,
      tertiary: TukiColors.cyan,
      surface: TukiColors.card2,
      onSurface: TukiColors.ink,
      error: TukiColors.redDark,
      onError: Colors.white,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: TukiColors.background,
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: TukiColors.ink,
        elevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: TukiColors.card2,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(TukiColors.radiusCard),
          side: const BorderSide(color: TukiColors.line),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: TukiColors.plum,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(TukiColors.radiusMedium),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          textStyle: const TextStyle(
            fontWeight: FontWeight.w900,
            fontSize: 15,
            letterSpacing: 0.3,
          ),
        ),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: Colors.transparent,
        elevation: 0,
        selectedItemColor: TukiColors.plum,
        unselectedItemColor: TukiColors.mute,
        selectedLabelStyle: TextStyle(fontWeight: FontWeight.w800),
        type: BottomNavigationBarType.fixed,
      ),
      textTheme: const TextTheme(
        headlineMedium: TextStyle(
          color: TukiColors.ink,
          fontWeight: FontWeight.w900,
        ),
        titleLarge: TextStyle(
          color: TukiColors.ink,
          fontWeight: FontWeight.w900,
        ),
        titleMedium: TextStyle(
          color: TukiColors.ink,
          fontWeight: FontWeight.w800,
        ),
        bodyMedium: TextStyle(color: TukiColors.ink),
        bodySmall: TextStyle(color: TukiColors.mute),
      ),
      dividerColor: TukiColors.line,
    );
  }

  /// Decoración de vidrio para navegación (topbar/tabbar): fondo
  /// translúcido + borde claro + sombra. El blur va con `BackdropFilter`
  /// en el widget (ver `AppShell`); sin blur, cae a tarjeta sólida.
  static BoxDecoration get glassBarDecoration => BoxDecoration(
    color: TukiColors.glass,
    border: Border.all(color: TukiColors.glassBorder),
    borderRadius: BorderRadius.circular(TukiColors.radiusPill),
    boxShadow: const [
      BoxShadow(color: Color(0x332B1741), blurRadius: 24, offset: Offset(0, 8)),
    ],
  );
}
