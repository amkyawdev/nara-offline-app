import 'package:material_ui/material_ui.dart';

import 'package:nara_tts/app/palette.dart';
import 'package:nara_tts/app/theme.dart';
import 'package:nara_tts/core/settings/app_settings.dart';
import 'package:nara_tts/core/settings/app_strings.dart';
import 'package:nara_tts/features/auth/providers/activation_controller.dart';
import 'package:nara_tts/features/payment/payment_page.dart';
import 'package:nara_tts/app/pixel_ui.dart';

/// Blocks the whole page with a payment prompt when the trial/subscription
/// has ended. Paid users pass through unchanged.
class PaymentLock extends StatelessWidget {
  const PaymentLock({
    super.key,
    required this.activation,
    required this.child,
  });

  final ActivationController activation;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: activation,
      builder: (BuildContext context, Widget? _) {
        if (!activation.paymentLocked) return child;
        return Stack(
          children: <Widget>[
            Positioned.fill(child: AbsorbPointer(child: child)),
            Positioned.fill(
              child: ColoredBox(
                color: Colors.black.withValues(alpha: 0.55),
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: PaymentLockCard(activation: activation),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class PaymentLockCard extends StatelessWidget {
  const PaymentLockCard({super.key, required this.activation});

  final ActivationController activation;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    return Container(
      constraints: const BoxConstraints(maxWidth: 460),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: p.gold.withValues(alpha: 0.45)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.lock_outline_rounded, color: p.gold),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  activation.trialExpired ? l.trialEnded : l.paymentRequired,
                  style: TextStyle(
                    fontFamily: l.isMyanmar ? kMyanmarFont : null,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: p.tealDeep,
                  ),
                ),
              ),
            ],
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
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: p.goldSoft.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              'KBZPay: ${l.paymentKpay}\n'
              '${l.paymentAccountName}: ${l.paymentName}\n'
              '${l.paymentNote}',
              style: TextStyle(
                fontFamily: l.isMyanmar ? kMyanmarFont : null,
                fontSize: 12.5,
                height: 1.7,
                color: p.ink,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              FilledButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => PaymentPage(activation: activation),
                  ),
                ),
                icon: const PixelIcon(Icons.payment_rounded, size: 18),
                label: Text(l.paymentNow),
              ),
              OutlinedButton.icon(
                onPressed: activation.openBot,
                icon: const PixelIcon(Icons.send_rounded, size: 18),
                label: Text(l.paymentBot),
              ),
              OutlinedButton.icon(
                onPressed: activation.restore,
                icon: const PixelIcon(Icons.refresh_rounded, size: 18),
                label: Text(l.refresh),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
