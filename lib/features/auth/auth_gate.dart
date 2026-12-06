/// Splash → registration gate → studio.
library;

import 'package:material_ui/material_ui.dart';

import 'package:nara_tts/app/theme.dart';
import 'package:nara_tts/features/auth/pages/register_page.dart';
import 'package:nara_tts/features/auth/providers/activation_controller.dart';
import 'package:nara_tts/features/tts/pages/tts_page.dart';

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
        return const StudioScreen();
      case ActivationStage.inactive:
      case ActivationStage.awaitingCode:
        return RegisterPage(controller: _controller);
    }
  }
}

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(Icons.graphic_eq, size: 46, color: kTeal),
            const SizedBox(height: 16),
            Text(
              'နာရာ စကားပြော',
              style: kBurmeseTitle.copyWith(color: kTeal, fontSize: 24),
            ),
            const SizedBox(height: 18),
            const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2.4, color: kGold),
            ),
          ],
        ),
      ),
    );
  }
}
