import 'package:material_ui/material_ui.dart';

import 'package:nara_tts/app/palette.dart';
import 'package:nara_tts/app/theme.dart';
import 'package:nara_tts/app/version.dart';
import 'package:nara_tts/core/settings/app_settings.dart';
import 'package:nara_tts/core/settings/app_strings.dart';
import 'package:nara_tts/features/auth/pages/account_page.dart';
import 'package:nara_tts/features/auth/pages/register_page.dart';
import 'package:nara_tts/features/auth/services/google_auth_service.dart';
import 'package:nara_tts/features/payment/payment_lock.dart';
import 'package:nara_tts/features/auth/providers/activation_controller.dart';
import 'package:nara_tts/app/pixel_ui.dart';

/// First-run landing page. It introduces the app and opens the registration
/// gate; after activation the shell opens the TTS generator directly.
class GetStartedPage extends StatelessWidget {
  const GetStartedPage({super.key, required this.controller});

  final ActivationController controller;

  void _openRegister(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RegisterPage(controller: controller),
      ),
    );
  }

  Future<void> _googleSignIn(BuildContext context) async {
    try {
      final String? email = await GoogleAuthService().signInEmail();
      if (email == null || !context.mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) =>
              RegisterPage(controller: controller, prefillEmail: email),
        ),
      );
    } on Object catch (exception) {
      if (!context.mounted) return;
      final String text = '$exception';
      final String message =
          text.contains('10') || text.toLowerCase().contains('developer_error')
          ? context.l10n.googleSignInNeedsAndroidClient
          : '${context.l10n.googleSignInFailed}: $exception';
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final NaraPalette palette = context.palette;
    final L10n l = context.l10n;
    return PaymentLock(
      activation: controller,
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 34),
                children: <Widget>[
                  _TopBar(l: l, controller: controller),
                  if (controller.deviceLocked) ...<Widget>[
                    const SizedBox(height: 14),
                    _LockCard(l: l, controller: controller),
                  ],
                  const SizedBox(height: 18),
                  _Hero(l: l),
                  const SizedBox(height: 20),
                  _FeatureGrid(l: l),
                  const SizedBox(height: 22),
                  _Steps(l: l),
                  const SizedBox(height: 24),
                  SizedBox(
                    height: 54,
                    child: FilledButton.icon(
                      onPressed: controller.deviceLocked
                          ? null
                          : () => _openRegister(context),
                      icon: const PixelIcon(Icons.arrow_forward_rounded),
                      label: Text(
                        l.getStarted,
                        style: TextStyle(
                          fontFamily: l.isMyanmar ? kMyanmarFont : null,
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: palette.gold,
                        foregroundColor: palette.tealDeep,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 50,
                    child: OutlinedButton.icon(
                      onPressed: controller.deviceLocked
                          ? null
                          : () => _googleSignIn(context),
                      icon: const PixelIcon(Icons.account_circle_outlined),
                      label: Text(
                        l.continueWithGoogle,
                        style: TextStyle(
                          fontFamily: l.isMyanmar ? kMyanmarFont : null,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: palette.teal,
                        side: BorderSide(
                          color: palette.teal.withValues(alpha: 0.3),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  TextButton(
                    onPressed: controller.deviceLocked
                        ? null
                        : () => _openRegister(context),
                    child: Text(
                      l.alreadyHaveCode,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: l.isMyanmar ? kMyanmarFont : null,
                        color: palette.muted,
                        height: 1.6,
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Center(
                    child: Text(
                      'Zero Recap · v$kAppVersion',
                      style: TextStyle(
                        fontSize: 11,
                        color: palette.muted.withValues(alpha: 0.8),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  _Footer(l: l),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.l, required this.controller});

  final L10n l;
  final ActivationController controller;

  @override
  Widget build(BuildContext context) {
    final NaraPalette palette = context.palette;
    return Row(
      children: <Widget>[
        ClipRRect(
          borderRadius: BorderRadius.circular(15),
          child: Image.asset(
            'assets/branding/favicon.png',
            width: 46,
            height: 46,
            fit: BoxFit.cover,
          ),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                l.appName,
                style: TextStyle(
                  fontFamily: l.isMyanmar ? kMyanmarFont : null,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: palette.ink,
                ),
              ),
              Text(
                l.appTagline,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  letterSpacing: 0.2,
                  color: palette.muted,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 4),
        IconButton(
          tooltip: l.account,
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => AccountPage(controller: controller),
            ),
          ),
          icon: const PixelIcon(Icons.person_outline_rounded, size: 20),
        ),
        const SizedBox(width: 4),
        OutlinedButton.icon(
          onPressed: () => context.appSettings.toggleLanguage(),
          icon: const PixelIcon(Icons.translate_rounded, size: 17),
          label: Text(l.isMyanmar ? 'EN' : 'မြန်မာ'),
          style: OutlinedButton.styleFrom(
            foregroundColor: palette.teal,
            side: BorderSide(color: palette.teal.withValues(alpha: 0.25)),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
      ],
    );
  }
}

class _LockCard extends StatelessWidget {
  const _LockCard({required this.l, required this.controller});

  final L10n l;
  final ActivationController controller;

  @override
  Widget build(BuildContext context) {
    final NaraPalette palette = context.palette;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.goldSoft.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: palette.gold.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.lock_outline_rounded, color: palette.gold),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l.deviceLockedTitle,
                  style: TextStyle(
                    fontFamily: l.isMyanmar ? kMyanmarFont : null,
                    fontWeight: FontWeight.w800,
                    color: palette.tealDeep,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            l.deviceLockedBody,
            style: TextStyle(
              fontFamily: l.isMyanmar ? kMyanmarFont : null,
              fontSize: 12,
              height: 1.7,
              color: palette.ink,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              OutlinedButton.icon(
                onPressed: controller.connectAdmin,
                icon: const PixelIcon(Icons.support_agent_rounded, size: 18),
                label: Text(l.connectAdmin),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.l});

  final L10n l;

  @override
  Widget build(BuildContext context) {
    final NaraPalette palette = context.palette;
    return Container(
      padding: const EdgeInsets.fromLTRB(22, 26, 22, 24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[palette.tealDeep, palette.teal, palette.tealDeep],
        ),
        borderRadius: BorderRadius.circular(30),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: palette.tealDeep.withValues(alpha: 0.28),
            blurRadius: 30,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            l.welcomeEyebrow,
            style: TextStyle(
              fontSize: 10.5,
              letterSpacing: 1.8,
              fontWeight: FontWeight.w700,
              color: palette.gold,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            l.welcomeTitle,
            style: TextStyle(
              fontFamily: l.isMyanmar ? kMyanmarFont : null,
              fontSize: 31,
              height: 1.32,
              fontWeight: FontWeight.w700,
              color: palette.onTeal,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            l.welcomeBody,
            style: TextStyle(
              fontFamily: l.isMyanmar ? kMyanmarFont : null,
              fontSize: 14.5,
              height: 1.85,
              color: palette.onTeal.withValues(alpha: 0.78),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: <Widget>[
              _HeroStat(value: '4', label: l.voicesTitle),
              const SizedBox(width: 22),
              _HeroStat(value: '100%', label: l.offline),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeroStat extends StatelessWidget {
  const _HeroStat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final NaraPalette palette = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          value,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: palette.gold,
          ),
        ),
        Text(
          label,
          style: TextStyle(
            fontFamily: kMyanmarFont,
            fontSize: 10.5,
            color: palette.onTeal.withValues(alpha: 0.62),
          ),
        ),
      ],
    );
  }
}

class _FeatureGrid extends StatelessWidget {
  const _FeatureGrid({required this.l});

  final L10n l;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool singleColumn = constraints.maxWidth < 320;
        final double width = singleColumn
            ? constraints.maxWidth
            : (constraints.maxWidth - 12) / 2;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: <Widget>[
            SizedBox(
              width: width,
              child: _FeatureCard(
                icon: Icons.cloud_off_rounded,
                title: l.featureOffline,
                body: l.featureOfflineBody,
              ),
            ),
            SizedBox(
              width: width,
              child: _FeatureCard(
                icon: Icons.record_voice_over_rounded,
                title: l.featureVoices,
                body: l.featureVoicesBody,
              ),
            ),
            SizedBox(
              width: width,
              child: _FeatureCard(
                icon: Icons.audiotrack_rounded,
                title: l.featureExport,
                body: l.featureExportBody,
              ),
            ),
            SizedBox(
              width: width,
              child: _FeatureCard(
                icon: Icons.lock_outline_rounded,
                title: l.featurePrivate,
                body: l.featurePrivateBody,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _FeatureCard extends StatelessWidget {
  const _FeatureCard({
    required this.icon,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final NaraPalette palette = context.palette;
    final L10n l = context.l10n;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: palette.ink.withValues(alpha: 0.06)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: 38,
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: palette.gold.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 20, color: palette.gold),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            style: TextStyle(
              fontFamily: l.isMyanmar ? kMyanmarFont : null,
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: palette.ink,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            body,
            style: TextStyle(
              fontFamily: l.isMyanmar ? kMyanmarFont : null,
              fontSize: 12.5,
              height: 1.65,
              color: palette.muted,
            ),
          ),
        ],
      ),
    );
  }
}

class _Steps extends StatelessWidget {
  const _Steps({required this.l});

  final L10n l;

  @override
  Widget build(BuildContext context) {
    final NaraPalette palette = context.palette;
    final List<String> steps = <String>[l.stepRegister, l.stepCode, l.stepUse];
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: palette.goldSoft.withValues(alpha: 0.42),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: palette.gold.withValues(alpha: 0.28)),
      ),
      child: Row(
        children: <Widget>[
          for (int i = 0; i < steps.length; i++) ...<Widget>[
            if (i > 0)
              Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: palette.gold.withValues(alpha: 0.8),
              ),
            Expanded(
              child: Column(
                children: <Widget>[
                  Container(
                    width: 26,
                    height: 26,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: palette.teal,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '${i + 1}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: palette.onTeal,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    steps[i],
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: l.isMyanmar ? kMyanmarFont : null,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: palette.ink,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({required this.l});

  final L10n l;

  @override
  Widget build(BuildContext context) {
    final NaraPalette palette = context.palette;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        Icon(Icons.offline_bolt_outlined, size: 14, color: palette.muted),
        const SizedBox(width: 6),
        Text(
          l.builtWith,
          style: TextStyle(fontSize: 10.5, color: palette.muted),
        ),
      ],
    );
  }
}
