import 'dart:async';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:nara_tts/app/palette.dart';
import 'package:nara_tts/app/progress_monitor.dart';
import 'package:nara_tts/app/ui.dart';
import 'package:nara_tts/app/theme.dart';
import 'package:nara_tts/core/quota/quota_service.dart';
import 'package:nara_tts/features/auth/providers/activation_controller.dart';
import 'package:nara_tts/features/payment/payment_page.dart';
import 'package:nara_tts/core/settings/app_settings.dart';
import 'package:nara_tts/core/settings/app_strings.dart';
import 'package:nara_tts/features/tts/models/history_entry.dart';
import 'package:nara_tts/features/tts/providers/tts_provider.dart';
import 'package:nara_tts/features/tts/services/nara_frontend.dart';
import 'package:nara_tts/features/tts/widgets/action_dock.dart';
import 'package:nara_tts/shared/models/voices.dart';
import 'package:nara_tts/features/player/player_page.dart';
import 'package:nara_tts/features/voices/voice_page.dart';
import 'package:nara_tts/app/pixel_ui.dart';

/// The reading studio: type Burmese, pick a voice, listen offline.
class StudioScreen extends StatefulWidget {
  const StudioScreen({
    super.key,
    required this.controller,
    required this.quota,
    required this.activation,
    this.showBack = false,
    this.embedded = false,
  });

  final StudioController controller;
  final QuotaService quota;
  final ActivationController activation;
  final bool showBack;
  final bool embedded;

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

  Future<void> _confirmClear(BuildContext context) async {
    final L10n l = context.l10n;
    if (_controller.text.length <= 200) {
      _controller.clearText();
      return;
    }
    final bool? yes = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialog) => AlertDialog(
        title: Text(l.clear),
        content: Text(l.clearConfirmBody),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(false),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialog).pop(true),
            child: Text(l.clear),
          ),
        ],
      ),
    );
    if (yes == true) _controller.clearText();
  }

  Future<void> _openVoices() async {
    await showNaraSheet<void>(
      context,
      tall: true,
      builder: (BuildContext sheet) =>
          VoicePickerSheet(controller: _controller),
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
    await showPaymentDialog(
      context,
      widget.activation,
      message: '${l.quotaExhaustedBody}\n\n${l.contactAdminForMore}',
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
    // Read above the Scaffold: its body MediaQuery consumes view insets.
    final bool keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final Widget body = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: controller.initialising
            ? _OpeningView(controller: controller)
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
                children: <Widget>[
                  _Header(
                    controller: controller,
                    onManageVoices: _openVoices,
                    onExport: _download,
                    onBack: widget.showBack
                        ? () => Navigator.of(context).maybePop()
                        : null,
                  ),
                  const SizedBox(height: 16),
                  if (!controller.hasVoice)
                    _NoVoiceCard(onManageVoices: _openVoices)
                  else ...<Widget>[
                    _EditorCard(
                      controller: controller,
                      textField: _textField,
                      onClear: () => _confirmClear(context),
                    ),
                    const SizedBox(height: 8),
                    _QuotaMeter(controller: controller, quota: widget.quota),
                    const SizedBox(height: 8),
                    _ControlsCard(controller: controller),
                    if (controller.planned.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 16),
                      _PlanCard(controller: controller),
                      if (kDebugMode) ...<Widget>[
                        const SizedBox(height: 16),
                        _PronunciationDebug(controller: controller),
                      ],
                    ],
                  ],
                  const SizedBox(height: 24),
                  _Samples(controller: controller),
                  if (controller.history.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 24),
                    _History(controller: controller),
                  ],
                ],
              ),
      ),
    );
    final Widget withDock = Column(
      children: <Widget>[
        Expanded(child: body),
        if (controller.hasVoice && !controller.initialising)
          ActionDock(
            controller: controller,
            onPlay: _playWithQuota,
            onExport: _exportWithQuota,
            quotaAllows:
                widget.quota.unlimited ||
                widget.quota.remaining(QuotaFeature.tts) > 0,
            keyboardOpen: keyboardOpen,
          ),
      ],
    );
    if (widget.embedded) return withDock;
    return Scaffold(body: SafeArea(bottom: false, child: withDock));
  }
}

