import 'package:material_ui/material_ui.dart';

import 'package:nara_tts/app/palette.dart';
import 'package:nara_tts/app/theme.dart';
import 'package:nara_tts/app/ui.dart';
import 'package:nara_tts/app/version.dart';
import 'package:nara_tts/core/settings/app_settings.dart';
import 'package:nara_tts/core/settings/app_strings.dart';
import 'package:nara_tts/features/auth/providers/activation_controller.dart';
import 'package:nara_tts/features/auth/services/activation_api.dart';
import 'package:nara_tts/app/pixel_ui.dart';

/// Manual update screen. The forced update gate still runs at startup; this
/// page lets users check and install the newest build at any time.
class UpdatePage extends StatefulWidget {
  const UpdatePage({super.key, required this.activation});

  final ActivationController activation;

  @override
  State<UpdatePage> createState() => _UpdatePageState();
}

class _UpdatePageState extends State<UpdatePage> {
  bool _checking = false;
  AppUpdate? _update;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    setState(() => _checking = true);
    final AppUpdate update = await widget.activation.checkUpdate();
    if (!mounted) return;
    setState(() {
      _update = update;
      _checking = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    final AppUpdate? update = _update;
    final bool available =
        update != null && update.enabled && update.url.isNotEmpty;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 18),
              children: <Widget>[
                NaraPageHeader(
                  title: 'Update',
                  subtitle: 'Version check · download',
                  svg: 'update',
                  onBack: () => Navigator.of(context).maybePop(),
                  trailing: <Widget>[
                    IconButton(
                      onPressed: _checking ? null : _check,
                      tooltip: 'Check again',
                      icon: const PixelIcon(Icons.refresh_rounded, size: 20),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                NaraCard(
                  child: Row(
                    children: <Widget>[
                      NaraSvgBadge(svg: 'update', size: 40),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              'Nara Studio',
                              style: TextStyle(
                                fontFamily:
                                    l.isMyanmar ? kMyanmarFont : null,
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: p.ink,
                              ),
                            ),
                            Text(
                              'လက်ရှိ $kAppVersion',
                              style: TextStyle(
                                fontFamily:
                                    l.isMyanmar ? kMyanmarFont : null,
                                fontSize: 10.5,
                                color: p.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: available
                              ? p.goldSoft.withValues(alpha: 0.8)
                              : p.teal.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          _checking
                              ? 'Checking…'
                              : available
                                  ? 'Update available'
                                  : 'Up to date',
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                            color: available ? p.gold : p.teal,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_checking) ...<Widget>[
                  const SizedBox(height: 6),
                  const LinearProgressIndicator(minHeight: 2),
                ],
                const SizedBox(height: 6),
                NaraCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        available ? 'ဗားရှင်းအသစ် ရနိုင်ပါပြီ' : 'App အသစ်ဆုံး ဖြစ်နေပါပြီ',
                        style: TextStyle(
                          fontFamily: l.isMyanmar ? kMyanmarFont : null,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: p.ink,
                        ),
                      ),
                      if (available && update.version.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 3),
                        Text(
                          'အသစ် ${update.version}',
                          style: TextStyle(fontSize: 10.5, color: p.muted),
                        ),
                      ],
                      if (available) ...<Widget>[
                        const SizedBox(height: 6),
                        Text(
                          update.message.isEmpty
                              ? 'Update လုပ်ပြီး ဆက်သုံးပါ။'
                              : update.message,
                          style: TextStyle(
                            fontFamily: l.isMyanmar ? kMyanmarFont : null,
                            fontSize: 11,
                            height: 1.55,
                            color: p.muted,
                          ),
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: () =>
                                widget.activation.openLink(update.url),
                            icon: const PixelIcon(Icons.download_rounded, size: 18),
                            label: const Text('Update လုပ်မည်'),
                          ),
                        ),
                      ] else ...<Widget>[
                        const SizedBox(height: 6),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: _checking ? null : _check,
                            icon: const PixelIcon(Icons.refresh_rounded, size: 18),
                            label: const Text('Check again'),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Update လုပ်မရပါက Old App အား uninstall လုပ်ပြီး New App ကို '
                  'install ပါ။',
                  style: TextStyle(
                    fontFamily: l.isMyanmar ? kMyanmarFont : null,
                    fontSize: 10.5,
                    height: 1.6,
                    color: p.muted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
