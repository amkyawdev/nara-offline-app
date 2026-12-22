import 'package:material_ui/material_ui.dart';

import 'package:nara_tts/app/palette.dart';
import 'package:nara_tts/core/quota/quota_service.dart';
import 'package:nara_tts/core/settings/app_settings.dart';
import 'package:nara_tts/features/about/about_page.dart';
import 'package:nara_tts/features/auth/providers/activation_controller.dart';
import 'package:nara_tts/features/image_editor/controllers/image_editor_controller.dart';
import 'package:nara_tts/features/payment/payment_lock.dart';
import 'package:nara_tts/features/recap/pages/recap_page.dart';
import 'package:nara_tts/features/recap/providers/recap_controller.dart';
import 'package:nara_tts/features/settings/settings_page.dart';
import 'package:nara_tts/features/tts/pages/tts_page.dart';
import 'package:nara_tts/features/tts/providers/tts_provider.dart';
import 'package:nara_tts/app/pixel_ui.dart';

/// The signed-in shell: Studio, Recap, Settings and About.
class MainShell extends StatefulWidget {
  const MainShell({super.key, required this.activation});

  final ActivationController activation;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  final StudioController _studio = StudioController();
  late final QuotaService _quota = QuotaService(
    identity: widget.activation.email,
    license: widget.activation.license,
    premium: widget.activation.paymentStatus == 'approved',
    unlimited: widget.activation.isAdmin,
  );
  late final RecapController _recap = RecapController(
    studio: _studio,
    quota: _quota,
    activation: widget.activation,
  );
  late final ImageEditorController _imageEditor = ImageEditorController();
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _studio.initialise();
    _quota.load();
    _imageEditor.load();
    _recap.overlayProvider = () => _imageEditor.exportMaps;
  }

  @override
  void dispose() {
    _recap.dispose();
    _imageEditor.dispose();
    _studio.dispose();
    _quota.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _quota.premium = widget.activation.paymentStatus == 'approved';
    _quota.unlimited = widget.activation.isAdmin;
    final NaraPalette p = context.palette;
    final l10n = context.l10n;
    return Scaffold(
      body: PaymentLock(
        activation: widget.activation,
        child: IndexedStack(
          index: _index,
          children: <Widget>[
            StudioScreen(
              controller: _studio,
              quota: _quota,
              activation: widget.activation,
            ),
            RecapPage(
              controller: _recap,
              activation: widget.activation,
              overlayEditor: _imageEditor,
            ),
            SettingsPage(
              activation: widget.activation,
              studio: _studio,
              quota: _quota,
            ),
            const AboutPage(),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: p.card,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: p.ink.withValues(alpha: 0.06)),
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? Colors.black.withValues(alpha: 0.50)
                      : p.ink.withValues(alpha: 0.10),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: NavigationBar(
              selectedIndex: _index,
              onDestinationSelected: (int value) =>
                  setState(() => _index = value),
              backgroundColor: Colors.transparent,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              height: 66,
              indicatorColor: p.goldSoft.withValues(alpha: 0.72),
              labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
              destinations: <NavigationDestination>[
                NavigationDestination(
                  icon: PixelSvgIcon('wave', color: p.muted),
                  selectedIcon: PixelSvgIcon('wave', color: p.teal),
                  label: l10n.generator,
                ),
                NavigationDestination(
                  icon: PixelSvgIcon('film', color: p.muted),
                  selectedIcon: PixelSvgIcon('film', color: p.teal),
                  label: l10n.recap,
                ),
                NavigationDestination(
                  icon: PixelSvgIcon('gear', color: p.muted),
                  selectedIcon: PixelSvgIcon('gear', color: p.teal),
                  label: l10n.settings,
                ),
                NavigationDestination(
                  icon: PixelSvgIcon('info', color: p.muted),
                  selectedIcon: PixelSvgIcon('info', color: p.teal),
                  label: l10n.about,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
