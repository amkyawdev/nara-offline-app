import 'package:material_ui/material_ui.dart';

import 'package:nara_tts/features/tts/providers/tts_provider.dart';
import 'package:nara_tts/core/storage/voice_store.dart';
import 'package:nara_tts/app/theme.dart';
import 'package:nara_tts/shared/models/voices.dart';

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
    return Scaffold(
      appBar: AppBar(
        backgroundColor: kCream,
        foregroundColor: kInk,
        elevation: 0,
        title: const Text(
          'အသံများ',
          style: TextStyle(fontFamily: kMyanmarFont, fontSize: 20),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 32),
        children: <Widget>[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: kGoldSoft.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Text(
              'အသံတစ်ခုလျှင် ၁၈၆ MB ခန့် ရှိပါသည်။ တစ်ကြိမ် ဒေါင်းလုပ်ပြီးပါက '
              'အင်တာနက် မလိုဘဲ အသံထွက်နိုင်ပါသည်။',
              style: TextStyle(
                fontFamily: kMyanmarFont,
                fontSize: 14,
                height: 1.8,
                color: kTealDeep,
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
              busy: controller.downloadingVoiceId != null,
              onDownload: () => controller.downloadVoice(voice),
              onCancel: controller.cancelDownload,
              onSelect: () => _select(voice),
              onDelete: () => _confirmDelete(voice),
            ),
            const SizedBox(height: 14),
          ],
        ],
      ),
    );
  }

  Future<void> _confirmDelete(NaraVoice voice) async {
    final bool? yes = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text(
          'အသံဖိုင် ဖျက်မည်',
          style: TextStyle(fontFamily: kMyanmarFont),
        ),
        content: Text(
          '${voice.name} အသံဖိုင်ကို ဖျက်မည်လား။ ပြန်လည် အသုံးပြုရန် '
          'ပြန်ဒေါင်းလုပ်ရပါမည်။',
          style: const TextStyle(fontFamily: kMyanmarFont, height: 1.8),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('မဖျက်တော့ပါ'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('ဖျက်မည်'),
          ),
        ],
      ),
    );
    if (yes ?? false) {
      await controller.deleteVoice(voice);
    }
  }
}

class _VoiceCard extends StatelessWidget {
  const _VoiceCard({
    required this.voice,
    required this.installed,
    required this.isCurrent,
    required this.downloading,
    required this.progress,
    required this.busy,
    required this.onDownload,
    required this.onCancel,
    required this.onSelect,
    required this.onDelete,
  });

  final NaraVoice voice;
  final InstalledVoice? installed;
  final bool isCurrent;
  final bool downloading;
  final double progress;
  final bool busy;
  final VoidCallback onDownload;
  final VoidCallback onCancel;
  final VoidCallback onSelect;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final bool ready = installed != null;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 12, 16),
      decoration: BoxDecoration(
        color: kCard,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: isCurrent ? kGold : kInk.withValues(alpha: 0.07),
          width: isCurrent ? 1.6 : 1,
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: kInk.withValues(alpha: 0.04),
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
                  color: kTeal.withValues(alpha: 0.08),
                  shape: BoxShape.circle,
                ),
                child: Text(
                  voice.myanmarName.substring(0, 1),
                  style: const TextStyle(
                    fontFamily: kMyanmarFont,
                    fontSize: 22,
                    color: kTeal,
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
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: kInk,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          voice.myanmarName,
                          style: const TextStyle(
                            fontFamily: kMyanmarFont,
                            fontSize: 15,
                            color: kMuted,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      voice.tagline,
                      style: const TextStyle(
                        fontFamily: kMyanmarFont,
                        fontSize: 13.5,
                        height: 1.6,
                        color: kMuted,
                      ),
                    ),
                  ],
                ),
              ),
              if (isCurrent)
                const Icon(Icons.check_circle_rounded, color: kGold),
            ],
          ),
          const SizedBox(height: 12),
          if (downloading) ...<Widget>[
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: progress == 0 ? null : progress,
                minHeight: 8,
                backgroundColor: kGoldSoft,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                Text(
                  'ဒေါင်းလုပ်နေသည်… ${(progress * 100).toStringAsFixed(0)}%',
                  style: const TextStyle(
                    fontFamily: kMyanmarFont,
                    fontSize: 13,
                    color: kMuted,
                  ),
                ),
                const Spacer(),
                TextButton(onPressed: onCancel, child: const Text('ရပ်မည်')),
              ],
            ),
          ] else if (ready)
            Row(
              children: <Widget>[
                Text(
                  '${(installed!.bytes / (1024 * 1024)).toStringAsFixed(0)} MB',
                  style: const TextStyle(fontSize: 12.5, color: kMuted),
                ),
                const Spacer(),
                if (!isCurrent)
                  TextButton(
                    onPressed: busy ? null : onSelect,
                    child: const Text('ရွေးမည်'),
                  ),
                IconButton(
                  onPressed: busy ? null : onDelete,
                  tooltip: 'ဖျက်မည်',
                  icon: const Icon(Icons.delete_outline_rounded, size: 20),
                ),
              ],
            )
          else
            Row(
              children: <Widget>[
                const Text(
                  '၁၈၆ MB',
                  style: TextStyle(fontSize: 12.5, color: kMuted),
                ),
                const Spacer(),
                FilledButton.icon(
                  onPressed: busy ? null : onDownload,
                  icon: const Icon(Icons.download_rounded, size: 18),
                  label: const Text('ဒေါင်းလုပ်'),
                  style: FilledButton.styleFrom(
                    backgroundColor: kTeal,
                    foregroundColor: Colors.white,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
