import 'dart:ui';

import 'package:material_ui/material_ui.dart';
import 'package:tukispeak/core/theme/tuki_theme.dart';
import 'package:tukispeak/features/home/presentation/home_page.dart';
import 'package:tukispeak/features/home/presentation/profile_page.dart';
import 'package:tukispeak/features/learn/presentation/learn_page.dart';
import 'package:tukispeak/features/tutor/presentation/tutor_placeholder_page.dart';
import 'package:tukispeak/l10n/es_419.dart';

/// Destinos de navegación (F0): 3 pestañas + Perfil por icono superior.
enum AppDestination { home, learn, tutor }

/// Shell de la app: topbar con icono de Perfil + tabbar de vidrio
/// (Liquid Glass) con los 3 destinos. Navegación simple con Navigator 2.0
/// implícito (`IndexedStack` + `Navigator.push` para Perfil); `go_router`
/// solo si el diseño lo pide (diferido).
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  AppDestination _destination = AppDestination.home;

  void _go(AppDestination destination) {
    setState(() => _destination = destination);
  }

  void _openProfile() {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const ProfilePage()));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(Es419.appTitle),
        actions: [
          IconButton(
            icon: const Icon(Icons.account_circle_outlined),
            tooltip: Es419.navProfile,
            onPressed: _openProfile,
          ),
        ],
      ),
      body: IndexedStack(
        index: _destination.index,
        children: [
          HomePage(onStartLearning: () => _go(AppDestination.learn)),
          const LearnPage(),
          const TutorPlaceholderPage(),
        ],
      ),
      bottomNavigationBar: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(TukiColors.radiusPill),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: Container(
              decoration: TukiTheme.glassBarDecoration,
              child: BottomNavigationBar(
                currentIndex: _destination.index,
                onTap: (int index) => _go(AppDestination.values[index]),
                items: const [
                  BottomNavigationBarItem(
                    icon: Icon(Icons.home_outlined),
                    activeIcon: Icon(Icons.home),
                    label: Es419.navHome,
                  ),
                  BottomNavigationBarItem(
                    icon: Icon(Icons.school_outlined),
                    activeIcon: Icon(Icons.school),
                    label: Es419.navLearn,
                  ),
                  BottomNavigationBarItem(
                    icon: Icon(Icons.smart_toy_outlined),
                    activeIcon: Icon(Icons.smart_toy),
                    label: Es419.navTutor,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
