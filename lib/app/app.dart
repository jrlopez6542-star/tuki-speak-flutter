import 'package:material_ui/material_ui.dart';
import 'package:tukispeak/app/router.dart';
import 'package:tukispeak/core/theme/tuki_theme.dart';
import 'package:tukispeak/l10n/es_419.dart';

/// Raíz de UI: MaterialApp + tema Liquid Glass + shell con navegación.
class App extends StatelessWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: Es419.appTitle,
      theme: TukiTheme.light,
      home: const AppShell(),
      debugShowCheckedModeBanner: false,
    );
  }
}
