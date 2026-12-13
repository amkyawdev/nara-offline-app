import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:nara_tts/app/palette.dart';
import 'package:nara_tts/app/theme.dart';
import 'package:nara_tts/core/settings/app_settings.dart';
import 'package:nara_tts/core/settings/app_strings.dart';
import 'package:nara_tts/features/auth/providers/activation_controller.dart';

/// Plans, KBZPay details and the Telegram payment flow.
class PaymentPage extends StatelessWidget {
  const PaymentPage({super.key, required this.activation});

  final ActivationController activation;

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
          l.paymentPage,
          style: TextStyle(
            fontFamily: l.isMyanmar ? kMyanmarFont : null,
            fontSize: 19,
          ),
        ),
      ),
      body: AnimatedBuilder(
        animation: activation,
        builder: (BuildContext context, Widget? _) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 32),
            children: <Widget>[
              _StatusCard(p: p, l: l, activation: activation),
              const SizedBox(height: 14),
              _Card(
                p: p,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    _title(l, l.paymentPlans),
                    const SizedBox(height: 8),
                    for (final String plan in <String>['1m', '3m', '6m'])
                      _PlanRow(
                        p: p,
                        l: l,
                        label: _planLabel(plan),
                        selected: activation.plan == plan,
                        onTap: () => _openBot(context, activation),
                      ),
                    const SizedBox(height: 6),
                    Text(
                      l.adminSetsAmount,
                      style: TextStyle(
                        fontFamily: l.isMyanmar ? kMyanmarFont : null,
                        fontSize: 11.5,
                        color: p.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              _Card(
                p: p,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    _title(l, l.paymentTitle),
                    const SizedBox(height: 8),
                    _InfoRow(label: 'KBZPay', value: l.paymentKpay),
                    _InfoRow(
                      label: l.paymentAccountName,
                      value: l.paymentName,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      l.paymentNote,
                      style: TextStyle(
                        fontFamily: l.isMyanmar ? kMyanmarFont : null,
                        fontSize: 12,
                        color: p.gold,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      l.paymentPageHint,
                      style: TextStyle(
                        fontFamily: l.isMyanmar ? kMyanmarFont : null,
                        fontSize: 12,
                        height: 1.7,
                        color: p.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  FilledButton.icon(
                    onPressed: () => _openBot(context, activation),
                    icon: const Icon(Icons.send_rounded, size: 18),
                    label: Text(l.paymentBot),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _copyUserId(context, l),
                    icon: const Icon(Icons.copy_rounded, size: 18),
                    label: Text(l.copyUserId),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => activation.restore(),
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: Text(l.refresh),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  String _planLabel(String plan) => switch (plan) {
        '1m' => '၁ လ · 3,000 Ks',
        '3m' => '၃ လ · 5,000 Ks',
        '6m' => '၆ လ · 25,000 Ks',
        _ => plan,
      };

  Future<void> _openBot(
    BuildContext context,
    ActivationController activation,
  ) async {
    await activation.openBot();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(context.l10n.paymentPageHint)),
    );
  }

  Future<void> _copyUserId(BuildContext context, L10n l) async {
    final int? id = activation.userId;
    if (id == null) return;
    await Clipboard.setData(ClipboardData(text: '$id'));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('${l.userIdCopied}: #$id')));
  }

  Widget _title(L10n l, String text) => Text(
        text,
        style: TextStyle(
          fontFamily: l.isMyanmar ? kMyanmarFont : null,
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
      );
}

Future<void> showPaymentDialog(
  BuildContext context,
  ActivationController activation, {
  String? message,
}) async {
  final L10n l = context.l10n;
  final NaraPalette p = context.palette;
  await showDialog<void>(
    context: context,
    builder: (BuildContext context) => AlertDialog(
      title: Text(
        activation.trialExpired ? l.trialEnded : l.paymentRequired,
        style: TextStyle(fontFamily: l.isMyanmar ? kMyanmarFont : null),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (message != null) ...<Widget>[
            Text(
              message,
              style: TextStyle(
                fontFamily: l.isMyanmar ? kMyanmarFont : null,
                height: 1.6,
              ),
            ),
            const SizedBox(height: 8),
          ],
          Text(
            'KBZPay: ${l.paymentKpay}\n${l.paymentAccountName}: ${l.paymentName}\n'
            '${l.paymentNote}',
            style: TextStyle(
              fontFamily: l.isMyanmar ? kMyanmarFont : null,
              fontSize: 12.5,
              height: 1.7,
              color: p.muted,
            ),
          ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.close),
        ),
        OutlinedButton(
          onPressed: () {
            Navigator.pop(context);
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => PaymentPage(activation: activation),
              ),
            );
          },
          child: Text(l.paymentPage),
        ),
        FilledButton(
          onPressed: () {
            Navigator.pop(context);
            activation.openBot();
          },
          child: Text(l.paymentNow),
        ),
      ],
    ),
  );
}

String _formatAmount(int value) => value.toString().replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
      (Match match) => '${match[1]},',
    );

class _StatusCard extends StatelessWidget {
  const _StatusCard({
    required this.p,
    required this.l,
    required this.activation,
  });

  final NaraPalette p;
  final L10n l;
  final ActivationController activation;

  @override
  Widget build(BuildContext context) {
    final bool paid =
        activation.isPaymentApproved && !activation.paymentLocked;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: paid
              ? <Color>[p.tealDeep, p.teal]
              : <Color>[p.goldSoft, p.card],
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: p.gold.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            paid ? l.premiumUnlimited : l.trialEnded,
            style: TextStyle(
              fontFamily: l.isMyanmar ? kMyanmarFont : null,
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: paid ? p.onTeal : p.tealDeep,
            ),
          ),
          const SizedBox(height: 8),
          _InfoRow(label: l.currentPlan, value: activation.planLabel),
          _InfoRow(
            label: l.paymentAmount,
            value: activation.amount == null
                ? '—'
                : '${_formatAmount(activation.amount!)} MMK',
          ),
          _InfoRow(
            label: l.paymentToken,
            value: activation.paymentToken ?? '—',
          ),
          _InfoRow(label: l.expiry, value: activation.expiryLabel),
          _InfoRow(
            label: l.daysLeft,
            value: activation.daysLeft == null ? '—' : '${activation.daysLeft}',
          ),
          if (!paid && activation.trialExpires != null)
            _InfoRow(
              label: l.trialDays,
              value: '${activation.trialDaysLeft ?? 0}',
            ),
        ],
      ),
    );
  }
}

class _PlanRow extends StatelessWidget {
  const _PlanRow({
    required this.p,
    required this.l,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final NaraPalette p;
  final L10n l;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: selected ? p.teal.withValues(alpha: 0.12) : p.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? p.teal : p.ink.withValues(alpha: 0.1),
          ),
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontFamily: l.isMyanmar ? kMyanmarFont : null,
                  fontWeight: FontWeight.w700,
                  color: p.ink,
                ),
              ),
            ),
            Icon(
              selected ? Icons.check_circle_rounded : Icons.chevron_right_rounded,
              color: selected ? p.teal : p.muted,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              label,
              style: TextStyle(fontSize: 12, color: p.muted),
            ),
          ),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: p.ink,
              ),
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
