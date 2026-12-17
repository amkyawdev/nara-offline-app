/// Splash → registration gate → studio.
///
/// Auth state table (one screen per state):
///
/// | Controller state                    | Screen                  |
/// | ----------------------------------- | ----------------------- |
/// | `ActivationStage.checking`          | `_CheckingScreen`       |
/// | `ActivationStage.inactive`          | `_SignedOutScreen`      |
/// | `ActivationStage.awaitingCode`      | `_CodePendingScreen`    |
/// | `ActivationStage.active`            | `_ActiveScreen`         |
/// | device locked (activation locked)   | `_LockNotice` in register |
/// | update required                     | `AppUpdateGate` wraps every screen |
/// | expiry warning                      | one-shot dialog, not a state |
///
/// `AppUpdateGate` sits above all of them, so a forced update hides every
/// state until the installed version is new enough.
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
              l.expiryEndingSoon,
              style: TextStyle(fontFamily: l.isMyanmar ? kMyanmarFont : null),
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
    final Widget content = switch (_controller.stage) {
      ActivationStage.checking => const _CheckingScreen(),
      ActivationStage.inactive => _SignedOutScreen(controller: _controller),
      ActivationStage.awaitingCode => _CodePendingScreen(
        controller: _controller,
      ),
      ActivationStage.active => _ActiveScreen(controller: _controller),
    };
    return AppUpdateGate(activation: _controller, child: content);
  }
}

class _CheckingScreen extends StatelessWidget {
  const _CheckingScreen();

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Padding(
              padding: const EdgeInsets.all(24),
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
                    style: kBurmeseTitle.copyWith(
                      color: p.teal,
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 24),
                  // Skeleton for the account card while the check runs.
                  const _SkeletonBlock(height: 96),
                  const SizedBox(height: 12),
                  const _SkeletonBlock(height: 16, width: 160),
                  const SizedBox(height: 20),
                  Text(
                    l.openingEngine,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: p.muted),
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

class _SkeletonBlock extends StatelessWidget {
  const _SkeletonBlock({required this.height, this.width});

  final double height;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    return Container(
      width: width ?? double.infinity,
      height: height,
      decoration: BoxDecoration(
        color: p.ink.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(16),
      ),
    );
  }
}

class _SignedOutScreen extends StatelessWidget {
  const _SignedOutScreen({required this.controller});

  final ActivationController controller;

  @override
  Widget build(BuildContext context) => GetStartedPage(controller: controller);
}

class _CodePendingScreen extends StatelessWidget {
  const _CodePendingScreen({required this.controller});

  final ActivationController controller;

  @override
  Widget build(BuildContext context) => GetStartedPage(controller: controller);
}

class _ActiveScreen extends StatelessWidget {
  const _ActiveScreen({required this.controller});

  final ActivationController controller;

  @override
  Widget build(BuildContext context) => MainShell(activation: controller);
}