/// Developer-only view of what the text pipeline produced. Kept out of
/// release builds; English on purpose so support can copy it verbatim.
class _PronunciationDebug extends StatelessWidget {
  const _PronunciationDebug({required this.controller});

  final StudioController controller;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final PlannedChunk first = controller.planned.first;
    return NaraCard(
      radius: 16,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'Pronunciation diagnostics (debug)',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: p.ink,
            ),
          ),
          const SizedBox(height: 8),
          _debugRow('Input', controller.text),
          _debugRow('Normalized', first.text),
          _debugRow('Phonemes', first.phonemes),
          _debugRow('Rejected', controller.warnings ?? '—'),
        ],
      ),
    );
  }

  Widget _debugRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            label,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
          ),
          SelectableText(value, style: const TextStyle(fontSize: 12)),
        ],
      ),
    );
  }
}

class _OpeningView extends StatefulWidget {
  const _OpeningView({required this.controller});

  final StudioController controller;

  @override
  State<_OpeningView> createState() => _OpeningViewState();
}

class _OpeningViewState extends State<_OpeningView> {
  Timer? _slowTimer;
  bool _slow = false;

  @override
  void initState() {
    super.initState();
    _slowTimer = Timer(const Duration(seconds: 10), () {
      if (mounted) setState(() => _slow = true);
    });
  }

  @override
  void dispose() {
    _slowTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            SizedBox(
              width: 26,
              height: 26,
              child: CircularProgressIndicator(strokeWidth: 2.4, color: p.gold),
            ),
            const SizedBox(height: 16),
            Text(
              l.openingEngine,
              style: TextStyle(fontFamily: kMyanmarFont, color: p.muted),
            ),
            if (_slow) ...<Widget>[
              const SizedBox(height: 16),
              NaraInlineNotice(
                message: l.engineSlow,
                actionLabel: l.retry,
                onAction: widget.controller.initialise,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.controller,
    required this.onManageVoices,
    required this.onExport,
    this.onBack,
  });

  final StudioController controller;
  final VoidCallback onManageVoices;
  final VoidCallback onExport;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    return NaraHeroHeader(
      logoAsset: 'assets/branding/favicon.png',
      title: l.appName,
      subtitle: l.appTagline,
      trailing: <Widget>[
        if (onBack != null)
          IconButton(
            onPressed: onBack,
            tooltip: l.back,
            icon: PixelIcon(Icons.arrow_back_rounded, color: p.onTeal),
          ),
        IconButton(
          onPressed: onManageVoices,
          tooltip: l.voices,
          icon: PixelIcon(Icons.record_voice_over_rounded, color: p.onTeal),
        ),
        PopupMenuButton<String>(
          tooltip: l.more,
          icon: PixelIcon(Icons.more_vert_rounded, color: p.onTeal),
          onSelected: (String value) {
            switch (value) {
              case 'export':
                onExport();
              case 'clear':
                controller.clearText();
              case 'voices':
                onManageVoices();
            }
          },
          itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
            PopupMenuItem<String>(
              value: 'export',
              enabled: controller.planned.isNotEmpty && !controller.busy,
              child: Text(l.exportMenu),
            ),
            PopupMenuItem<String>(
              value: 'clear',
              enabled: controller.text.isNotEmpty && !controller.busy,
              child: Text(l.clearMenu),
            ),
            PopupMenuItem<String>(
              value: 'voices',
              child: Text(l.manageVoicesMenu),
            ),
          ],
        ),
      ],
      footer: controller.installed.isEmpty
          ? null
          : SizedBox(
              height: 92,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: controller.installed.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (BuildContext context, int index) {
                  final voice = controller.installed[index].voice;
                  return _VoiceTile(
                    voice: voice,
                    selected: controller.voice?.id == voice.id,
                    onTap: () => controller.selectVoice(voice),
                    onPreview: () => controller.previewVoice(voice),
                  );
                },
              ),
            ),
    );
  }
}

class _VoiceTile extends StatelessWidget {
  const _VoiceTile({
    required this.voice,
    required this.selected,
    required this.onTap,
    required this.onPreview,
  });

