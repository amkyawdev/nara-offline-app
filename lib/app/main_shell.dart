import 'package:material_ui/material_ui.dart';

import 'package:nara_tts/app/palette.dart';
import 'package:nara_tts/core/settings/app_settings.dart';
import 'package:nara_tts/features/about/about_page.dart';
import 'package:nara_tts/features/auth/providers/activation_controller.dart';
import 'package:nara_tts/features/docs/docs_page.dart';
import 'package:nara_tts/features/settings/settings_page.dart';
import 'package:nara_tts/features/tts/pages/tts_page.dart';
import 'package:nara_tts/features/tts/providers/tts_provider.dart';

/// The signed-in shell: generator, settings, docs and about.
class MainShell extends StatefulWidget {
  const MainShell({super.key, required this.activation});

  final ActivationController activation;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  final StudioController _studio = StudioController();
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _studio.initialise();
  }

  @override
  void dispose() {
    _studio.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final l10n = context.l10n;
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: <Widget>[
          StudioScreen(controller: _studio),
          SettingsPage(activation: widget.activation, studio: _studio),
          const DocsPage(),
          const AboutPage(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (int value) => setState(() => _index = value),
        backgroundColor: p.card,
        surfaceTintColor: Colors.transparent,
        indicatorColor: p.goldSoft.withValues(alpha: 0.72),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        destinations: <NavigationDestination>[
          NavigationDestination(
            icon: Icon(Icons.graphic_eq_rounded, color: p.muted),
            selectedIcon: Icon(Icons.graphic_eq_rounded, color: p.teal),
            label: l10n.generator,
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined, color: p.muted),
            selectedIcon: Icon(Icons.settings_rounded, color: p.teal),
            label: l10n.settings,
          ),
          NavigationDestination(
            icon: Icon(Icons.menu_book_outlined, color: p.muted),
            selectedIcon: Icon(Icons.menu_book_rounded, color: p.teal),
            label: l10n.docs,
          ),
          NavigationDestination(
            icon: Icon(Icons.info_outline_rounded, color: p.muted),
            selectedIcon: Icon(Icons.info_rounded, color: p.teal),
            label: l10n.about,
          ),
        ],
      ),
    );
  }
}
