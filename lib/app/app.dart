import 'package:material_ui/material_ui.dart';

import '../core/settings/app_settings.dart';
import '../features/auth/auth_gate.dart';
import 'theme.dart';

class NaraApp extends StatelessWidget {
  const NaraApp({super.key, required this.settings});

  final AppSettings settings;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: settings,
      builder: (BuildContext context, Widget? _) {
        return AppSettingsScope(
          settings: settings,
          child: MaterialApp(
            title: settings.l10n.appName,
            debugShowCheckedModeBanner: false,
            theme: buildNaraTheme(),
            darkTheme: buildNaraDarkTheme(),
            themeMode: switch (settings.themeMode) {
              AppThemeMode.light => ThemeMode.light,
              AppThemeMode.dark => ThemeMode.dark,
              AppThemeMode.system => ThemeMode.system,
            },
            home: const AuthGate(),
          ),
        );
      },
    );
  }
}
