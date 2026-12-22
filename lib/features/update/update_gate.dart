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
import 'package:nara_tts/app/pixel_ui.dart';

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
                      ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: Image.asset(
                          'assets/branding/favicon.png',
                          width: 58,
                          height: 58,
                          fit: BoxFit.cover,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              'Zero Recap Offline App',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: p.tealDeep,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Update လိုအပ်ပါသည်',
                              style: TextStyle(
                                fontFamily: l.isMyanmar ? kMyanmarFont : null,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: p.gold,
                              ),
                            ),
                          ],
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
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: p.goldSoft.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: p.gold.withValues(alpha: 0.35)),
                    ),
                    child: Text(
                      'Update လုပ်မရပါက Old App အား uninstall လုပ်ပြီး '
                      'New App ကို install ပါ။',
                      style: TextStyle(
                        fontFamily: l.isMyanmar ? kMyanmarFont : null,
                        fontSize: 12,
                        height: 1.6,
                        color: p.tealDeep,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () => activation.openLink(update.url),
                      icon: const PixelIcon(Icons.download_rounded, size: 18),
                      label: const Text('Update လုပ်မည်'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Center(
                    child: Text(
                      'Admin: Aung Myo Kyaw',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: p.muted,
                      ),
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
