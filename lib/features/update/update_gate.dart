import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:nara_tts/app/palette.dart';
import 'package:nara_tts/app/theme.dart';
import 'package:nara_tts/app/ui.dart';
import 'package:nara_tts/app/version.dart';
import 'package:nara_tts/core/settings/app_settings.dart';
import 'package:nara_tts/core/settings/app_strings.dart';
import 'package:nara_tts/features/auth/providers/activation_controller.dart';
import 'package:nara_tts/features/auth/services/activation_api.dart';
import 'package:nara_tts/features/update/version_check.dart';

/// Blocks the whole app while the admin has published a new version.
class AppUpdateGate extends StatefulWidget {
  const AppUpdateGate({
    super.key,
    required this.activation,
    required this.child,
  });

  final ActivationController activation;
  final Widget child;

  @override
  State<AppUpdateGate> createState() => _AppUpdateGateState();
}

class _AppUpdateGateState extends State<AppUpdateGate>
    with WidgetsBindingObserver {
  Timer? _timer;
  AppUpdate _update = AppUpdate.none;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
    _timer = Timer.periodic(const Duration(minutes: 2), (_) => _check());
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    final AppUpdate update = await widget.activation.checkUpdate();
    if (!mounted) return;
    if (update.enabled && update.url.isNotEmpty) {
      // The admin's link stays on until they turn it off. Users who already
      // installed that version must not be blocked again.
      if (isVersionAtLeast(kAppVersion, update.version)) {
        if (_update.enabled) setState(() => _update = AppUpdate.none);
        return;
      }
      if (!_update.enabled || _update.url != update.url) {
        setState(() => _update = update);
      }
    } else if (_update.enabled) {
      setState(() => _update = AppUpdate.none);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_update.enabled) return widget.child;
    return _UpdateScreen(activation: widget.activation, update: _update);
  }
}

class _UpdateScreen extends StatelessWidget {
  const _UpdateScreen({required this.activation, required this.update});

  final ActivationController activation;
  final AppUpdate update;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: p.cream,
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: NaraCard(
                padding: const EdgeInsets.all(22),
                child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: <Color>[p.tealDeep, p.gold],
                          ),
                          borderRadius: BorderRadius.circular(15),
                        ),
                        child: Icon(
                          Icons.system_update_rounded,
                          color: p.onTeal,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Update လိုအပ်ပါသည်',
                          style: TextStyle(
                            fontFamily: l.isMyanmar ? kMyanmarFont : null,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: p.tealDeep,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (update.version.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 4),
                    Text(
                      'လက်ရှိ ${kAppVersion} · အသစ် ${update.version}',
                      style: TextStyle(fontSize: 11, color: p.muted),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Text(
                    update.message.isEmpty
                        ? 'App အသစ် ထွက်ပါပြီ။ ဆက်သုံးရန် Update လုပ်ပါ။'
                        : update.message,
                    style: TextStyle(
                      fontFamily: l.isMyanmar ? kMyanmarFont : null,
                      fontSize: 13,
                      height: 1.7,
                      color: p.muted,
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () => activation.openLink(update.url),
                      icon: const Icon(Icons.download_rounded, size: 18),
                      label: const Text('Update လုပ်မည်'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => activation.openLink(update.url),
                      icon: const Icon(Icons.open_in_new_rounded, size: 18),
                      label: const Text('Link ဖွင့်ရန်'),
                    ),
                  ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
