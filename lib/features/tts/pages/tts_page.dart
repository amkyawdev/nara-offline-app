import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:nara_tts/app/palette.dart';
import 'package:nara_tts/app/theme.dart';
import 'package:nara_tts/core/quota/quota_service.dart';
import 'package:nara_tts/core/settings/app_settings.dart';
import 'package:nara_tts/core/settings/app_strings.dart';
import 'package:nara_tts/features/tts/providers/tts_provider.dart';
import 'package:nara_tts/shared/models/voices.dart';
import 'package:nara_tts/features/player/player_page.dart';
import 'package:nara_tts/features/voices/voice_page.dart';

/// The reading studio: type Burmese, pick a voice, listen offline.
class StudioScreen extends StatefulWidget {
  const StudioScreen({
    super.key,
    required this.controller,
    required this.quota,
  });

  final StudioController controller;
  final QuotaService quota;

  @override
  State<StudioScreen> createState() => _StudioScreenState();
}

class _StudioScreenState extends State<StudioScreen> {
  StudioController get _controller => widget.controller;
  final TextEditingController _textField = TextEditingController();

  @override
  void initState() {
    super.initState();
    _controller.addListener(_sync);
  }

  void _sync() {
    if (!mounted) return;
    final String? message = _controller.error ?? _controller.notice;
    if (message != null) {
      _controller.consumeNotice();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(message)));
      });
    }
    if (_textField.text != _controller.text) {
      _textField.value = TextEditingValue(
        text: _controller.text,
        selection: TextSelection.collapsed(offset: _controller.text.length),
      );
    }
    setState(() {});
  }

  @override
  void dispose() {
    _controller.removeListener(_sync);
    _textField.dispose();
    super.dispose();
  }

  Future<void> _openVoices() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => VoicesScreen(controller: _controller),
      ),
    );
  }

  Future<bool> _consumeTts() async {
    final String text = _controller.text.trim();
    final QuotaResult result = await widget.quota.consume(
      QuotaFeature.tts,
      dedupeKey: text.isEmpty ? null : '${text.hashCode}',
    );
    if (result.allowed) return true;
    if (!mounted) return false;
    final L10n l = context.l10n;
    await showDialog<void>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: Text(
          l.quotaExhaustedTitle,
          style: TextStyle(
            fontFamily: l.isMyanmar ? kMyanmarFont : null,
          ),
        ),
        content: Text(
          '${l.quotaExhaustedBody}\n\n${l.contactAdminForMore}',
          style: TextStyle(
            fontFamily: l.isMyanmar ? kMyanmarFont : null,
            height: 1.7,
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l.close),
          ),
        ],
      ),
    );
    return false;
  }

  Future<void> _playWithQuota() async {
    if (await _consumeTts()) {
      await _controller.play();
    }
  }

  Future<void> _exportWithQuota() async {
    if (await _consumeTts()) {
      await _controller.exportBoth();
    }
  }

  Future<void> _download() async {
    if (_controller.lastExportPath != null) {
      await _controller.saveExisting();
    } else {
      await _exportWithQuota();
    }
  }

  @override
  Widget build(BuildContext context) {
    final StudioController controller = _controller;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: controller.initialising
                ? const _OpeningView()
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
                    children: <Widget>[
                      _Header(
                        controller: controller,
                        onManageVoices: _openVoices,
                        onExport: _download,
                      ),
                      const SizedBox(height: 16),
                      if (!controller.hasVoice)
                        _NoVoiceCard(onManageVoices: _openVoices)
                      else ...<Widget>[
                        _EditorCard(
                          controller: controller,
                          textField: _textField,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          widget.quota.premium
                              ? '${context.l10n.quotaTitle}: '
                                  '${context.l10n.premiumUnlimited}'
                              : '${context.l10n.quotaTitle}: '
                                  '${widget.quota.remaining(QuotaFeature.tts)} / '
                                  '${widget.quota.limit(QuotaFeature.tts)}',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: context.palette.muted,
                          ),
                        ),
                        const SizedBox(height: 8),
                        _ControlsCard(
                          controller: controller,
                          onPlay: _playWithQuota,
                          onExport: _exportWithQuota,
                        ),
                        if (controller.planned.isNotEmpty) ...<Widget>[
                          const SizedBox(height: 14),
                          _PlanCard(controller: controller),
                        ],
                      ],
                      const SizedBox(height: 22),
                      _Samples(controller: controller),
                      if (controller.history.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 22),
                        _History(controller: controller),
                      ],
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class _OpeningView extends StatelessWidget {
  const _OpeningView();

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SizedBox(
            width: 26,
            height: 26,
            child: CircularProgressIndicator(strokeWidth: 2.4, color: p.gold),
          ),
          const SizedBox(height: 14),
          Text(
            l.openingEngine,
            style: TextStyle(fontFamily: kMyanmarFont, color: p.muted),
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.controller,
    required this.onManageVoices,
    required this.onExport,
  });

  final StudioController controller;
  final VoidCallback onManageVoices;
  final VoidCallback onExport;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[p.tealDeep, p.teal, p.tealDeep],
        ),
        borderRadius: BorderRadius.circular(28),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: p.tealDeep.withValues(alpha: 0.28),
            blurRadius: 26,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              ClipRRect(
                borderRadius: BorderRadius.circular(13),
                child: Image.asset(
                  'assets/branding/favicon.png',
                  width: 44,
                  height: 44,
                  fit: BoxFit.cover,
                ),
              ),
              const Spacer(),
              IconButton(
                onPressed:
                    controller.planned.isEmpty || controller.busy ? null : onExport,
                tooltip: l.exportBoth,
                icon: Icon(Icons.download_rounded, color: p.onTeal),
              ),
              IconButton(
                onPressed: onManageVoices,
                tooltip: l.manageVoicesTooltip,
                icon: Icon(Icons.tune_rounded, color: p.onTeal),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            l.appName,
            style: TextStyle(
              fontFamily: l.isMyanmar ? kMyanmarFont : null,
              fontSize: 25,
              height: 1.5,
              fontWeight: FontWeight.w600,
              color: p.onTeal,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            l.appTagline,
            style: TextStyle(
              fontFamily: l.isMyanmar ? kMyanmarFont : null,
              fontSize: 12,
              letterSpacing: 0.2,
              color: p.onTeal.withValues(alpha: 0.72),
            ),
          ),
          if (controller.installed.isNotEmpty) ...<Widget>[
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                for (final voice in controller.installed)
                  _VoiceChip(
                    label: voice.voice.name,
                    selected: controller.voice?.id == voice.voice.id,
                    onTap: () => controller.selectVoice(voice.voice),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _VoiceChip extends StatelessWidget {
  const _VoiceChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? p.gold.withValues(alpha: 0.22)
              : p.onTeal.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(30),
          border: Border.all(
            color: selected ? p.gold : p.onTeal.withValues(alpha: 0.14),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: selected ? p.gold : p.onTeal,
          ),
        ),
      ),
    );
  }
}

