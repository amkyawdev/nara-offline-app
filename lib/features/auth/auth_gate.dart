/// Splash → registration gate → studio.
library;

import 'package:material_ui/material_ui.dart';

import 'package:nara_tts/app/main_shell.dart';
import 'package:nara_tts/app/palette.dart';
import 'package:nara_tts/app/theme.dart';
import 'package:nara_tts/core/settings/app_settings.dart';
import 'package:nara_tts/core/settings/app_strings.dart';
import 'package:nara_tts/features/auth/providers/activation_controller.dart';
import 'package:nara_tts/features/onboarding/get_started_page.dart';
import 'package:nara_tts/features/update/update_gate.dart';

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  late final ActivationController _controller = ActivationController();
  bool _expiryDialogShown = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_sync);
    _controller.restore();
  }

  void _sync() {
    if (!mounted) return;
    final String? warning = _controller.consumeExpiryWarning();
    if (warning != null &&
        !_expiryDialogShown &&
        _controller.stage == ActivationStage.active) {
      _expiryDialogShown = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final L10n l = context.l10n;
        showDialog<void>(
          context: context,
          barrierColor: Colors.black.withValues(alpha: 0.70),
          builder: (BuildContext context) => AlertDialog(
            title: Text(
              'သက်တမ်း ကုန်ဆုံးခါနီး',
              style: TextStyle(
                fontFamily: l.isMyanmar ? kMyanmarFont : null,
              ),
            ),
            content: Text(
              '$warning\n\n${l.contactAdminForMore}',
              style: TextStyle(
                fontFamily: l.isMyanmar ? kMyanmarFont : null,
                height: 1.7,
              ),
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(l.close),
              ),
              FilledButton(
                onPressed: () {
                  Navigator.pop(context);
                  _controller.connectAdmin();
                },
                child: Text(l.connectAdmin),
              ),
            ],
          ),
        );
      });
    }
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
    final Widget content;
    switch (_controller.stage) {
      case ActivationStage.checking:
        content = const _Splash();
      case ActivationStage.active:
        content = MainShell(activation: _controller);
      case ActivationStage.inactive:
      case ActivationStage.awaitingCode:
        content = GetStartedPage(controller: _controller);
    }
    return AppUpdateGate(activation: _controller, child: content);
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
