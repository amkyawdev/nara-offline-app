import 'package:material_ui/material_ui.dart';

import 'package:nara_tts/app/palette.dart';
import 'package:nara_tts/app/theme.dart';
import 'package:nara_tts/app/ui.dart';
import 'package:nara_tts/app/version.dart';
import 'package:nara_tts/core/quota/quota_service.dart';
import 'package:nara_tts/core/settings/app_settings.dart';
import 'package:nara_tts/core/settings/app_strings.dart';
import 'package:nara_tts/features/auth/providers/activation_controller.dart';
import 'package:nara_tts/features/image_editor/controllers/image_editor_controller.dart';
import 'package:nara_tts/features/payment/payment_page.dart';
import 'package:nara_tts/features/recap/pages/recap_page.dart';
import 'package:nara_tts/features/recap/providers/recap_controller.dart';
import 'package:nara_tts/features/tts/pages/tts_page.dart';
import 'package:nara_tts/features/tts/providers/tts_provider.dart';
import 'package:nara_tts/features/update/update_page.dart';

/// Landing screen: five editing tools plus the app-level pages.
class StudioHomePage extends StatelessWidget {
  const StudioHomePage({
    super.key,
    required this.activation,
    required this.studio,
    required this.recap,
    required this.quota,
    required this.overlayEditor,
  });

  final ActivationController activation;
  final StudioController studio;
  final RecapController recap;
  final QuotaService quota;
  final ImageEditorController overlayEditor;

  void _push(BuildContext context, Widget page) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => page),
    );
  }

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 20),
              children: <Widget>[
                Row(
                  children: <Widget>[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.asset(
                        'assets/branding/favicon.png',
                        width: 38,
                        height: 38,
                        fit: BoxFit.cover,
                      ),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            l.appName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: l.isMyanmar ? kMyanmarFont : null,
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: p.ink,
                            ),
                          ),
                          Text(
                            'Editing Studio',
                            style: TextStyle(
                              fontSize: 10,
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
                        color: p.goldSoft.withValues(alpha: 0.75),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(
                        'v$kAppVersion',
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          color: p.teal,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                _Hero(activation: activation, quota: quota),
                const SizedBox(height: 10),
                const NaraSectionTitle(title: 'Editing tools'),
                const SizedBox(height: 6),
                NaraSvgCard(
                  svg: 'motion',
                  title: 'Motion Editor',
                  subtitle: 'Title · Subtitles · Text · Animation · Keyframes',
                  onTap: () => _push(
                    context,
                    RecapPage(
                      controller: recap,
                      activation: activation,
                      overlayEditor: overlayEditor,
                      mode: RecapWorkspaceMode.motion,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                NaraSvgCard(
                  svg: 'movie',
                  title: 'Movie Editing',
                  subtitle: 'Size · Resolution · Effects · In / Out',
                  onTap: () => _push(
                    context,
                    RecapPage(
                      controller: recap,
                      activation: activation,
                      overlayEditor: overlayEditor,
                      mode: RecapWorkspaceMode.movie,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                NaraSvgCard(
                  svg: 'tts',
                  title: 'TTS Editor',
                  subtitle: 'Offline Burmese voices · Play · Export',
                  onTap: () => _push(
                    context,
                    StudioScreen(
                      controller: studio,
                      quota: quota,
                      activation: activation,
                      showBack: true,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                NaraSvgCard(
                  svg: 'recap',
                  title: 'Recap Editor',
                  subtitle: 'SRT · Image · Audio · AI · Scenes · Voice',
                  onTap: () => _push(
                    context,
                    RecapPage(
                      controller: recap,
                      activation: activation,
                      overlayEditor: overlayEditor,
                      mode: RecapWorkspaceMode.recap,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                NaraSvgCard(
                  svg: 'render',
                  title: 'Render',
                  subtitle: 'Export the finished recap video',
                  onTap: () => _push(
                    context,
                    RecapPage(
                      controller: recap,
                      activation: activation,
                      overlayEditor: overlayEditor,
                      mode: RecapWorkspaceMode.render,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                const NaraSectionTitle(title: 'App'),
                const SizedBox(height: 6),
                NaraSvgCard(
                  svg: 'payment',
                  title: l.paymentPage,
                  subtitle: l.paymentTitle,
                  dense: true,
                  onTap: () => _push(
                    context,
                    PaymentPage(activation: activation),
                  ),
                ),
                const SizedBox(height: 6),
                NaraSvgCard(
                  svg: 'update',
                  title: 'Update',
                  subtitle: 'Check the latest version',
                  dense: true,
                  onTap: () => _push(
                    context,
                    UpdatePage(activation: activation),
                  ),
                ),
                const SizedBox(height: 10),
                Center(
                  child: Text(
                    'Nara Studio · $kAppVersion',
                    style: TextStyle(fontSize: 10, color: p.muted),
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

class _Hero extends StatelessWidget {
  const _Hero({required this.activation, required this.quota});

  final ActivationController activation;
  final QuotaService quota;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[p.tealDeep, p.teal, p.gold],
          stops: const <double>[0, 0.62, 1],
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: p.tealDeep.withValues(alpha: 0.28),
            blurRadius: 16,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              NaraSvg('play', size: 20, color: p.onTeal),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  'Editing Suite',
                  style: TextStyle(
                    fontFamily: l.isMyanmar ? kMyanmarFont : null,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: p.onTeal,
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: p.onTeal.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  activation.isAdmin ? 'ADMIN' : 'PRO',
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.4,
                    color: p.onTeal,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              const _Stat(label: 'Tools', value: '5'),
              _Stat(
                label: 'Recap',
                value: quota.unlimited
                    ? '∞'
                    : '${quota.remaining(QuotaFeature.recap)}',
              ),
              const _Stat(label: 'Mode', value: 'Offline'),
            ],
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            value,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: p.onTeal,
            ),
          ),
          Text(
            label,
            style: TextStyle(
              fontSize: 9,
              color: p.onTeal.withValues(alpha: 0.70),
            ),
          ),
        ],
      ),
    );
  }
}
