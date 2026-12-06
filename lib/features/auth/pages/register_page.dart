import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:nara_tts/app/theme.dart';
import 'package:nara_tts/features/auth/providers/activation_controller.dart';

/// Registration gate: e-mail → admin approval → 6-digit code → app unlocked.
class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key, required this.controller});

  final ActivationController controller;

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final TextEditingController _email = TextEditingController();
  final TextEditingController _code = TextEditingController();

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_sync);
  }

  void _sync() {
    if (!mounted) return;
    final String? message =
        widget.controller.error ?? widget.controller.notice;
    if (message != null) {
      widget.controller.consumeNotice();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(message)));
      });
    }
    setState(() {});
  }

  @override
  void dispose() {
    widget.controller.removeListener(_sync);
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ActivationController controller = widget.controller;
    final bool awaitingCode =
        controller.stage == ActivationStage.awaitingCode;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 20, 18, 40),
              children: <Widget>[
                const _Header(),
                const SizedBox(height: 18),
                if (!awaitingCode)
                  _Card(
                    title: '၁။ အီးမေးလ် ဖြင့် မှတ်ပုံတင်ပါ',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        TextField(
                          controller: _email,
                          keyboardType: TextInputType.emailAddress,
                          autocorrect: false,
                          enabled: !controller.busy,
                          style: kBurmeseBody.copyWith(fontSize: 16),
                          decoration: const InputDecoration(
                            labelText: 'အီးမေးလ် (Gmail)',
                            hintText: 'example@gmail.com',
                            prefixIcon: Icon(Icons.alternate_email),
                            border: OutlineInputBorder(),
                          ),
                          onSubmitted: (_) => _register(),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'အတု/ယာယီ အီးမေးလ် လက်မခံပါ။ လိပ်စာကို MX ဖြင့် စစ်ဆေးပါသည်။',
                          style: kLabelSmall.copyWith(height: 1.7),
                        ),
                        const SizedBox(height: 14),
                        _PrimaryButton(
                          label: 'မှတ်ပုံတင်မည်',
                          busy: controller.busy,
                          onPressed: _register,
                        ),
                      ],
                    ),
                  )
                else ...<Widget>[
                  _AdminCard(controller: controller),
                  const SizedBox(height: 14),
                  _Card(
                    title: '၂။ Admin ပေးသော Code ထည့်ပါ',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        TextField(
                          controller: _code,
                          keyboardType: TextInputType.number,
                          maxLength: 6,
                          enabled: !controller.busy,
                          textAlign: TextAlign.center,
                          style: kBurmeseTitle.copyWith(
                            color: kInk,
                            fontSize: 30,
                            letterSpacing: 10,
                          ),
                          inputFormatters: <TextInputFormatter>[
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          decoration: const InputDecoration(
                            labelText: 'Code 6 လုံး',
                            hintText: '••••••',
                            border: OutlineInputBorder(),
                            counterText: '',
                          ),
                          onSubmitted: (_) => _verify(),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'မှတ်ပုံတင်ထားသော အီးမေးလ် — ${controller.email}',
                          style: kLabelSmall.copyWith(height: 1.7),
                        ),
                        const SizedBox(height: 14),
                        _PrimaryButton(
                          label: 'အတည်ပြုမည်',
                          busy: controller.busy,
                          onPressed: _verify,
                        ),
                        const SizedBox(height: 6),
                        TextButton(
                          onPressed: controller.busy
                              ? null
                              : widget.controller.backToForm,
                          child: const Text('အီးမေးလ် ပြန်ပြင်မည်'),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _register() {
    FocusScope.of(context).unfocus();
    widget.controller.register(_email.text);
  }

  void _verify() {
    FocusScope.of(context).unfocus();
    widget.controller.verify(_code.text);
  }
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[kTeal, kTealDeep],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('နာရာ စကားပြော', style: kBurmeseTitle),
          const SizedBox(height: 6),
          Text(
            'အသုံးပြုရန် မှတ်ပုံတင်ရန် လိုအပ်ပါသည်',
            style: kBurmeseBody.copyWith(
              color: kGoldSoft,
              fontSize: 15,
            ),
          ),
        ],
      ),
    );
  }
}

class _AdminCard extends StatelessWidget {
  const _AdminCard({required this.controller});

  final ActivationController controller;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
      decoration: BoxDecoration(
        color: kGoldSoft.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: kGold.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Icon(Icons.vpn_key_outlined, color: kGold, size: 20),
              const SizedBox(width: 8),
              Text(
                'Code 6 လုံးကို ရယူရန် Admin ကို ဆက်သွယ်ပါ',
                style: kBurmeseBody.copyWith(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'မှတ်ပုံတင်မှု Bot သို့ ရောက်ရှိပါပြီ။ Admin က အတည်ပြုပြီးလျှင် Code ကို ပေးပို့ပါမည်။',
            style: kBurmeseBody.copyWith(fontSize: 14, height: 1.8),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () async {
              final bool opened = await controller.connectAdmin();
              if (!opened && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('TikTok ကို ဖွင့်မရပါ။ @amkyaw.dev.1 ကို ရှာပါ။'),
                  ),
                );
              }
            },
            icon: const Icon(Icons.chat_bubble_outline, size: 18),
            label: const Text('Connect Admin'),
            style: FilledButton.styleFrom(
              backgroundColor: kTeal,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            ),
          ),
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
      decoration: BoxDecoration(
        color: kCard,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: kInk.withValues(alpha: 0.07)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            title,
            style: kBurmeseBody.copyWith(
              fontWeight: FontWeight.w600,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _PrimaryButton extends StatelessWidget {
  const _PrimaryButton({
    required this.label,
    required this.busy,
    required this.onPressed,
  });

  final String label;
  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 50,
      child: FilledButton(
        onPressed: busy ? null : onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: kTeal,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        child: busy
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2.4,
                  color: Colors.white,
                ),
              )
            : Text(
                label,
                style: kBurmeseBody.copyWith(
                  color: Colors.white,
                  fontSize: 16,
                  height: 1.2,
                  fontWeight: FontWeight.w600,
                ),
              ),
      ),
    );
  }
}
