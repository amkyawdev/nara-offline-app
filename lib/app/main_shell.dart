import 'package:material_ui/material_ui.dart';

import 'package:nara_tts/app/palette.dart';
import 'package:nara_tts/core/quota/quota_service.dart';
import 'package:nara_tts/core/settings/app_settings.dart';
import 'package:nara_tts/features/about/about_page.dart';
import 'package:nara_tts/features/payment/payment_lock.dart';
import 'package:nara_tts/features/auth/providers/activation_controller.dart';
import 'package:nara_tts/features/clone/pages/clone_page.dart';
import 'package:nara_tts/features/clone/providers/clone_controller.dart';
import 'package:nara_tts/features/image_editor/controllers/image_editor_controller.dart';
import 'package:nara_tts/features/image_editor/pages/image_editor_page.dart';
import 'package:nara_tts/features/recap/pages/recap_page.dart';
import 'package:nara_tts/features/recap/providers/recap_controller.dart';
import 'package:nara_tts/features/settings/settings_page.dart';
import 'package:nara_tts/features/tts/pages/tts_page.dart';
import 'package:nara_tts/features/tts/providers/tts_provider.dart';

/// The signed-in shell: TTS, Voice Clone, Recap, Settings and About.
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
  late final CloneController _clone = CloneController(
    studio: _studio,
    quota: _quota,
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
    _clone.dispose();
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
          ClonePage(
            controller: _clone,
            activation: widget.activation,
          ),
          RecapPage(
            controller: _recap,
            activation: widget.activation,
            overlayEditor: _imageEditor,
          ),
          ImageEditorPage(
            controller: _imageEditor,
            videoPath: _recap.videoPath,
            videoUri: _recap.videoUri,
            initialPositionMs: _recap.currentPositionMs,
            aspectRatio: _recap.videoWidth > 0 && _recap.videoHeight > 0
                ? _recap.videoWidth / _recap.videoHeight
                : 16 / 9,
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
                  icon: Icon(Icons.graphic_eq_rounded, color: p.muted),
                  selectedIcon: Icon(Icons.graphic_eq_rounded, color: p.teal),
                  label: l10n.generator,
                ),
                NavigationDestination(
                  icon: Icon(Icons.record_voice_over_outlined, color: p.muted),
                  selectedIcon:
                      Icon(Icons.record_voice_over_rounded, color: p.teal),
                  label: l10n.clone,
                ),
                NavigationDestination(
                  icon: Icon(Icons.movie_filter_outlined, color: p.muted),
                  selectedIcon: Icon(Icons.movie_filter_rounded, color: p.teal),
                  label: l10n.recap,
                ),
                NavigationDestination(
                  icon: Icon(Icons.layers_outlined, color: p.muted),
                  selectedIcon: Icon(Icons.layers_rounded, color: p.teal),
                  label: l10n.image,
                ),
                NavigationDestination(
                  icon: Icon(Icons.settings_outlined, color: p.muted),
                  selectedIcon: Icon(Icons.settings_rounded, color: p.teal),
                  label: l10n.settings,
                ),
                NavigationDestination(
                  icon: Icon(Icons.info_outline_rounded, color: p.muted),
                  selectedIcon: Icon(Icons.info_rounded, color: p.teal),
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
