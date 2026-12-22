import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:nara_tts/app/palette.dart';
import 'package:nara_tts/app/theme.dart';
import 'package:nara_tts/core/settings/app_settings.dart';
import 'package:nara_tts/core/settings/app_strings.dart';
import 'package:nara_tts/features/auth/providers/activation_controller.dart';
import 'package:nara_tts/features/auth/services/google_auth_service.dart';
import 'package:nara_tts/app/pixel_ui.dart';

/// Registration gate: e-mail → admin approval → 6-digit code → app unlocked.
class RegisterPage extends StatefulWidget {
  const RegisterPage({
    super.key,
    required this.controller,
    this.prefillEmail,
  });

  final ActivationController controller;
  final String? prefillEmail;

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();
  final TextEditingController _code = TextEditingController();
  bool _loginMode = false;
  bool _obscure = true;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_sync);
    final String? prefill = widget.prefillEmail;
    if (prefill != null && prefill.trim().isNotEmpty) {
      _email.text = prefill.trim();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _register();
      });
    }
  }

  void _sync() {
    if (!mounted) return;
    if (widget.controller.stage == ActivationStage.active) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        Navigator.of(context).popUntil((Route<dynamic> route) => route.isFirst);
      });
    }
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
    _password.dispose();
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ActivationController controller = widget.controller;
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    final bool awaitingCode =
        controller.stage == ActivationStage.awaitingCode;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 40),
              children: <Widget>[
                _TopBar(l: l),
                const SizedBox(height: 16),
                _Header(l: l),
                const SizedBox(height: 16),
                _StepIndicator(
                  l: l,
                  activeStep: awaitingCode ? 2 : 1,
                ),
                const SizedBox(height: 16),
                if (controller.deviceLocked) ...<Widget>[
                  _LockNotice(l: l, controller: controller),
                  const SizedBox(height: 14),
                ],
                if (!awaitingCode)
                  _Card(
                    icon: Icons.alternate_email_rounded,
                    title: l.stepOneRegister,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        TextField(
                          controller: _email,
                          keyboardType: TextInputType.emailAddress,
                          autocorrect: false,
                          enabled: !controller.busy,
                          style: TextStyle(
                            fontFamily: l.isMyanmar ? kMyanmarFont : null,
                            fontSize: 16,
                            color: p.ink,
                          ),
                          decoration: InputDecoration(
                            labelText: l.emailLabel,
                            hintText: l.emailHint,
                            prefixIcon: const Icon(Icons.alternate_email),
                            border: const OutlineInputBorder(),
                          ),
                          onSubmitted: (_) => _register(),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          l.emailNote,
                          style: TextStyle(
                            fontFamily: l.isMyanmar ? kMyanmarFont : null,
                            fontSize: 12,
                            height: 1.7,
                            color: p.muted,
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _password,
                          obscureText: _obscure,
                          autocorrect: false,
                          enabled: !controller.busy,
                          style: TextStyle(
                            fontFamily: l.isMyanmar ? kMyanmarFont : null,
                            fontSize: 16,
                            color: p.ink,
                          ),
                          decoration: InputDecoration(
                            labelText: 'Password',
                            hintText: 'အနည်းဆုံး ၆ လုံး',
                            prefixIcon: const Icon(Icons.lock_outline_rounded),
                            suffixIcon: IconButton(
                              onPressed: () => setState(() => _obscure = !_obscure),
                              icon: PixelIcon(
                                _obscure
                                    ? Icons.visibility_off_outlined
                                    : Icons.visibility_outlined,
                              ),
                            ),
                            border: const OutlineInputBorder(),
                          ),
                          onSubmitted: (_) => _loginMode ? _login() : _register(),
                        ),
                        const SizedBox(height: 14),
                        _PrimaryButton(
                          label: _loginMode ? 'ဝင်မည် (Login)' : 'မှတ်ပုံတင်မည် (Register)',
                          busy: controller.busy,
                          onPressed: _loginMode ? _login : _register,
                        ),
                        const SizedBox(height: 4),
                        TextButton(
                          onPressed: controller.busy
                              ? null
                              : () => setState(() => _loginMode = !_loginMode),
                          child: Text(
                            _loginMode
                                ? 'အကောင့်အသစ် ဖွင့်မည်'
                                : 'အကောင့်ရှိပြီးသားလား? ဝင်မည်',
                          ),
                        ),
                        TextButton(
                          onPressed: controller.busy ? null : _forgotPassword,
                          child: const Text('Password မေ့ပြီလား?'),
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: controller.busy ? null : _googleRegister,
                          icon: const PixelIcon(Icons.account_circle_outlined, size: 18),
                          label: Text(l.continueWithGoogle),
                        ),
                      ],
                    ),
                  )
                else ...<Widget>[
                  _AdminCard(l: l, controller: controller),
                  const SizedBox(height: 14),
                  _Card(
                    icon: Icons.pin_outlined,
                    title: l.stepTwoCode,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        TextField(
                          controller: _code,
                          keyboardType: TextInputType.number,
                          maxLength: 6,
                          enabled: !controller.busy,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: kMyanmarFont,
                            color: p.ink,
                            fontSize: 30,
                            letterSpacing: 10,
                          ),
                          inputFormatters: <TextInputFormatter>[
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          decoration: InputDecoration(
                            labelText: l.codeLabel,
                            hintText: '••••••',
                            border: const OutlineInputBorder(),
                            counterText: '',
                          ),
                          onSubmitted: (_) => _verify(),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${l.registeredEmail} — ${controller.email}',
                          style: TextStyle(
                            fontFamily: l.isMyanmar ? kMyanmarFont : null,
                            fontSize: 12,
                            height: 1.7,
                            color: p.muted,
                          ),
                        ),
                        if (controller.userId != null) ...<Widget>[
                          const SizedBox(height: 4),
                          Text(
                            '${l.userId}: #${controller.userId}',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: p.teal,
                            ),
                          ),
                          Text(
                            l.userIdNote,
                            style: TextStyle(
                              fontFamily: l.isMyanmar ? kMyanmarFont : null,
                              fontSize: 11.5,
                              height: 1.6,
                              color: p.muted,
                            ),
                          ),
                        ],
                        const SizedBox(height: 14),
                        _PrimaryButton(
                          label: l.verifyButton,
                          busy: controller.busy,
                          onPressed: _verify,
                        ),
                        const SizedBox(height: 6),
                        TextButton(
                          onPressed: controller.busy
                              ? null
                              : widget.controller.backToForm,
                          child: Text(l.editEmail),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    Icon(Icons.offline_bolt_outlined,
                        size: 14, color: p.muted),
                    const SizedBox(width: 6),
                    Text(
                      l.builtWith,
                      style: TextStyle(fontSize: 10.5, color: p.muted),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _register() {
    FocusScope.of(context).unfocus();
    widget.controller.register(_email.text, _password.text);
  }

  void _login() {
    FocusScope.of(context).unfocus();
    widget.controller.login(_email.text, _password.text);
  }

  Future<void> _forgotPassword() async {
    final TextEditingController next = TextEditingController();
    final String? value = await showDialog<String>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.70),
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('Password မေ့ပြီလား?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text(
              'အပေါ်က Gmail ဖြင့် တောင်းဆိုပါမည်။ Password အသစ် ရိုက်ပါ။ '
              'Admin အတည်ပြုပြီးမှ အသုံးဝင်ပါမည်။',
            ),
            const SizedBox(height: 10),
            TextField(
              controller: next,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Password အသစ်',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('မလုပ်တော့'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, next.text),
            child: const Text('တောင်းဆိုမည်'),
          ),
        ],
      ),
    );
    next.dispose();
    if (value == null) return;
    widget.controller.requestPasswordReset(_email.text, value);
  }

  Future<void> _googleRegister() async {
    try {
      final String? email = await GoogleAuthService().signInEmail();
      if (email == null || !mounted) return;
      _email.text = email;
      _register();
    } on Object catch (exception) {
      if (!mounted) return;
      final String text = '$exception';
      final String message = text.contains('10') ||
              text.toLowerCase().contains('developer_error')
          ? context.l10n.googleSignInNeedsAndroidClient
          : '${context.l10n.googleSignInFailed}: $exception';
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  void _verify() {
    FocusScope.of(context).unfocus();
    widget.controller.verify(_code.text);
  }
}

class _LockNotice extends StatelessWidget {
  const _LockNotice({required this.l, required this.controller});

  final L10n l;
  final ActivationController controller;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: p.goldSoft.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: p.gold.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.lock_outline_rounded, color: p.gold),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l.deviceLockedTitle,
                  style: TextStyle(
                    fontFamily: l.isMyanmar ? kMyanmarFont : null,
                    fontWeight: FontWeight.w800,
                    color: p.tealDeep,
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
              color: p.ink,
            ),
          ),
          const SizedBox(height: 6),
          TextButton.icon(
            onPressed: controller.connectAdmin,
            icon: const PixelIcon(Icons.support_agent_rounded, size: 18),
            label: Text(l.connectAdmin),
          ),
        ],
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.l});

  final L10n l;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    return Row(
      children: <Widget>[
        if (Navigator.of(context).canPop())
          IconButton(
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const PixelIcon(Icons.arrow_back_rounded),
            tooltip: l.back,
          )
        else
          const SizedBox(width: 48),
        Expanded(
          child: Text(
            l.registerTitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: l.isMyanmar ? kMyanmarFont : null,
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: p.ink,
            ),
          ),
        ),
        OutlinedButton(
          onPressed: () => context.appSettings.toggleLanguage(),
          style: OutlinedButton.styleFrom(
            foregroundColor: p.teal,
            side: BorderSide(color: p.teal.withValues(alpha: 0.25)),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: Text(l.isMyanmar ? 'EN' : 'မြန်မာ'),
        ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.l});

  final L10n l;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[p.teal, p.tealDeep],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.asset(
                  'assets/branding/favicon.png',
                  width: 40,
                  height: 40,
                  fit: BoxFit.cover,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  l.appName,
                  style: TextStyle(
                    fontFamily: l.isMyanmar ? kMyanmarFont : null,
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    color: p.onTeal,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            l.registerSubtitle,
            style: TextStyle(
              fontFamily: l.isMyanmar ? kMyanmarFont : null,
              fontSize: 13.5,
              height: 1.7,
              color: p.gold,
            ),
          ),
        ],
      ),
    );
  }
}

