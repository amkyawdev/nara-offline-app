import 'package:material_ui/material_ui.dart';

import 'package:nara_tts/app/palette.dart';
import 'package:nara_tts/app/theme.dart';
import 'package:nara_tts/core/settings/app_settings.dart';
import 'package:nara_tts/core/settings/app_strings.dart';
import 'package:nara_tts/features/auth/pages/register_page.dart';
import 'package:nara_tts/features/auth/providers/activation_controller.dart';
import 'package:nara_tts/features/payment/payment_page.dart';
import 'package:nara_tts/app/pixel_ui.dart';

/// Account, license and device-lock status for the signed-in user.
class AccountPage extends StatelessWidget {
  const AccountPage({super.key, required this.controller});

  final ActivationController controller;

  void _openRegister(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RegisterPage(controller: controller),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: p.cream,
        foregroundColor: p.ink,
        elevation: 0,
        title: Text(
          l.accountTitle,
          style: TextStyle(
            fontFamily: l.isMyanmar ? kMyanmarFont : null,
            fontSize: 19,
          ),
        ),
      ),
      body: AnimatedBuilder(
        animation: controller,
        builder: (BuildContext context, Widget? _) {
          final bool active = controller.stage == ActivationStage.active;
          return ListView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 32),
            children: <Widget>[
              if (controller.deviceLocked) ...<Widget>[
                _Banner(
                  p: p,
                  icon: Icons.lock_outline_rounded,
                  title: l.deviceLockedTitle,
                  body: l.deviceLockedBody,
                  color: p.gold,
                ),
                const SizedBox(height: 14),
              ],
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: <Color>[p.tealDeep, p.teal]),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      l.appName,
                      style: TextStyle(
                        fontFamily: l.isMyanmar ? kMyanmarFont : null,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: p.onTeal,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      active ? l.active : l.noActiveAccount,
                      style: TextStyle(
                        fontFamily: l.isMyanmar ? kMyanmarFont : null,
                        fontSize: 12,
                        color: p.onTeal.withValues(alpha: 0.8),
                      ),
                    ),
                    if (active && controller.email.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 12),
                      Text(
                        controller.email,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: p.onTeal,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),
              if (active)
                _Card(
                  p: p,
                  child: Column(
                    children: <Widget>[
                      _InfoRow(
                        p: p,
                        label: l.userId,
                        value: controller.userId == null
                            ? '—'
                            : '#${controller.userId}',
                      ),
                      _InfoRow(p: p, label: l.plan, value: controller.planLabel),
                      _InfoRow(
                        p: p,
                        label: l.expiry,
                        value: controller.expiryLabel,
                      ),
                      _InfoRow(
                        p: p,
                        label: l.daysLeft,
                        value: controller.daysLeft == null
                            ? '—'
                            : '${controller.daysLeft}',
                      ),
                      _InfoRow(
                        p: p,
                        label: l.subscription,
                        value: controller.subscriptionStatus ?? '—',
                      ),
                      _InfoRow(
                        p: p,
                        label: l.payment,
                        value: controller.paymentStatus ?? '—',
                      ),
                    ],
                  ),
                )
              else
                _Card(
                  p: p,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Text(
                        l.noActiveAccount,
                        style: TextStyle(
                          fontFamily: l.isMyanmar ? kMyanmarFont : null,
                          fontSize: 13,
                          height: 1.6,
                          color: p.muted,
                        ),
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: controller.deviceLocked
                            ? null
                            : () => _openRegister(context),
                        icon: const PixelIcon(Icons.person_add_alt_1_rounded, size: 18),
                        label: Text(l.registerNow),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  OutlinedButton.icon(
                    onPressed: () => controller.restore(),
                    icon: const PixelIcon(Icons.refresh_rounded, size: 18),
                    label: Text(l.refresh),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => PaymentPage(activation: controller),
                      ),
                    ),
                    icon: const PixelIcon(Icons.payment_rounded, size: 18),
                    label: Text(l.paymentPage),
                  ),
                  OutlinedButton.icon(
                    onPressed: controller.connectAdmin,
                    icon: const PixelIcon(Icons.support_agent_rounded, size: 18),
                    label: Text(l.connectAdmin),
                  ),
                  if (active)
                    OutlinedButton.icon(
                      onPressed: () => _confirmSignOut(context, p, l),
                      icon: const PixelIcon(Icons.logout_rounded, size: 18),
                      label: Text(l.signOut),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _confirmSignOut(
    BuildContext context,
    NaraPalette p,
    L10n l,
  ) async {
    final bool? yes = await showDialog<bool>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.70),
      builder: (BuildContext context) => AlertDialog(
        title: Text(
          l.signOutTitle,
          style: TextStyle(fontFamily: l.isMyanmar ? kMyanmarFont : null),
        ),
        content: Text(
          l.signOutBody,
          style: TextStyle(
            fontFamily: l.isMyanmar ? kMyanmarFont : null,
            height: 1.6,
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l.signOut),
          ),
        ],
      ),
    );
    if (yes == true) {
      await controller.signOut();
      if (context.mounted) Navigator.of(context).pop();
    }
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.p, required this.label, required this.value});

  final NaraPalette p;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              label,
              style: TextStyle(fontSize: 12.5, color: p.muted),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: p.ink,
            ),
          ),
        ],
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({
    required this.p,
    required this.icon,
    required this.title,
    required this.body,
    required this.color,
  });

  final NaraPalette p;
  final IconData icon;
  final String title;
  final String body;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final L10n l = context.l10n;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(icon, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  style: TextStyle(
                    fontFamily: l.isMyanmar ? kMyanmarFont : null,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  body,
                  style: TextStyle(
                    fontFamily: l.isMyanmar ? kMyanmarFont : null,
                    fontSize: 12,
                    height: 1.6,
                    color: p.ink,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.p, required this.child});

  final NaraPalette p;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: p.ink.withValues(alpha: 0.06)),
      ),
      child: child,
    );
  }
}
