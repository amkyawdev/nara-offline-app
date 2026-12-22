import 'package:material_ui/material_ui.dart';

import 'package:nara_tts/app/palette.dart';
import 'package:nara_tts/app/theme.dart';
import 'package:nara_tts/app/ui.dart';
import 'package:nara_tts/core/settings/app_settings.dart';
import 'package:nara_tts/core/settings/app_strings.dart';
import 'package:nara_tts/features/tts/providers/tts_provider.dart';
import 'package:nara_tts/core/storage/voice_store.dart';
import 'package:nara_tts/shared/models/voices.dart';
import 'package:nara_tts/app/pixel_ui.dart';

/// Download, select and delete the four Nara voices.
class VoicesScreen extends StatefulWidget {
  const VoicesScreen({super.key, required this.controller});

  final StudioController controller;

  @override
  State<VoicesScreen> createState() => _VoicesScreenState();
}

class _VoicesScreenState extends State<VoicesScreen> {
  StudioController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    controller.addListener(_refresh);
  }

  @override
  void dispose() {
    controller.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  InstalledVoice? _installedFor(NaraVoice voice) {
    for (final InstalledVoice item in controller.installed) {
      if (item.voice.id == voice.id) return item;
    }
    return null;
  }

  Future<void> _select(NaraVoice voice) async {
    await controller.selectVoice(voice);
    if (mounted && controller.voice?.id == voice.id) Navigator.pop(context);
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
          l.voicesPageTitle,
          style: TextStyle(
            fontFamily: l.isMyanmar ? kMyanmarFont : null,
            fontSize: 20,
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 32),
        children: <Widget>[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: p.goldSoft.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              l.voicesIntro,
              style: TextStyle(
                fontFamily: l.isMyanmar ? kMyanmarFont : null,
                fontSize: 14,
                height: 1.8,
                color: p.tealDeep,
              ),
            ),
          ),
          const SizedBox(height: 18),
          for (final NaraVoice voice in naraVoices) ...<Widget>[
            _VoiceCard(
              voice: voice,
              installed: _installedFor(voice),
              isCurrent: controller.voice?.id == voice.id,
              downloading: controller.downloadingVoiceId == voice.id,
              progress: controller.downloadProgress,
              bytesReceived: controller.downloadBytesReceived,
              bytesTotal: controller.downloadBytesTotal,
              speed: controller.downloadSpeed,
              etaSeconds: controller.downloadEtaSeconds,
              busy: controller.downloadingVoiceId != null,
              onDownload: () => controller.downloadVoice(voice),
              onCancel: controller.cancelDownload,
              onSelect: () => _select(voice),
              onPreview: () => controller.previewVoice(voice),
              onDelete: () => _confirmDelete(voice),
            ),
            const SizedBox(height: 14),
          ],
        ],
      ),
    );
  }

  Future<void> _confirmDelete(NaraVoice voice) async {
    final L10n l = context.l10n;
    final bool? yes = await showDialog<bool>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.70),
      builder: (BuildContext context) => AlertDialog(
        title: Text(
          l.deleteVoiceTitle,
          style: TextStyle(fontFamily: l.isMyanmar ? kMyanmarFont : null),
        ),
        content: Text(
          '${voice.name} — ${l.deleteVoiceBody}',
          style: TextStyle(
            fontFamily: l.isMyanmar ? kMyanmarFont : null,
            height: 1.8,
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l.keepVoice),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l.delete),
          ),
        ],
      ),
    );
    if (yes ?? false) {
      await controller.deleteVoice(voice);
    }
  }
}

/// Voice picker used by the Studio action: same rows as the full page, in a
/// sheet, and selecting a voice closes it immediately.
class VoicePickerSheet extends StatefulWidget {
  const VoicePickerSheet({super.key, required this.controller});

  final StudioController controller;

  @override
  State<VoicePickerSheet> createState() => _VoicePickerSheetState();
}