class _NoVoiceCard extends StatelessWidget {
  const _NoVoiceCard({required this.onManageVoices});

  final VoidCallback onManageVoices;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    return _CardShell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(Icons.record_voice_over_rounded, color: p.gold, size: 30),
          const SizedBox(height: 12),
          Text(
            l.noVoiceTitle,
            style: TextStyle(
              fontFamily: l.isMyanmar ? kMyanmarFont : null,
              fontSize: 19,
              fontWeight: FontWeight.w600,
              color: p.ink,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            l.noVoiceBody,
            style: TextStyle(
              fontFamily: l.isMyanmar ? kMyanmarFont : null,
              fontSize: 14,
              height: 1.85,
              color: p.muted,
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: onManageVoices,
            icon: const Icon(Icons.download_rounded, size: 18),
            label: Text(l.chooseVoice),
            style: FilledButton.styleFrom(
              backgroundColor: p.teal,
              foregroundColor: p.onTeal,
              minimumSize: const Size.fromHeight(50),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EditorCard extends StatelessWidget {
  const _EditorCard({required this.controller, required this.textField});

  final StudioController controller;
  final TextEditingController textField;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    return _CardShell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              _Pill(label: l.textPill),
              const Spacer(),
              Text(
                controller.hasSrt
                    ? 'SRT · ${controller.srtCues.length}'
                    : '${controller.text.length} ${l.chars}',
                style: TextStyle(fontSize: 12, color: p.muted),
              ),
            ],
          ),
          const SizedBox(height: 6),
          TextField(
            controller: textField,
            minLines: 4,
            maxLines: 8,
            style: kBurmeseBody.copyWith(fontSize: 19, color: p.ink),
            cursorColor: p.gold,
            onChanged: controller.setText,
            decoration: InputDecoration(
              border: InputBorder.none,
              isDense: true,
              contentPadding: EdgeInsets.zero,
              hintText: l.editorHint,
              hintStyle: kBurmeseBody.copyWith(
                fontSize: 17,
                color: p.muted.withValues(alpha: 0.55),
              ),
            ),
          ),
          Divider(height: 20, color: p.ink.withValues(alpha: 0.07)),
          Wrap(
            spacing: 2,
            children: <Widget>[
              TextButton.icon(
                onPressed: controller.text.isEmpty
                    ? null
                    : () => Clipboard.setData(
                          ClipboardData(text: controller.text),
                        ),
                icon: const Icon(Icons.copy_rounded, size: 16),
                label: Text(l.copy),
              ),
              TextButton.icon(
                onPressed:
                    controller.text.isEmpty ? null : controller.clearText,
                icon: const Icon(Icons.close_rounded, size: 16),
                label: Text(l.clear),
              ),
              TextButton.icon(
                onPressed: controller.busy ? null : controller.importTextFile,
                icon: const Icon(Icons.upload_file_rounded, size: 16),
                label: Text(l.importFile),
              ),
            ],
          ),
          if (controller.importedName != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                '📄 ${controller.importedName}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11.5, color: p.muted),
              ),
            ),
          if (!controller.hasSrt)
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    l.splitLinesDesc,
                    style: TextStyle(
                      fontFamily: l.isMyanmar ? kMyanmarFont : null,
                      fontSize: 11.5,
                      height: 1.6,
                      color: p.muted,
                    ),
                  ),
                ),
                Switch.adaptive(
                  value: controller.splitLines,
                  onChanged: controller.setSplitLines,
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _ControlsCard extends StatelessWidget {
  const _ControlsCard({
    required this.controller,
    required this.onPlay,
    required this.onExport,
  });

  final StudioController controller;
  final VoidCallback? onPlay;
  final VoidCallback? onExport;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    final bool busy = controller.busy;
    final String playLabel = controller.rendering
        ? l.rendering
        : controller.speaking || controller.preparing
            ? l.speaking
            : l.play;
    return _CardShell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.record_voice_over_rounded, size: 16, color: p.gold),
              const SizedBox(width: 6),
              Text(
                '${l.voice}:',
                style: TextStyle(
                  fontFamily: l.isMyanmar ? kMyanmarFont : null,
                  fontSize: 12.5,
                  color: p.muted,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                controller.voice?.name ?? '—',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: p.ink,
                ),
              ),
              if (controller.voice != null) ...<Widget>[
                const SizedBox(width: 6),
                Text(
                  controller.voice!.myanmarName,
                  style: TextStyle(
                    fontFamily: kMyanmarFont,
                    fontSize: 12,
                    color: p.muted,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              Expanded(
                child: FilledButton.icon(
                  onPressed: controller.canSpeak ? onPlay : null,
                  icon: Icon(
                    controller.speaking || controller.preparing
                        ? Icons.graphic_eq_rounded
                        : Icons.play_arrow_rounded,
                  ),
                  label: Text(
                    playLabel,
                    style: TextStyle(
                      fontFamily: l.isMyanmar ? kMyanmarFont : null,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: p.gold,
                    foregroundColor: p.tealDeep,
                    disabledBackgroundColor: p.gold.withValues(alpha: 0.35),
                    minimumSize: const Size.fromHeight(54),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 56,
                height: 54,
                child: OutlinedButton(
                  onPressed: busy ? controller.stop : null,
                  style: OutlinedButton.styleFrom(
                    padding: EdgeInsets.zero,
                    side: BorderSide(color: p.ink.withValues(alpha: 0.12)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                  ),
                  child: const Icon(Icons.stop_rounded, size: 22),
                ),
              ),
            ],
          ),
          if (controller.speaking && controller.chunkTotal > 1) ...<Widget>[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: (controller.chunkIndex + 1) / controller.chunkTotal,
                minHeight: 6,
                backgroundColor: p.goldSoft,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '${l.chunk} ${controller.chunkIndex + 1} / ${controller.chunkTotal}',
              style: TextStyle(fontSize: 11.5, color: p.muted),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              Text(
                l.speed,
                style: TextStyle(
                  fontFamily: l.isMyanmar ? kMyanmarFont : null,
                  fontSize: 14,
                  color: p.ink,
                ),
              ),
              const Spacer(),
              Text(
                '${controller.speed.toStringAsFixed(2)}×',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: p.teal,
                ),
              ),
            ],
          ),
          Slider(
            value: controller.speed,
            min: 0.6,
            max: 1.6,
            divisions: 20,
            onChanged: busy ? null : controller.setSpeed,
          ),
          const SizedBox(height: 2),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed:
                  busy || controller.planned.isEmpty ? null : onExport,
              icon: controller.rendering
                  ? const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.download_rounded, size: 18),
              label: Text(l.exportBoth),
              style: OutlinedButton.styleFrom(
                foregroundColor: p.teal,
                side: BorderSide(color: p.teal.withValues(alpha: 0.25)),
                minimumSize: const Size.fromHeight(46),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            l.exportOriginalNote,
            style: TextStyle(
              fontFamily: l.isMyanmar ? kMyanmarFont : null,
              fontSize: 11,
              height: 1.5,
              color: p.muted,
            ),
          ),
          if (controller.lastPublicPath != null) ...<Widget>[
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Icon(Icons.folder_outlined, size: 15, color: p.muted),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${l.savedTo}: ${controller.lastPublicPath}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      height: 1.5,
                      color: p.muted,
                    ),
                  ),
                ),
              ],
            ),
          ],
          if (controller.lastExportPath != null) ...<Widget>[
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                TextButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => PlayerPage(
                        path: controller.lastExportPath!,
                        title: l.playerTitle,
                      ),
                    ),
                  ),
                  icon: const Icon(Icons.play_circle_outline, size: 18),
                  label: Text(l.openPlayer),
                ),
                TextButton.icon(
                  onPressed: controller.saveExisting,
                  icon: const Icon(Icons.download_rounded, size: 18),
                  label: Text(l.download),
                ),
                TextButton.icon(
                  onPressed: controller.shareLast,
                  icon: const Icon(Icons.share_outlined, size: 18),
                  label: Text(l.share),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({required this.controller});

  final StudioController controller;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    final int tokens = controller.planned.fold<int>(
      0,
      (int sum, chunk) => sum + chunk.tokenCount,
    );
    return _CardShell(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Wrap(
            spacing: 18,
            runSpacing: 6,
            children: <Widget>[
              _Stat(label: l.chunk, value: '${controller.planned.length}'),
              _Stat(label: l.phoneme, value: '$tokens'),
              _Stat(
                label: l.style,
                value: '${controller.planned.first.styleIndex}',
              ),
              if (controller.hasSrt)
                _Stat(label: 'SRT', value: '${controller.srtCues.length}'),
            ],
          ),
          if (controller.warnings != null) ...<Widget>[
            const SizedBox(height: 10),
            Text(
              '${l.warnings} - ${controller.warnings}',
              style: TextStyle(
                fontFamily: l.isMyanmar ? kMyanmarFont : null,
                fontSize: 12,
                height: 1.6,
                color: p.gold.withValues(alpha: 0.95),
              ),
            ),
          ],
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () => Clipboard.setData(
                ClipboardData(text: controller.debugInfo),
              ),
              icon: const Icon(Icons.copy_rounded, size: 15),
              label: Text(l.debugInfo),
            ),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            letterSpacing: 1.4,
            fontWeight: FontWeight.w600,
            color: p.muted,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: p.ink,
          ),
        ),
      ],
    );
  }
}

