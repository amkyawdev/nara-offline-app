import 'package:material_ui/material_ui.dart';

import 'package:nara_tts/app/palette.dart';
import 'package:nara_tts/app/ui.dart';
import 'package:nara_tts/app/theme.dart';
import 'package:nara_tts/app/version.dart';
import 'package:nara_tts/core/platform/platform_bridge.dart';
import 'package:nara_tts/core/quota/quota_service.dart';
import 'package:nara_tts/core/settings/app_settings.dart';
import 'package:nara_tts/core/settings/app_strings.dart';
import 'package:nara_tts/features/auth/providers/activation_controller.dart';
import 'package:nara_tts/features/payment/payment_page.dart';
import 'package:nara_tts/features/docs/docs_page.dart';
import 'package:nara_tts/features/tts/providers/tts_provider.dart';
import 'package:nara_tts/features/update/update_page.dart';
import 'package:nara_tts/features/voices/voice_page.dart';
import 'package:nara_tts/app/pixel_ui.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    required this.activation,
    required this.studio,
    required this.quota,
  });

  final ActivationController activation;
  final StudioController studio;
  final QuotaService quota;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  static const String adminUrl = 'https://www.tiktok.com/@amkyaw.dev.1';

  final PlatformBridge _bridge = const PlatformBridge();
  final TextEditingController _geminiCtrl = TextEditingController();
  bool _obscureGemini = true;
  bool? _storageGranted;

  @override
  void initState() {
    super.initState();
    widget.activation.addListener(_sync);
    widget.studio.addListener(_sync);
    widget.quota.addListener(_sync);
    _refreshStorage();
  }

  @override
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_geminiCtrl.text.isEmpty) {
      _geminiCtrl.text = context.appSettings.geminiKey;
    }
  }

  /// Never show a full email; keep the domain for recognition.
  String _maskEmail(String email) {
    if (email.isEmpty) return '';
    final int at = email.indexOf('@');
    if (at <= 0) return '${email[0]}***';
    return '${email[0]}***${email.substring(at)}';
  }

  /// Identifiers are shown as a short prefix only (security phase 5.3).
  String _maskId(int id) {
    final String value = id.toString();
    return value.length <= 6 ? value : '${value.substring(0, 6)}…';
  }

  Future<void> _saveGeminiKey() async {
    await context.appSettings.setGeminiKey(_geminiCtrl.text);
    if (!mounted) return;
    setState(() => _obscureGemini = true);
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(context.l10n.geminiSavedSnack)));
  }

  void dispose() {
    _geminiCtrl.dispose();
    widget.activation.removeListener(_sync);
    widget.studio.removeListener(_sync);
    widget.quota.removeListener(_sync);
    super.dispose();
  }

  void _sync() {
    if (mounted) setState(() {});
  }

  Future<void> _refreshStorage() async {
    final bool granted = await _bridge.storagePermissionGranted();
    if (mounted) setState(() => _storageGranted = granted);
  }

  Future<void> _requestStorage() async {
    final bool granted = await _bridge.requestStoragePermission();
    if (!mounted) return;
    setState(() => _storageGranted = granted);
    if (!granted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.storagePermissionNote)),
      );
    }
  }

  Future<void> _openVoices() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => VoicesScreen(controller: widget.studio),
      ),
    );
  }

  Future<void> _openDocs() async {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const DocsPage()));
  }

  Widget _quotaRow(NaraPalette p, L10n l, String label, QuotaFeature feature) {
    final int used = widget.quota.used(feature);
    final int limit = widget.quota.limit(feature);
    final double fraction = limit <= 0 ? 0 : (used / limit).clamp(0.0, 1.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontFamily: l.isMyanmar ? kMyanmarFont : null,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: p.ink,
                ),
              ),
            ),
            Text(
              '$used / $limit',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: fraction >= 1 ? p.gold : p.teal,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: fraction,
            minHeight: 4,
            backgroundColor: p.ink.withValues(alpha: 0.08),
            color: fraction >= 1 ? p.gold : p.teal,
          ),
        ),
      ],
    );
  }

  Future<void> _signOut() async {
    final L10n l = context.l10n;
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
            height: 1.8,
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
    if (yes ?? false) {
      await widget.activation.signOut();
    }
  }

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    final AppSettings settings = context.appSettings;
    final int installedBytes = widget.studio.installed.fold<int>(
      0,
      (int sum, item) => sum + item.bytes,
    );
    final String storageLabel = _storageGranted == null
        ? '…'
        : (_storageGranted! ? l.granted : l.notGranted);

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 34),
              children: <Widget>[
                _PageHeader(
                  title: l.settingsTitle,
                  subtitle: l.settingsSubtitle,
                ),
                const SizedBox(height: 16),
                _GroupHeader(label: l.settingsGroupPreferences),
                const SizedBox(height: 8),
                _SectionCard(
                  icon: Icons.palette_outlined,
                  title: l.appearance,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                l.language,
                                style: TextStyle(
                                  fontFamily: l.isMyanmar ? kMyanmarFont : null,
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w600,
                                  color: p.ink,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                l.languageDesc,
                                style: TextStyle(
                                  fontFamily: l.isMyanmar ? kMyanmarFont : null,
                                  fontSize: 12.5,
                                  height: 1.6,
                                  color: p.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        SegmentedButton<AppLanguage>(
                          segments: <ButtonSegment<AppLanguage>>[
                            ButtonSegment<AppLanguage>(
                              value: AppLanguage.my,
                              label: Text(l.myanmar),
                            ),
                            ButtonSegment<AppLanguage>(
                              value: AppLanguage.en,
                              label: Text(l.english),
                            ),
                          ],
                          selected: <AppLanguage>{settings.language},
                          showSelectedIcon: false,
                          onSelectionChanged: (Set<AppLanguage> value) {
                            settings.setLanguage(value.first);
                          },
                          style: ButtonStyle(
                            visualDensity: VisualDensity.compact,
                            textStyle: WidgetStatePropertyAll<TextStyle>(
                              TextStyle(
                                fontFamily: l.isMyanmar ? kMyanmarFont : null,
                                fontSize: 12.5,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    Divider(height: 24, color: p.ink.withValues(alpha: 0.08)),
                    Material(
                      type: MaterialType.transparency,
                      child: SwitchListTile.adaptive(
                        value: settings.lightMode,
                        onChanged: settings.setLightMode,
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          l.lightMode,
                          style: TextStyle(
                            fontFamily: l.isMyanmar ? kMyanmarFont : null,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            color: p.ink,
                          ),
                        ),
                        subtitle: Text(
                          l.lightModeDesc,
                          style: TextStyle(
                            fontFamily: l.isMyanmar ? kMyanmarFont : null,
                            fontSize: 12.5,
                            height: 1.6,
                            color: p.muted,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _SectionCard(
                  icon: Icons.folder_outlined,
                  title: l.storagePermission,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            l.storagePermissionDesc,
                            style: TextStyle(
                              fontFamily: l.isMyanmar ? kMyanmarFont : null,
                              fontSize: 13,
                              height: 1.6,
                              color: p.muted,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        _StatusPill(
                          label: storageLabel,
                          positive: _storageGranted == true,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      l.storagePermissionNote,
                      style: TextStyle(
                        fontFamily: l.isMyanmar ? kMyanmarFont : null,
                        fontSize: 11.5,
                        height: 1.7,
                        color: p.muted,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: <Widget>[
                        FilledButton.tonalIcon(
                          onPressed: _storageGranted == true
                              ? null
                              : _requestStorage,
                          icon: const PixelIcon(Icons.lock_open_rounded, size: 18),
                          label: Text(l.grant),
                        ),
                        const SizedBox(width: 8),
                        TextButton.icon(
                          onPressed: () => _bridge.openAppSettings(),
                          icon: const PixelIcon(Icons.settings_outlined, size: 17),
                          label: Text(l.openSystemSettings),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _GroupHeader(label: l.settingsGroupAi),
                const SizedBox(height: 8),
                _SectionCard(
                  icon: Icons.cloud_done_outlined,
                  title: l.cloudAiTitle,
                  children: <Widget>[
                    Text(
                      'Cloud ASR နှင့် ဘာသာပြန် (AI) ကို '
                      'Cloudflare worker ကနေ ခေါ်ပါတယ်။ Key များကို server မှာ '
                      'သိမ်းထားလို့ ဒီ device မှာ ထည့်ရန် မလိုပါ။',
                      style: TextStyle(
                        fontFamily: l.isMyanmar ? kMyanmarFont : null,
                        fontSize: 12,
                        height: 1.5,
                        color: p.muted,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _SectionCard(
                  icon: Icons.key_outlined,
                  title: l.geminiTitle,
                  children: <Widget>[
                    TextField(
                      controller: _geminiCtrl,
                      obscureText: _obscureGemini,
                      decoration: InputDecoration(
                        labelText: 'Gemini API key',
                        hintText: 'AIza…',
                        isDense: true,
                        suffixIcon: IconButton(
                          onPressed: () =>
                              setState(() => _obscureGemini = !_obscureGemini),
                          icon: PixelIcon(
                            _obscureGemini
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: <Widget>[
                        FilledButton.tonalIcon(
                          onPressed: _saveGeminiKey,
                          icon: const PixelIcon(Icons.save_outlined, size: 18),
                          label: Text(l.saveKey),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Optional: Gemini ASR/translate အတွက် သုံးမယ်။ '
                            'Key ကို device မှာ သိမ်းပြီး worker ကနေ Gemini API ကို ခေါ်ပါမယ်။',
                            style: TextStyle(fontSize: 11.5, color: p.muted),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _SectionCard(
                  icon: Icons.record_voice_over_outlined,
                  title: l.voiceStorage,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            l.voiceStorageDesc,
                            style: TextStyle(
                              fontFamily: l.isMyanmar ? kMyanmarFont : null,
                              fontSize: 13,
                              height: 1.6,
                              color: p.muted,
                            ),
                          ),
                        ),
                        Text(
                          '${widget.studio.installed.length} / 4 · '
                          '${(installedBytes / (1024 * 1024)).toStringAsFixed(0)} MB',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: p.teal,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _openVoices,
                        icon: const PixelIcon(Icons.tune_rounded, size: 18),
                        label: Text(l.manageVoices),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: p.teal,
                          side: BorderSide(
                            color: p.teal.withValues(alpha: 0.28),
                          ),
                          minimumSize: const Size.fromHeight(46),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _SectionCard(
                  icon: Icons.bolt_rounded,
                  title: l.quotaTitle,
                  children: <Widget>[
                    Text(
                      l.quotaDesc,
                      style: TextStyle(
                        fontFamily: l.isMyanmar ? kMyanmarFont : null,
                        fontSize: 12.5,
                        height: 1.6,
                        color: p.muted,
                      ),
                    ),
                    const SizedBox(height: 10),
                    _quotaRow(p, l, l.generator, QuotaFeature.tts),
                    const SizedBox(height: 8),
                    _quotaRow(p, l, l.recap, QuotaFeature.recap),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: widget.activation.connectAdmin,
                        icon: const PixelIcon(Icons.chat_bubble_outline, size: 17),
                        label: Text(l.contactAdminForMore),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: p.teal,
                          side: BorderSide(
                            color: p.teal.withValues(alpha: 0.28),
                          ),
                          minimumSize: const Size.fromHeight(44),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _GroupHeader(label: l.settingsGroupApp),
                const SizedBox(height: 8),
                _SectionCard(
                  icon: Icons.system_update_rounded,
                  title: l.updateTitle,
                  children: <Widget>[
                    Text(
                      'လက်ရှိ ဗားရှင်း $kAppVersion',
                      style: TextStyle(
                        fontFamily: l.isMyanmar ? kMyanmarFont : null,
                        fontSize: 12,
                        color: p.muted,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                UpdatePage(activation: widget.activation),
                          ),
                        ),
                        icon: const PixelIcon(Icons.system_update_rounded, size: 18),
                        label: Text(l.updateCheck),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: p.teal,
                          side: BorderSide(
                            color: p.teal.withValues(alpha: 0.28),
                          ),
                          minimumSize: const Size.fromHeight(44),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _SectionCard(
                  icon: Icons.payments_outlined,
                  title: l.paymentTitle,
                  children: <Widget>[
                    _InfoRow(label: l.payment, value: l.paymentName),
                    _InfoRow(label: 'KBZPay', value: l.paymentKpay),
                    const SizedBox(height: 6),
                    Text(
                      l.paymentNote,
                      style: TextStyle(
                        fontFamily: l.isMyanmar ? kMyanmarFont : null,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: p.gold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      l.paymentHowTo,
                      style: TextStyle(
                        fontFamily: l.isMyanmar ? kMyanmarFont : null,
                        fontSize: 12,
                        height: 1.7,
                        color: p.muted,
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                PaymentPage(activation: widget.activation),
                          ),
                        ),
                        icon: const PixelIcon(Icons.payment_rounded, size: 18),
                        label: Text(l.paymentPage),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () => _bridge.openUrl(adminUrl),
                        icon: const PixelIcon(Icons.chat_bubble_outline, size: 17),
                        label: Text(l.connectAdmin),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: p.teal,
                          side: BorderSide(
                            color: p.teal.withValues(alpha: 0.28),
                          ),
                          minimumSize: const Size.fromHeight(44),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _SectionCard(
                  icon: Icons.person_outline_rounded,
                  title: l.account,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            l.accountDesc,
                            style: TextStyle(
                              fontFamily: l.isMyanmar ? kMyanmarFont : null,
                              fontSize: 13,
                              height: 1.6,
                              color: p.muted,
                            ),
                          ),
                        ),
                        _StatusPill(label: l.active, positive: true),
                      ],
                    ),
                    const SizedBox(height: 10),
                    _InfoRow(
                      label: l.registeredEmail,
                      value: widget.activation.email.isEmpty
                          ? '—'
                          : _maskEmail(widget.activation.email),
                    ),
                    _InfoRow(
                      label: l.userIdLabel,
                      value: widget.activation.userId == null
                          ? '—'
                          : _maskId(widget.activation.userId!),
                    ),
                    _InfoRow(label: l.plan, value: widget.activation.planLabel),
                    _InfoRow(
                      label: l.expiry,
                      value: widget.activation.expiryLabel,
                    ),
                    _InfoRow(
                      label: l.daysLeft,
                      value: widget.activation.daysLeft == null
                          ? '—'
                          : '${widget.activation.daysLeft}',
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _signOut,
                        icon: const PixelIcon(Icons.logout_rounded, size: 18),
                        label: Text(l.signOut),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: p.gold,
                          side: BorderSide(
                            color: p.gold.withValues(alpha: 0.35),
                          ),
                          minimumSize: const Size.fromHeight(46),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _GroupHeader(label: l.settingsGroupAbout),
                const SizedBox(height: 8),
                _SectionCard(
                  icon: Icons.info_outline_rounded,
                  title: l.aboutApp,
                  children: <Widget>[
                    _InfoRow(label: l.version, value: '2.0.0 (2)'),
                    _InfoRow(label: l.engine, value: l.engineName),
                    _InfoRow(label: l.license, value: l.appLicenseValue),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _openDocs,
                        icon: const PixelIcon(Icons.menu_book_outlined, size: 18),
                        label: Text(l.docsShort),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: p.teal,
                          side: BorderSide(
                            color: p.teal.withValues(alpha: 0.28),
                          ),
                          minimumSize: const Size.fromHeight(46),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: () => _bridge.openUrl(adminUrl),
                        icon: const PixelIcon(Icons.chat_bubble_outline, size: 18),
                        label: Text(l.connectAdmin),
                        style: FilledButton.styleFrom(
                          backgroundColor: p.teal,
                          foregroundColor: p.onTeal,
                          minimumSize: const Size.fromHeight(46),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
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
}

class _GroupHeader extends StatelessWidget {
  const _GroupHeader({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: l.isMyanmar ? kMyanmarFont : null,
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: p.muted,
        ),
      ),
    );
  }
}

class _PageHeader extends StatelessWidget {
  const _PageHeader({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    return NaraHeroHeader(
      icon: Icons.settings_rounded,
      title: title,
      subtitle: subtitle,
      gradient: <Color>[p.tealDeep, p.teal],
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.icon,
    required this.title,
    required this.children,
  });

  final IconData icon;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    return NaraCard(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(icon, size: 19, color: p.gold),
              const SizedBox(width: 8),
              Text(
                title,
                style: TextStyle(
                  fontFamily: l.isMyanmar ? kMyanmarFont : null,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: p.ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ...children,
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label, required this.positive});

  final String label;
  final bool positive;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final Color color = positive ? p.teal : p.gold;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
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
    final L10n l = context.l10n;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontFamily: l.isMyanmar ? kMyanmarFont : null,
                fontSize: 12.5,
                color: p.muted,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontFamily: l.isMyanmar ? kMyanmarFont : null,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: p.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