class _VoicePickerSheetState extends State<VoicePickerSheet> {
  StudioController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    controller.addListener(_refresh);
  }

  @override
  void dispose() {
    controller.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  InstalledVoice? _installedFor(NaraVoice voice) {
    for (final InstalledVoice item in controller.installed) {
      if (item.voice.id == voice.id) return item;
    }
    return null;
  }

  Future<void> _select(NaraVoice voice) async {
    await controller.selectVoice(voice);
    if (mounted && controller.voice?.id == voice.id) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final L10n l = context.l10n;
    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: NaraSheetHeader(
            title: l.voicesPageTitle,
            subtitle: l.voicesIntro,
            svg: 'voice',
            onClose: () => Navigator.of(context).pop(),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
            children: <Widget>[
              for (final NaraVoice voice in naraVoices) ...<Widget>[
                _VoiceCard(
                  voice: voice,
                  installed: _installedFor(voice),
                  isCurrent: controller.voice?.id == voice.id,
                  downloading: controller.downloadingVoiceId == voice.id,
                  progress: controller.downloadProgress,
                  bytesReceived: controller.downloadBytesReceived,
                  bytesTotal: controller.downloadBytesTotal,
                  speed: controller.downloadSpeed,
                  etaSeconds: controller.downloadEtaSeconds,
                  busy: controller.downloadingVoiceId != null,
                  onDownload: () => controller.downloadVoice(voice),
                  onCancel: controller.cancelDownload,
                  onSelect: () => _select(voice),
                  onPreview: () => controller.previewVoice(voice),
                  onDelete: () {},
                ),
                const SizedBox(height: 10),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _VoiceCard extends StatelessWidget {
  const _VoiceCard({
    required this.voice,
    required this.installed,
    required this.isCurrent,
    required this.downloading,
    required this.progress,
    required this.bytesReceived,
    required this.bytesTotal,
    required this.speed,
    required this.etaSeconds,
    required this.busy,
    required this.onDownload,
    required this.onCancel,
    required this.onSelect,
    required this.onPreview,
    required this.onDelete,
  });

  final NaraVoice voice;
  final InstalledVoice? installed;
  final bool isCurrent;
  final bool downloading;
  final double progress;
  final int bytesReceived;
  final int bytesTotal;
  final double speed;
  final int etaSeconds;
  final bool busy;
  final VoidCallback onDownload;
  final VoidCallback onCancel;
  final VoidCallback onSelect;
  final VoidCallback onPreview;
  final VoidCallback onDelete;

  String _mb(int bytes) => (bytes / (1024 * 1024)).toStringAsFixed(1);

  String _mbps(double bytesPerSecond) =>
      (bytesPerSecond / (1024 * 1024)).toStringAsFixed(1);

  String _eta(int seconds) {
    if (seconds <= 0) return '—';
    final int minutes = seconds ~/ 60;
    final int rest = seconds % 60;
    return minutes > 0 ? '${minutes}m ${rest}s' : '${rest}s';
  }

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    final bool ready = installed != null;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 12, 16),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: isCurrent ? p.gold : p.ink.withValues(alpha: 0.07),
          width: isCurrent ? 1.6 : 1,
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: p.ink.withValues(alpha: 0.04),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Container(
                width: 46,
                height: 46,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: p.teal.withValues(alpha: 0.08),
                  shape: BoxShape.circle,
                ),
                child: Text(
                  voice.myanmarName.substring(0, 1),
                  style: TextStyle(
                    fontFamily: kMyanmarFont,
                    fontSize: 22,
                    color: p.teal,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Text(
                          voice.name,
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: p.ink,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          voice.myanmarName,
                          style: TextStyle(
                            fontFamily: kMyanmarFont,
                            fontSize: 15,
                            color: p.muted,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      voice.tagline,
                      style: TextStyle(
                        fontFamily: kMyanmarFont,
                        fontSize: 13.5,
                        height: 1.6,
                        color: p.muted,
                      ),
                    ),
                  ],
                ),
              ),
              if (isCurrent) Icon(Icons.check_circle_rounded, color: p.gold),
            ],
          ),
          const SizedBox(height: 12),
          if (downloading) ...<Widget>[
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: progress == 0 ? null : progress,
                minHeight: 8,
                backgroundColor: p.goldSoft,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        '${l.downloading} ${(progress * 100).toStringAsFixed(0)}% · '
                        '${_mb(bytesReceived)} / ${_mb(bytesTotal)} MB',
                        style: TextStyle(
                          fontFamily: l.isMyanmar ? kMyanmarFont : null,
                          fontSize: 13,
                          color: p.muted,
                        ),
                      ),
                      if (speed > 0)
                        Text(
                          '${_mbps(speed)} MB/s · ${_eta(etaSeconds)}',
                          style: TextStyle(fontSize: 11.5, color: p.muted),
                        ),
                    ],
                  ),
                ),
                TextButton(onPressed: onCancel, child: Text(l.stopDownload)),
              ],
            ),
          ] else if (ready)
            Row(
              children: <Widget>[
                Text(
                  '${(installed!.bytes / (1024 * 1024)).toStringAsFixed(0)} MB',
                  style: TextStyle(fontSize: 12.5, color: p.muted),
                ),
                const Spacer(),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 2,
                  children: <Widget>[
                    if (!isCurrent)
                      TextButton(
                        onPressed: busy ? null : onSelect,
                        child: Text(l.select),
                      ),
                    TextButton(
                      onPressed: busy ? null : onPreview,
                      child: Text(l.preview),
                    ),
                    IconButton(
                      onPressed: busy ? null : onDelete,
                      tooltip: l.delete,
                      icon: const PixelIcon(Icons.delete_outline_rounded, size: 20),
                    ),
                  ],
                ),
              ],
            )
          else
            Row(
              children: <Widget>[
                Text(
                  '၁၈၆ MB',
                  style: TextStyle(fontSize: 12.5, color: p.muted),
                ),
                const Spacer(),
                FilledButton.icon(
                  onPressed: busy ? null : onDownload,
                  icon: const PixelIcon(Icons.download_rounded, size: 18),
                  label: Text(l.download),
                  style: FilledButton.styleFrom(
                    backgroundColor: p.teal,
                    foregroundColor: p.onTeal,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