class _StepIndicator extends StatelessWidget {
  const _StepIndicator({required this.l, required this.activeStep});

  final L10n l;
  final int activeStep;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    return Row(
      children: <Widget>[
        _StepChip(
          index: 1,
          label: l.stepRegister,
          active: activeStep >= 1,
        ),
        Expanded(
          child: Container(
            height: 1.5,
            margin: const EdgeInsets.symmetric(horizontal: 8),
            color: activeStep >= 2
                ? p.gold
                : p.ink.withValues(alpha: 0.10),
          ),
        ),
        _StepChip(
          index: 2,
          label: l.stepCode,
          active: activeStep >= 2,
        ),
      ],
    );
  }
}

class _StepChip extends StatelessWidget {
  const _StepChip({
    required this.index,
    required this.label,
    required this.active,
  });

  final int index;
  final String label;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          width: 24,
          height: 24,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active ? p.gold : p.ink.withValues(alpha: 0.08),
            shape: BoxShape.circle,
          ),
          child: Text(
            '$index',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: active ? p.tealDeep : p.muted,
            ),
          ),
        ),
        const SizedBox(width: 7),
        Text(
          label,
          style: TextStyle(
            fontFamily: l.isMyanmar ? kMyanmarFont : null,
            fontSize: 11.5,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            color: active ? p.ink : p.muted,
          ),
        ),
      ],
    );
  }
}