class _Samples extends StatelessWidget {
  const _Samples({required this.controller});

  final StudioController controller;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _SectionTitle(l.samples),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            for (final String sample in samplePassages)
              ActionChip(
                onPressed: () => controller.useSample(sample),
                backgroundColor: p.card,
                side: BorderSide(color: p.ink.withValues(alpha: 0.08)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                label: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 260),
                  child: Text(
                    sample.length > 34 ? '${sample.substring(0, 34)}…' : sample,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: kMyanmarFont,
                      fontSize: 13.5,
                      color: p.ink,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _History extends StatelessWidget {
  const _History({required this.controller});

  final StudioController controller;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _SectionTitle(l.history),
        const SizedBox(height: 8),
        for (final String entry in controller.history)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: InkWell(
              onTap: () => controller.useSample(entry),
              borderRadius: BorderRadius.circular(14),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: p.card,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: p.ink.withValues(alpha: 0.06)),
                ),
                child: Row(
                  children: <Widget>[
                    Icon(Icons.history_rounded, size: 16, color: p.muted),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        entry,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: kMyanmarFont,
                          fontSize: 13.5,
                          height: 1.6,
                          color: p.ink,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    return Text(
      text,
      style: TextStyle(
        fontFamily: l.isMyanmar ? kMyanmarFont : null,
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: p.ink,
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: p.gold.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: l.isMyanmar ? kMyanmarFont : null,
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: p.gold,
        ),
      ),
    );
  }
}

class _CardShell extends StatelessWidget {
  const _CardShell({
    required this.child,
    this.padding = const EdgeInsets.all(18),
  });

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: p.ink.withValues(alpha: 0.06)),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: p.ink.withValues(alpha: 0.05),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: child,
    );
  }
}