  final NaraVoice voice;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onPreview;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    return Semantics(
      button: true,
      selected: selected,
      label: voice.name,
      child: SizedBox(
        width: 200,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
            decoration: BoxDecoration(
              color: p.onTeal.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: selected ? p.gold : p.onTeal.withValues(alpha: 0.14),
                width: selected ? 2 : 1,
              ),
            ),
            child: Row(
              children: <Widget>[
                Icon(
                  voice.gender == NaraVoiceGender.female
                      ? Icons.female_rounded
                      : Icons.male_rounded,
                  size: 18,
                  color: p.onTeal,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              voice.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: p.onTeal,
                              ),
                            ),
                          ),
                          if (selected)
                            Icon(Icons.check_circle, size: 16, color: p.gold),
                        ],
                      ),
                      Text(
                        l.languageMyanmar,
                        style: TextStyle(fontSize: 11, color: p.onTeal),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  width: 48,
                  height: 48,
                  child: IconButton(
                    onPressed: onPreview,
                    tooltip: l.play,
                    icon: PixelIcon(
                      Icons.play_circle_outline_rounded,
                      size: 22,
                      color: p.onTeal,
                    ),
                  ),
                ),
              ],
            ),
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
    return NaraCard(
      radius: 16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(Icons.record_voice_over_rounded, color: p.gold, size: 30),
          const SizedBox(height: 12),
          Text(
            l.noVoiceTitle,
            style: TextStyle(
              fontFamily: l.isMyanmar ? kMyanmarFont : null,
              fontSize: 17,
              fontWeight: FontWeight.w600,
              color: p.ink,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            l.noVoiceBody,
            style: TextStyle(
              fontFamily: l.isMyanmar ? kMyanmarFont : null,
              fontSize: 15,
              height: 1.85,
              color: p.muted,
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: onManageVoices,
            icon: const PixelIcon(Icons.download_rounded, size: 18),
            label: Text(l.chooseVoice),
            style: FilledButton.styleFrom(
              backgroundColor: p.teal,
              foregroundColor: p.onTeal,
              minimumSize: const Size.fromHeight(50),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EditorCard extends StatelessWidget {
  const _EditorCard({
    required this.controller,
    required this.textField,
    required this.onClear,
  });

  final StudioController controller;
  final TextEditingController textField;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    return NaraCard(
      radius: 16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              _Pill(label: l.textPill),
              const Spacer(),
              SizedBox(
                width: 48,
                height: 48,
                child: IconButton(
                  onPressed: controller.text.isEmpty ? null : onClear,
                  tooltip: l.clear,
                  icon: const PixelIcon(Icons.close_rounded, size: 20),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: textField,
            minLines: 6,
            maxLines: 10,
            style: kBurmeseBody.copyWith(
              fontSize: 17,
              height: 1.85,
              color: p.ink,
            ),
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
          Text(
            <String>[
              l.charCount(controller.text.length),
              if (controller.hasSrt)
                '${l.srtLabel} ${controller.srtCues.length}',
            ].join(' · '),
            style: TextStyle(fontSize: 12, color: p.muted),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 4,
            children: <Widget>[
              TextButton.icon(
                onPressed: controller.text.isEmpty
                    ? null
                    : () => Clipboard.setData(
                        ClipboardData(text: controller.text),
                      ),
                icon: const PixelIcon(Icons.copy_rounded, size: 16),
                label: Text(l.copy),
              ),
              TextButton.icon(
                onPressed: controller.busy ? null : controller.importTextFile,
                icon: const PixelIcon(Icons.upload_file_rounded, size: 16),
                label: Text(l.importFile),
              ),
            ],
          ),
          if (controller.importedName != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '📄 ${controller.importedName}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: p.muted),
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
                      fontSize: 12,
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
  const _ControlsCard({required this.controller});

  final StudioController controller;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    return NaraCard(
      radius: 16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.record_voice_over_rounded, size: 16, color: p.gold),
              const SizedBox(width: 8),
              Text(
                '${l.voice}:',
                style: TextStyle(
                  fontFamily: l.isMyanmar ? kMyanmarFont : null,
                  fontSize: 13,
                  color: p.muted,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                controller.voice?.name ?? l.noVoiceSelected,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: p.ink,
                ),
              ),
              if (controller.voice != null) ...<Widget>[
                const SizedBox(width: 8),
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
          if (controller.speaking) ...<Widget>[
            const SizedBox(height: 12),
            ProgressMonitor(
              progress: controller.chunkTotal <= 0
                  ? 0
                  : (controller.chunkIndex + 1) / controller.chunkTotal,
              stage: controller.chunkTotal <= 0
                  ? l.monitorWaiting
                  : '${l.chunk} ${controller.chunkIndex + 1} / '
                        '${controller.chunkTotal}',
              myanmar: l.isMyanmar,
            ),
          ],
          const SizedBox(height: 8),
          Text(
            l.exportOriginalNote,
            style: TextStyle(
              fontFamily: l.isMyanmar ? kMyanmarFont : null,
              fontSize: 12,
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
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${l.savedTo}: ${controller.lastPublicPath}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, height: 1.5, color: p.muted),
                  ),
                ),
              ],
            ),
          ],
          if (controller.lastExportPath != null) ...<Widget>[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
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
                  icon: const PixelIcon(Icons.play_circle_outline, size: 18),
                  label: Text(l.openPlayer),
                ),
                TextButton.icon(
                  onPressed: controller.saveExisting,
                  icon: const PixelIcon(Icons.download_rounded, size: 18),
                  label: Text(l.download),
                ),
                TextButton.icon(
                  onPressed: controller.shareLast,
                  icon: const PixelIcon(Icons.share_outlined, size: 18),
                  label: Text(l.share),
                ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          _AdvancedCard(controller: controller),
        ],
      ),
    );
  }
}

/// Collapsed-by-default advanced controls; only the engine-backed speed.
class _AdvancedCard extends StatefulWidget {
  const _AdvancedCard({required this.controller});

  final StudioController controller;

  @override
  State<_AdvancedCard> createState() => _AdvancedCardState();
}

class _AdvancedCardState extends State<_AdvancedCard> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    final bool reduceMotion = MediaQuery.disableAnimationsOf(context);
    final StudioController controller = widget.controller;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        InkWell(
          onTap: () => setState(() => _open = !_open),
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            height: 48,
            child: Row(
              children: <Widget>[
                Text(
                  l.advanced,
                  style: TextStyle(
                    fontFamily: l.isMyanmar ? kMyanmarFont : null,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: p.ink,
                  ),
                ),
                const Spacer(),
                Icon(
                  _open ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                  color: p.muted,
                ),
              ],
            ),
          ),
        ),
        AnimatedSize(
          duration: reduceMotion
              ? Duration.zero
              : const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          child: _open
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Text(
                          l.speed,
                          style: TextStyle(
                            fontFamily: l.isMyanmar ? kMyanmarFont : null,
                            fontSize: 15,
                            color: p.ink,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          '${controller.speed.toStringAsFixed(1)}x',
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
                      min: StudioController.minSpeed,
                      max: StudioController.maxSpeed,
                      divisions: StudioController.speedDivisions,
                      onChanged: controller.busy ? null : controller.setSpeed,
                    ),
                  ],
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}

class _QuotaMeter extends StatelessWidget {
  const _QuotaMeter({required this.controller, required this.quota});

  final StudioController controller;
  final QuotaService quota;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    final bool unlimited = quota.unlimited;
    final int limit = quota.limit(QuotaFeature.tts);
    final int remaining = quota.remaining(QuotaFeature.tts);
    final (String, Color) status = controller.error != null
        ? (l.statusError, p.gold)
        : controller.rendering
        ? (l.rendering, p.gold)
        : controller.speaking || controller.preparing
        ? (l.speaking, p.gold)
        : (l.statusReady, p.teal);
    return NaraCard(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  l.quotaTitle,
                  style: TextStyle(fontSize: 13, color: p.muted),
                ),
              ),
              _Pill(label: status.$1, color: status.$2),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            unlimited
                ? l.premiumUnlimited
                : '$remaining / $limit ${l.quotaRemainingLabel}',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: p.ink,
            ),
          ),
          if (!unlimited) ...<Widget>[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: limit <= 0 ? 0 : (remaining / limit).clamp(0.0, 1.0),
                minHeight: 6,
                backgroundColor: p.goldSoft,
              ),
            ),
            if (remaining == 0) ...<Widget>[
              const SizedBox(height: 4),
              Text(
                l.quotaResetTomorrow,
                style: TextStyle(fontSize: 12, color: p.muted),
              ),
            ],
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
    return NaraCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 18, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          LayoutBuilder(
            builder: (BuildContext context, BoxConstraints box) {
              const double gap = 12;
              final double cell = (box.maxWidth - gap) / 2;
              return Wrap(
                spacing: gap,
                runSpacing: 12,
                children: <Widget>[
                  SizedBox(
                    width: cell,
                    child: _Stat(
                      label: l.chunk,
                      value: '${controller.planned.length}',
                    ),
                  ),
                  SizedBox(
                    width: cell,
                    child: _Stat(label: l.phoneme, value: '$tokens'),
                  ),
                  SizedBox(
                    width: cell,
                    child: _Stat(
                      label: l.style,
                      value: '${controller.planned.first.styleIndex}',
                    ),
                  ),
                  if (controller.hasSrt)
                    SizedBox(
                      width: cell,
                      child: _Stat(
                        label: l.srtLabel,
                        value: '${controller.srtCues.length}',
                      ),
                    ),
                ],
              );
            },
          ),
          if (controller.warnings != null) ...<Widget>[
            const SizedBox(height: 12),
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
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () =>
                  Clipboard.setData(ClipboardData(text: controller.debugInfo)),
              icon: const PixelIcon(Icons.copy_rounded, size: 15),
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
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            fontSize: 17,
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
    final L10n l = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _SectionTitle(l.samples),
        const SizedBox(height: 8),
        SizedBox(
          height: 88,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: samplePassages.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (BuildContext context, int index) {
              final String sample = samplePassages[index];
              return _SampleCard(
                text: sample,
                selected: controller.text.trim() == sample.trim(),
                onTap: () => controller.useSample(sample),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// One tappable sample: two preview lines, 160x88 dp minimum.
class _SampleCard extends StatelessWidget {
  const _SampleCard({
    required this.text,
    required this.selected,
    required this.onTap,
  });

  final String text;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    return Semantics(
      button: true,
      selected: selected,
      label: text,
      child: SizedBox(
        width: 160,
        height: 88,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(8),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: p.card,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: selected ? p.gold : p.ink.withValues(alpha: 0.08),
                  width: selected ? 2 : 1,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  if (selected)
                    Icon(Icons.check_circle, size: 16, color: p.gold),
                  Expanded(
                    child: Text(
                      text,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: kMyanmarFont,
                        fontSize: 13,
                        height: 1.5,
                        color: p.ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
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
    final List<(String, List<HistoryEntry>)> groups =
        <(String, List<HistoryEntry>)>[];
    for (final HistoryEntry entry in controller.history) {
      final String label = _dayLabel(context, entry.at);
      final int index = groups.indexWhere(
        ((String, List<HistoryEntry>) group) => group.$1 == label,
      );
      if (index < 0) {
        groups.add((label, <HistoryEntry>[entry]));
      } else {
        groups[index].$2.add(entry);
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _SectionTitle(l.history),
        const SizedBox(height: 8),
        for (final (String, List<HistoryEntry>) group in groups) ...<Widget>[
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              group.$1,
              style: TextStyle(fontSize: 11, color: p.muted),
            ),
          ),
          for (final HistoryEntry entry in group.$2)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Semantics(
                button: true,
                label: entry.text,
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => controller.useSample(entry.text),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 56),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: p.card,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: p.ink.withValues(alpha: 0.06),
                        ),
                      ),
                      child: Row(
                        children: <Widget>[
                          Icon(Icons.history_rounded, size: 16, color: p.muted),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              entry.text,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: kMyanmarFont,
                                fontSize: 13,
                                color: p.ink,
                              ),
                            ),
                          ),
                          if (entry.at != null) ...<Widget>[
                            const SizedBox(width: 8),
                            Text(
                              TimeOfDay.fromDateTime(entry.at!).format(context),
                              style: TextStyle(fontSize: 11, color: p.muted),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ],
    );
  }

  String _dayLabel(BuildContext context, DateTime? at) {
    final L10n l = context.l10n;
    if (at == null) return l.earlier;
    final DateTime day = DateTime(at.year, at.month, at.day);
    final DateTime now = DateTime.now();
    final DateTime today = DateTime(now.year, now.month, now.day);
    if (day == today) return l.today;
    if (day == today.subtract(const Duration(days: 1))) return l.yesterday;
    return MaterialLocalizations.of(context).formatShortDate(at);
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
  const _Pill({required this.label, this.color});

  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: (color ?? p.gold).withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: l.isMyanmar ? kMyanmarFont : null,
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: color ?? p.gold,
        ),
      ),
    );
  }
}
