import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';

import 'package:nara_tts/app/palette.dart';
import 'package:nara_tts/app/ui.dart';
import 'package:nara_tts/app/version.dart';
import 'package:nara_tts/app/theme.dart';
import 'package:nara_tts/core/platform/platform_bridge.dart';
import 'package:nara_tts/core/settings/app_settings.dart';
import 'package:nara_tts/core/settings/app_strings.dart';
import 'package:nara_tts/app/pixel_ui.dart';

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  static const String adminUrl = 'https://www.tiktok.com/@amkyaw.dev.1';

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 34),
              children: <Widget>[
                NaraHeroHeader(
                  logoAsset: 'assets/branding/favicon.png',
                  title: l.aboutTitle,
                  subtitle: l.aboutSubtitle,
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.fromLTRB(20, 22, 20, 22),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: <Color>[p.tealDeep, p.teal],
                    ),
                    borderRadius: BorderRadius.circular(26),
                  ),
                  child: Column(
                    children: <Widget>[
                      Container(
                        width: 74,
                        height: 74,
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(color: p.gold, width: 1.6),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(20),
                          child: Image.asset(
                            'assets/branding/favicon.png',
                            width: 70,
                            height: 70,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        l.appName,
                        style: TextStyle(
                          fontFamily: l.isMyanmar ? kMyanmarFont : null,
                          fontSize: 23,
                          fontWeight: FontWeight.w700,
                          color: p.onTeal,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        l.appTagline,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          letterSpacing: 0.2,
                          color: p.onTeal.withValues(alpha: 0.68),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Semantics(
                        button: true,
                        label: '${l.version} $kAppVersion',
                        child: InkWell(
                          onTap: () {
                            Clipboard.setData(
                              const ClipboardData(text: kAppVersion),
                            );
                            ScaffoldMessenger.of(context)
                              ..hideCurrentSnackBar()
                              ..showSnackBar(
                                SnackBar(
                                  content: Text('${l.version}: $kAppVersion'),
                                ),
                              );
                          },
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: p.onTeal.withValues(alpha: 0.30),
                              ),
                            ),
                            child: Text(
                              kAppVersion,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: p.onTeal,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                _AboutCard(
                  icon: Icons.apps_rounded,
                  title: l.appInfo,
                  children: <Widget>[
                    Text(
                      l.aboutBody,
                      style: TextStyle(
                        fontFamily: l.isMyanmar ? kMyanmarFont : null,
                        fontSize: 13,
                        height: 1.75,
                        color: p.muted,
                      ),
                    ),
                    const SizedBox(height: 14),
                    _InfoRow(label: l.version, value: kAppVersion),
                    _InfoRow(label: l.engine, value: l.engineName),
                    _InfoRow(label: l.license, value: l.appLicenseValue),
                    _InfoRow(label: l.offline, value: l.yes),
                    _InfoRow(
                      label: l.language,
                      value: l.isMyanmar ? l.myanmar : l.english,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _AboutCard(
                  icon: Icons.support_agent_rounded,
                  title: l.adminInfo,
                  children: <Widget>[
                    Text(
                      l.adminBody,
                      style: TextStyle(
                        fontFamily: l.isMyanmar ? kMyanmarFont : null,
                        fontSize: 13,
                        height: 1.75,
                        color: p.muted,
                      ),
                    ),
                    const SizedBox(height: 14),
                    _AdminRow(
                      icon: Icons.music_note_rounded,
                      label: 'TikTok',
                      value: l.adminHandle,
                    ),
                    _AdminRow(
                      icon: Icons.smart_toy_outlined,
                      label: 'Telegram',
                      value: l.botHandle,
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: () =>
                            const PlatformBridge().openUrl(adminUrl),
                        icon: const PixelIcon(Icons.open_in_new_rounded, size: 18),
                        label: Text(l.contactOnTikTok),
                        style: FilledButton.styleFrom(
                          backgroundColor: p.gold,
                          foregroundColor: p.tealDeep,
                          minimumSize: const Size.fromHeight(48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _AboutCard(
                  icon: Icons.favorite_outline_rounded,
                  title: l.t('ကျေးဇူးတင်ချက်', 'Credits'),
                  children: <Widget>[
                    Text(
                      l.builtWith,
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.7,
                        color: p.muted,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      l.t(
                        'Noto Sans Myanmar · LAME MP3 encoder · Cloudflare Workers',
                        'Noto Sans Myanmar · LAME MP3 encoder · Cloudflare Workers',
                      ),
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.7,
                        color: p.muted,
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

class _AboutCard extends StatelessWidget {
  const _AboutCard({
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
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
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
          const SizedBox(height: 12),
          ...children,
        ],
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

class _AdminRow extends StatelessWidget {
  const _AdminRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: p.gold.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: p.gold.withValues(alpha: 0.20)),
      ),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 18, color: p.gold),
          const SizedBox(width: 10),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: p.muted,
            ),
          ),
          const Spacer(),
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
