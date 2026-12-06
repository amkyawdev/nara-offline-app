/// Splash → registration gate → studio.
library;

import 'package:material_ui/material_ui.dart';

import 'package:nara_tts/app/main_shell.dart';
import 'package:nara_tts/app/palette.dart';
import 'package:nara_tts/app/theme.dart';
import 'package:nara_tts/core/settings/app_settings.dart';
import 'package:nara_tts/features/auth/providers/activation_controller.dart';
import 'package:nara_tts/features/onboarding/get_started_page.dart';

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  late final ActivationController _controller = ActivationController();

  @override
  void initState() {
    super.initState();
    _controller.addListener(_sync);
    _controller.restore();
  }

  void _sync() {
    if (!mounted) return;
    setState(() {});
  }

  @override
  void dispose() {
    _controller.removeListener(_sync);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    switch (_controller.stage) {
      case ActivationStage.checking:
        return const _Splash();
      case ActivationStage.active:
        return MainShell(activation: _controller);
      case ActivationStage.inactive:
      case ActivationStage.awaitingCode:
        return GetStartedPage(controller: _controller);
    }
  }
}

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final l = context.l10n;
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Image.asset(
                'assets/branding/favicon.png',
                width: 64,
                height: 64,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              l.appName,
              style: kBurmeseTitle.copyWith(color: p.teal, fontSize: 24),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2.4,
                color: p.gold,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