class _AdminCard extends StatelessWidget {
  const _AdminCard({required this.l, required this.controller});

  final L10n l;
  final ActivationController controller;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      decoration: BoxDecoration(
        color: p.goldSoft.withValues(alpha: 0.42),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: p.gold.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.vpn_key_outlined, color: p.gold, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l.awaitingAdmin,
                  style: TextStyle(
                    fontFamily: l.isMyanmar ? kMyanmarFont : null,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: p.ink,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            l.awaitingAdminBody,
            style: TextStyle(
              fontFamily: l.isMyanmar ? kMyanmarFont : null,
              fontSize: 12.5,
              height: 1.75,
              color: p.muted,
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () async {
              final bool opened = await controller.connectAdmin();
              if (!opened && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(l.adminHandle)),
                );
              }
            },
            icon: const PixelIcon(Icons.chat_bubble_outline, size: 18),
            label: Text(l.connectAdmin),
            style: FilledButton.styleFrom(
              backgroundColor: p.teal,
              foregroundColor: p.onTeal,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(13),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({
    required this.icon,
    required this.title,
    required this.child,
  });

  final IconData icon;
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: p.ink.withValues(alpha: 0.07)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(icon, size: 18, color: p.gold),
              const SizedBox(width: 8),
              Text(
                title,
                style: TextStyle(
                  fontFamily: l.isMyanmar ? kMyanmarFont : null,
                  fontWeight: FontWeight.w700,
                  fontSize: 14.5,
                  color: p.ink,
                ),
              ),
            ],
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
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    return SizedBox(
      height: 50,
      child: FilledButton(
        onPressed: busy ? null : onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: p.teal,
          foregroundColor: p.onTeal,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        child: busy
            ? SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2.4,
                  color: p.onTeal,
                ),
              )
            : Text(
                label,
                style: TextStyle(
                  fontFamily: l.isMyanmar ? kMyanmarFont : null,
                  color: p.onTeal,
                  fontSize: 16,
                  height: 1.2,
                  fontWeight: FontWeight.w600,
                ),
              ),
      ),
    );
  }
}
