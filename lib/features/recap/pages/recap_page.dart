import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';

import 'package:nara_tts/app/palette.dart';
import 'package:nara_tts/app/ui.dart';
import 'package:nara_tts/app/theme.dart';
import 'package:nara_tts/core/quota/quota_service.dart';
import 'package:nara_tts/core/settings/app_settings.dart';
import 'package:nara_tts/core/settings/app_strings.dart';
import 'package:nara_tts/core/utils/duration_label.dart';
import 'package:nara_tts/core/utils/subtitle_codec.dart';
import 'package:nara_tts/features/auth/providers/activation_controller.dart';
import 'package:nara_tts/features/recap/models/recap_catalog.dart';
import 'package:nara_tts/features/recap/models/recap_scene.dart';
import 'package:nara_tts/features/payment/payment_page.dart';
import 'package:nara_tts/features/image_editor/controllers/image_editor_controller.dart';
import 'package:nara_tts/features/image_editor/models/overlay_item.dart';
import 'package:nara_tts/features/image_editor/widgets/overlay_tools_panel.dart';
import 'package:nara_tts/features/recap/pages/live_preview.dart';
import 'package:nara_tts/features/recap/pages/video_preview_page.dart';
import 'package:nara_tts/features/recap/providers/recap_controller.dart';
import 'package:nara_tts/features/recap/services/recap_script_service.dart';
import 'package:nara_tts/features/voices/voice_page.dart';
import 'package:nara_tts/features/tts/services/nara_frontend.dart';

class RecapPage extends StatefulWidget {
  const RecapPage({
    super.key,
    required this.controller,
    required this.activation,
    this.overlayEditor,
  });

  final RecapController controller;
  final ActivationController activation;
  final ImageEditorController? overlayEditor;

  @override
  State<RecapPage> createState() => _RecapPageState();
}

class _RecapPageState extends State<RecapPage> {
  late final TextEditingController _titleCtrl =
      TextEditingController(text: widget.controller.title);
  late final TextEditingController _watermarkCtrl =
      TextEditingController(text: widget.controller.watermark);
  final FocusNode _titleFocus = FocusNode();
  final FocusNode _watermarkFocus = FocusNode();
  bool _promptsOpen = false;
  bool _effectsOpen = false;
  String _tool = 'text';
  final GlobalKey<OverlayToolsPanelState> _overlayKey =
      GlobalKey<OverlayToolsPanelState>();
  final GlobalKey<RecapLivePreviewState> _previewKey =
      GlobalKey<RecapLivePreviewState>();

  RecapController get c => widget.controller;

  bool get _canEditWatermark =>
      widget.activation.paymentStatus == 'approved';

  bool get _canExtractSubtitles =>
      widget.activation.paymentStatus == 'approved';

  @override
  void initState() {
    super.initState();
    c.addListener(_refresh);
    widget.activation.addListener(_refresh);
    c.init();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    c.geminiKey = context.appSettings.geminiKey;
  }

  @override
  void dispose() {
    c.removeListener(_refresh);
    widget.activation.removeListener(_refresh);
    _titleCtrl.dispose();
    _watermarkCtrl.dispose();
    _titleFocus.dispose();
    _watermarkFocus.dispose();
    super.dispose();
  }

  void _refresh() {
    if (!mounted) return;
    if (!_titleFocus.hasFocus && _titleCtrl.text != c.title) {
      _titleCtrl.text = c.title;
    }
    if (!_watermarkFocus.hasFocus && _watermarkCtrl.text != c.watermark) {
      _watermarkCtrl.text = c.watermark;
    }
    setState(() {});
  }

  String _size(int bytes) {
    if (bytes <= 0) return '—';
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / 1024).toStringAsFixed(0)} KB';
  }

  void _openVideo({
    String? filePath,
    String? contentUri,
    String? assetPath,
    required String title,
  }) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => VideoPreviewPage(
          title: title,
          filePath: filePath,
          contentUri: contentUri,
          assetPath: assetPath,
        ),
      ),
    );
  }

  double get _autoProgress {
    final String stage = c.autoStage;
    if (stage.startsWith('1')) return 0.20;
    if (stage.startsWith('2')) return 0.40;
    if (stage.startsWith('3')) return 0.62;
    if (stage.startsWith('4')) return 0.85;
    return 0.10;
  }

  String _duration(int ms) {
    final int seconds = (ms / 1000).round();
    final int minutes = seconds ~/ 60;
    final int rest = seconds % 60;
    return minutes > 0 ? '${minutes}m ${rest}s' : '${rest}s';
  }

  ButtonStyle get _smallButtonStyle => OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        minimumSize: const Size(0, 32),
        textStyle: const TextStyle(fontSize: 11.5),
      );

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    final bool hasVideo = c.videoUri != null;
    final Widget tools = _studioTools(p, l);
    final List<Widget> panel = <Widget>[
      ..._activePanel(p, l),
      if (c.error != null) ...<Widget>[
        const SizedBox(height: 10),
        _banner(c.error!, p, error: true),
      ],
      if (c.notice != null) ...<Widget>[
        const SizedBox(height: 10),
        _banner(c.notice!, p, error: false),
      ],
    ];
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: hasVideo
                ? Column(
                    children: <Widget>[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                        child: _topBar(p, l),
                      ),
                      if (c.loading)
                        const Padding(
                          padding: EdgeInsets.only(top: 6),
                          child: LinearProgressIndicator(minHeight: 2),
                        ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                        child: _liveCard(p, l),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                        child: tools,
                      ),
                      Expanded(
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
                          children: panel,
                        ),
                      ),
                    ],
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 30),
                    children: <Widget>[
                      _topBar(p, l),
                      if (c.loading) ...<Widget>[
                        const SizedBox(height: 10),
                        const LinearProgressIndicator(minHeight: 2),
                      ],
                      const SizedBox(height: 10),
                      _videoCard(p, l),
                      const SizedBox(height: 10),
                      tools,
                      const SizedBox(height: 10),
                      ...panel,
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Widget _topBar(NaraPalette p, L10n l) {
    final int remaining = c.quota.remaining(QuotaFeature.recap);
    final int limit = c.quota.limit(QuotaFeature.recap);
    return Row(
      children: <Widget>[
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: <Color>[p.tealDeep, p.gold],
            ),
            borderRadius: BorderRadius.circular(13),
          ),
          child: Icon(Icons.movie_filter_rounded, color: p.onTeal, size: 21),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                l.recapTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: l.isMyanmar ? kMyanmarFont : null,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: p.ink,
                ),
              ),
              Text(
                l.recapSubtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: l.isMyanmar ? kMyanmarFont : null,
                  fontSize: 10,
                  color: p.muted,
                ),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: p.goldSoft.withValues(alpha: 0.75),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            c.quota.unlimited ? '∞' : '$remaining/$limit',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: p.teal,
            ),
          ),
        ),
        IconButton(
          onPressed: c.busy || c.pickingVideo ? null : c.pickVideo,
          tooltip: l.importVideo,
          icon: Icon(Icons.video_library_outlined, size: 20, color: p.teal),
        ),
      ],
    );
  }

  Widget _studioTools(NaraPalette p, L10n l) {
    const List<(String, IconData, String)> tools = <(String, IconData, String)>[
      ('text', Icons.subtitles_rounded, 'Subtitles'),
      ('overlay', Icons.layers_outlined, 'Image'),
      ('scenes', Icons.grid_view_rounded, 'Scenes'),
      ('voice', Icons.record_voice_over_outlined, 'Voice'),
      ('style', Icons.palette_outlined, 'Style'),
      ('ai', Icons.auto_awesome_outlined, 'Effects'),
      ('output', Icons.ios_share_rounded, 'Export'),
    ];
    return NaraCard(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: Row(
        children: tools.map(((String, IconData, String) tool) {
          final bool on = _tool == tool.$1;
          return Expanded(
            child: InkWell(
              onTap: () {
                setState(() => _tool = tool.$1);
                if (tool.$1 == 'overlay') {
                  final ImageEditorController? editor = widget.overlayEditor;
                  if (editor != null && editor.overlays.isNotEmpty) {
                    final bool hasText = editor.overlays
                        .any((OverlayItem item) => item.kind == OverlayKind.textBox);
                    _setLayoutTarget(hasText ? 'template' : 'logo');
                  }
                }
              },
              borderRadius: BorderRadius.circular(14),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: const EdgeInsets.symmetric(vertical: 6),
                decoration: BoxDecoration(
                  color: on ? p.goldSoft : Colors.transparent,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(
                      tool.$2,
                      size: 18,
                      color: on ? p.teal : p.muted,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      tool.$3,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                        color: on ? p.teal : p.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(growable: false),
      ),
    );
  }

  /// Chooses which element the live-view drag/pinch moves. Overlays use the
  /// exact same path as Title / Subtitles / Watermark.
  void _setLayoutTarget(String value) {
    c.setLayoutTarget(value);
    final ImageEditorController? editor = widget.overlayEditor;
    if (editor == null || (value != 'logo' && value != 'template')) return;
    final bool wantText = value == 'template';
    bool matchesTarget(OverlayItem item) => wantText
        ? (item.kind == OverlayKind.textBox || item.introMs > 0)
        : (item.kind != OverlayKind.textBox && item.introMs == 0);
    final OverlayItem? current = editor.selected;
    if (current != null && matchesTarget(current)) return;
    final List<OverlayItem> candidates =
        editor.overlays.where(matchesTarget).toList(growable: false);
    // With no matching item the old selection must not stay active, otherwise
    // dragging "Logo" would silently move the text cover instead.
    editor.select(candidates.isEmpty ? null : candidates.last.id);
  }

  List<Widget> _activePanel(NaraPalette p, L10n l) {
    switch (_tool) {
      case 'overlay':
        if (!(widget.activation.isPaymentApproved || widget.activation.isAdmin)) {
          return <Widget>[
            _emptyHint(
              p,
              'Image editor ကို payment ချေပြီးသူများသာ အသုံးပြုနိုင်ပါသည်။ Admin ကို ဆက်သွယ်ပါ။',
            ),
          ];
        }
        final ImageEditorController? editor = widget.overlayEditor;
        if (editor == null) {
          return <Widget>[_emptyHint(p, 'Image editor မရနိုင်ပါ။')];
        }
        return <Widget>[
          OverlayToolsPanel(
            key: _overlayKey,
            controller: editor,
            onIntroAdded: () => _previewKey.currentState?.seekToStart(),
            onTargetChanged: _setLayoutTarget,
            layoutTarget: c.layoutTarget,
          ),
        ];
      case 'scenes':
        return c.videoUri == null
            ? <Widget>[_emptyHint(p, 'Upload a video to split scenes.')]
            : <Widget>[_scenesCard(p, l)];
      case 'voice':
        return c.videoUri == null
            ? <Widget>[_emptyHint(p, 'Upload a video to choose a voice.')]
            : <Widget>[_voiceCard(p, l)];
      case 'style':
        return <Widget>[_styleCard(p, l)];
      case 'ai':
        return <Widget>[
          _promptGallery(p, l),
          const SizedBox(height: 12),
          _effectsCard(p, l),
        ];
      case 'output':
        return <Widget>[_renderCard(p, l)];
      case 'text':
      default:
        return <Widget>[
          _srtCard(p, l),
          const SizedBox(height: 10),
          _recapScriptCard(p, l),
          const SizedBox(height: 10),
          _translateCard(p, l),
          const SizedBox(height: 10),
          _Card(p: p, child: _cueEditor(p, l)),
          const SizedBox(height: 10),
          _subtitleQuickCard(p, l),
          const SizedBox(height: 10),
          _titleTextCard(p, l),
        ];
    }
  }

  Widget _emptyHint(NaraPalette p, String text) {
    return _Card(
      p: p,
      child: Text(
        text,
        style: TextStyle(fontSize: 12, color: p.muted),
      ),
    );
  }

  Widget _liveCard(NaraPalette p, L10n l) {
    final List<SrtCue> cues = c.cues;
    final String fallback = cues.isNotEmpty
        ? cues.first.text
        : (c.script.isNotEmpty
            ? c.script.split('\n').first
            : l.subtitleSample);
    return _Card(
      p: p,
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          RecapLivePreview(
            key: _previewKey,
            videoPath: c.videoPath,
            contentUri: c.videoUri,
            sourceWidth: c.videoWidth,
            sourceHeight: c.videoHeight,
            outputWidth: c.effectiveResolution.width,
            outputHeight: c.effectiveResolution.height,
            cues: cues,
            fallbackText: fallback,
            title: c.title,
            watermark: c.watermark,
            subtitlePosition: c.subtitlePosition,
            subtitleAlign: c.subtitleAlign,
            subtitleSize: c.subtitleSize,
            subtitleMaxLines: c.subtitleMaxLines,
            textColor: c.textColor,
            backgroundColor: c.backgroundColor,
            backgroundOpacity: c.backgroundOpacity,
            fontFamily: c.font.family,
            animation: c.subtitleAnimation,
            subtitleX: c.subtitleX,
            subtitleY: c.subtitleY,
            subtitleScale: c.subtitleScale,
            titleX: c.titleX,
            titleY: c.titleY,
            titleScale: c.titleScale,
            watermarkX: c.watermarkX,
            watermarkY: c.watermarkY,
            watermarkScale: c.watermarkScale,
            motionKeyframes: c.motionKeyframes,
            effects: c.selectedEffectIds.toList(growable: false),
            effectIntensity: c.effectIntensity,
            layoutTarget: c.layoutTarget,
            onLayout: (String element, double? x, double? y, double? scale) =>
                c.setLayout(element, x: x, y: y, scale: scale),
            onLayoutTarget: _setLayoutTarget,
            onOverlayLayout: (double cx, double cy, double w, double h) {
              widget.overlayEditor?.updateSelected((OverlayItem item) {
                final double width = w.clamp(0.05, 1.0);
                final double height = h.clamp(0.03, 1.0);
                return item.copyWith(
                  x: (cx - width / 2).clamp(0.0, 1.0 - width),
                  y: (cy - height / 2).clamp(0.0, 1.0 - height),
                  w: width,
                  h: height,
                );
              });
            },
            onOverlayReset: widget.overlayEditor?.snapSelected,
            onPosition: c.setCurrentPosition,
            overlayEditor: widget.overlayEditor,
            overlayInteractive: false,
            overlayEditMode: _tool == 'overlay',
            onOverlayEdit: (OverlayItem item) {
              widget.overlayEditor?.select(item.id);
              _overlayKey.currentState?.openEditor();
            },
            onOverlayLayerMenu: (OverlayItem item) =>
                _overlayKey.currentState?.openLayers(item),
            onEditSubtitles: () => _openWritingDialog(p, l),
            onOpenFull: () => _openVideo(
              filePath: c.videoPath,
              contentUri: c.videoUri,
              title: c.videoName ?? l.importVideo,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              Expanded(
                child: _dialogButton(
                  p,
                  Icons.edit_note_rounded,
                  l.subtitlesWriting,
                  () => _openWritingDialog(p, l),
                ),
              ),
              const SizedBox(width: 8),
              PopupMenuButton<String>(
                enabled: !c.busy,
                tooltip: l.more,
                onSelected: (String value) {
                  switch (value) {
                    case 'reset':
                      c.resetLayout('subtitle');
                      c.resetLayout('title');
                      c.resetLayout('watermark');
                  }
                },
                itemBuilder: (BuildContext context) =>
                    <PopupMenuEntry<String>>[
                  PopupMenuItem<String>(
                    value: 'reset',
                    child: ListTile(
                      dense: true,
                      leading: const Icon(Icons.restart_alt_rounded, size: 18),
                      title: Text(l.resetLayout),
                    ),
                  ),
                ],
                child: OutlinedButton.icon(
                  onPressed: c.busy ? null : () {},
                  style: _smallButtonStyle,
                  icon: const Icon(Icons.more_horiz_rounded, size: 16),
                  label: Text(l.more),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _dialogButton(
    NaraPalette p,
    IconData icon,
    String label,
    VoidCallback onTap,
  ) {
    return OutlinedButton.icon(
      onPressed: c.busy ? null : onTap,
      style: _smallButtonStyle,
      icon: Icon(icon, size: 16),
      label: Text(label),
    );
  }

  Widget _videoCard(NaraPalette p, L10n l) {
    return _Card(
      p: p,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _title(l, l.importVideo),
          const SizedBox(height: 6),
          Text(
            l.recapAudioNote,
            style: TextStyle(
              fontFamily: l.isMyanmar ? kMyanmarFont : null,
              fontSize: 12,
              height: 1.6,
              color: p.muted,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: c.busy || c.pickingVideo ? null : c.pickVideo,
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    minimumSize: const Size(0, 32),
                    textStyle: const TextStyle(fontSize: 12),
                  ),
                  icon: c.pickingVideo
                      ? const SizedBox(
                          width: 12,
                          height: 12,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.movie_outlined, size: 14),
                  label: Text(
                    c.pickingVideo
                        ? '${l.importVideo}…'
                        : (c.videoName ?? l.importVideo),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              if (c.videoName != null) ...<Widget>[
                const SizedBox(width: 8),
                Text(
                  _size(c.videoSize),
                  style: TextStyle(fontSize: 11, color: p.muted),
                ),
              ],
              if (c.videoUri != null) ...<Widget>[
                const SizedBox(width: 4),
                IconButton.filledTonal(
                  onPressed: () => _openVideo(
                    filePath: c.videoPath,
                    contentUri: c.videoUri,
                    title: c.videoName ?? l.importVideo,
                  ),
                  tooltip: l.watchVideo,
                  icon: const Icon(Icons.play_arrow_rounded, size: 18),
                ),
              ],
            ],
          ),
          if (c.videoUri != null) ...<Widget>[
            const SizedBox(height: 10),
            Text(
              'Recap Time',
              style: TextStyle(
                fontFamily: l.isMyanmar ? kMyanmarFont : null,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: p.muted,
              ),
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                for (final int minutes in const <int>[2, 3, 4, 5])
                  ChoiceChip(
                    label: Text('$minutes ${l.minuteUnit}'),
                    selected: c.targetSeconds.round() == minutes * 60,
                    onSelected: c.busy
                        ? null
                        : (bool _) => c.setTargetSeconds(minutes * 60.0),
                    visualDensity: VisualDensity.compact,
                    labelStyle: const TextStyle(fontSize: 11.5),
                  ),
              ],
            ),
          ],
          if (c.videoUri != null) ...<Widget>[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => _openVideo(
                  filePath: c.videoPath,
                  contentUri: c.videoUri,
                  title: c.videoName ?? l.importVideo,
                ),
                icon: const Icon(Icons.smart_display_rounded, size: 18),
                label: Text(l.watchVideo),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _srtCard(NaraPalette p, L10n l) {
    final int male =
        c.cues.where((SrtCue cue) => cue.gender == 'male').length;
    final int female =
        c.cues.where((SrtCue cue) => cue.gender == 'female').length;
    return _Card(
      p: p,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(child: _title(l, 'Subtitles')),
              _miniChip(p, '${c.cues.length} cues', p.teal),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'SRT ဖိုင်၊ ဗီဒီယိုရဲ့ CC သို့မဟုတ် အသံကနေ စာတန်းထုတ်ပါ။',
            style: TextStyle(
              fontFamily: l.isMyanmar ? kMyanmarFont : null,
              fontSize: 10.5,
              height: 1.5,
              color: p.muted,
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: c.autoRunning || c.busy ? null : c.runAutoPipeline,
              style: _compactFilled(),
              icon: c.autoRunning
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.auto_mode_rounded, size: 18),
              label: Text(
                c.autoRunning
                    ? c.autoStage
                    : 'Auto: Audio → SRT → Myanmar → TTS',
                textAlign: TextAlign.center,
              ),
            ),
          ),
          if (c.autoRunning) ...<Widget>[
            const SizedBox(height: 6),
            const LinearProgressIndicator(minHeight: 3),
            const SizedBox(height: 8),
            _ProcessingScript(
              stages: const <String>[
                'Movie ကနေ အသံထုတ်နေတယ်',
                'မူရင်းဘာသာနဲ့ စာသားထုတ်နေတယ်',
                'မူရင်း SRT ရေးနေတယ်',
                'မြန်မာလို ဘာသာပြန်နေတယ်',
                'မြန်မာ TTS ထုတ်နေတယ်',
                'Recap ကို render လုပ်နေတယ်',
              ],
              stage: c.autoStage,
              progress: _autoProgress,
              myanmar: l.isMyanmar,
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: c.busy ? null : c.importSrt,
                  style: _compactOutlined(),
                  icon: const Icon(Icons.subtitles_outlined, size: 14),
                  label: Text(
                    c.srtName ?? l.importSrt,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed:
                      c.busy || c.videoUri == null || !_canExtractSubtitles
                          ? null
                          : c.extractEmbedded,
                  style: _compactOutlined(),
                  icon: Icon(
                    _canExtractSubtitles
                        ? Icons.closed_caption_outlined
                        : Icons.lock_outline_rounded,
                    size: 14,
                  ),
                  label: const Text('Video CC'),
                ),
              ),
            ],
          ),
          if (c.originalSrtPath != null) ...<Widget>[
            const SizedBox(height: 4),
            Text(
              'မူရင်းဘာသာ SRT သိမ်းပြီး — Save Output မှာ ပါမယ်။',
              style: TextStyle(
                fontFamily: l.isMyanmar ? kMyanmarFont : null,
                fontSize: 9.5,
                color: p.teal,
              ),
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              Text(
                'System',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: p.muted,
                ),
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                label: const Text('Offline', style: TextStyle(fontSize: 10)),
                selected: c.systemMode == 'offline',
                onSelected: c.busy ? null : (_) => c.setSystemMode('offline'),
                visualDensity: VisualDensity.compact,
              ),
              const SizedBox(width: 6),
              ChoiceChip(
                label: const Text('Online', style: TextStyle(fontSize: 10)),
                selected: c.systemMode == 'online',
                onSelected: c.busy ? null : (_) => c.setSystemMode('online'),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: <Widget>[
              Expanded(
                child: _engineTile(
                  p: p,
                  icon: Icons.graphic_eq_rounded,
                  title: 'Whisper',
                  subtitle: 'offline',
                  selected: c.asrEngine == 'whisper',
                  onTap: c.busy ? null : () => c.setAsrEngine('whisper'),
                ),
              ),
              const SizedBox(width: 5),
              Expanded(
                child: _engineTile(
                  p: p,
                  icon: Icons.speed_rounded,
                  title: 'AI',
                  subtitle: 'cloud',
                  selected: c.asrEngine == 'groq' || c.asrEngine == 'cloud',
                  onTap: c.busy ? null : () => c.setAsrEngine('groq'),
                ),
              ),
              const SizedBox(width: 5),
              Expanded(
                child: _engineTile(
                  p: p,
                  icon: Icons.diamond_outlined,
                  title: 'Gemini',
                  subtitle: 'API key',
                  selected: c.asrEngine == 'gemini',
                  onTap: c.busy ? null : () => c.setAsrEngine('gemini'),
                ),
              ),
            ],
          ),
          if (c.asrEngine == 'gemini') ...<Widget>[
            const SizedBox(height: 4),
            Text(
              'Gemini key ကို Settings မှာ ထည့်ပါ · Cloudflare worker ကနေ Gemini API ကို ခေါ်ပါမယ်။',
              style: TextStyle(
                fontFamily: l.isMyanmar ? kMyanmarFont : null,
                fontSize: 9.5,
                height: 1.4,
                color: p.muted,
              ),
            ),
          ],
          if (c.asrEngine == 'groq' || c.asrEngine == 'cloud') ...<Widget>[
            const SizedBox(height: 4),
            Text(
              'AI Whisper ကို Cloudflare worker ကနေ ခေါ်ပါမယ် · key ကို server မှာ သိမ်းထားတယ်။',
              style: TextStyle(
                fontFamily: l.isMyanmar ? kMyanmarFont : null,
                fontSize: 9.5,
                height: 1.4,
                color: p.muted,
              ),
            ),
          ],
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: c.busy || c.videoUri == null ? null : c.transcribeAudio,
              icon: c.asrDownloading
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.record_voice_over_rounded, size: 18),
              style: _compactFilled(),
              label: Text(
                c.asrEngine == 'gemini'
                    ? 'Transcribe (Gemini)'
                    : c.asrEngine == 'groq' || c.asrEngine == 'cloud'
                    ? 'Transcribe (AI)'
                    : c.asrEngine == 'whisper'
                        ? (c.whisperReady
                            ? 'Transcribe (Whisper)'
                            : 'Download Whisper & transcribe')
                        : 'Transcribe (AI)',
              ),
            ),
          ),
          if (c.asrDownloading || c.asrStage.isNotEmpty) ...<Widget>[
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: c.asrProgress == 0 ? null : c.asrProgress,
                minHeight: 5,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              '${c.asrStage.isEmpty ? l.asrTranscribing : c.asrStage} '
              '${(c.asrProgress * 100).toStringAsFixed(0)}%',
              style: TextStyle(fontSize: 10.5, color: p.muted),
            ),
          ],
          if (c.cues.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                _miniChip(p, '♂ $male', p.teal),
                _miniChip(p, '♀ $female', p.gold),
                _miniChip(p, '${c.selectedCount} selected', p.muted),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _translateCard(NaraPalette p, L10n l) {
    final bool groq = c.translateEngine == 'groq';
    final bool paid = widget.activation.isPaymentApproved || widget.activation.isAdmin;
    return _Card(
      p: p,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(child: _title(l, '၂။ Translate to Myanmar')),
              if (c.translating)
                _miniChip(p, l.translatingCues, p.gold)
              else if (c.translateEngine == 'gemini' && c.geminiKey.isNotEmpty)
                _miniChip(p, 'Gemini ✓', p.teal)
              else if (c.translateEngine != 'offline')
                _miniChip(p, 'AI ✓', p.teal),
            ],
          ),
          if (!paid) ...<Widget>[
            const SizedBox(height: 6),
            Text(
              '🔒 Payment ချေပြီးသူများသာ အသုံးပြုနိုင်ပါသည် · Admin ကို ဆက်သွယ်ပါ။',
              style: TextStyle(
                fontFamily: l.isMyanmar ? kMyanmarFont : null,
                fontSize: 10.5,
                height: 1.4,
                color: p.gold,
              ),
            ),
          ],
          const SizedBox(height: 6),
          Row(
            children: <Widget>[
              Expanded(
                child: _engineTile(
                  p: p,
                  icon: Icons.auto_awesome_rounded,
                  title: 'Auto Model',
                  subtitle: 'AI',
                  selected: c.translateEngine == 'auto',
                  onTap: c.cues.isEmpty || c.translating
                      ? null
                      : () => c.setTranslateEngine('auto'),
                ),
              ),
              const SizedBox(width: 5),
              Expanded(
                child: _engineTile(
                  p: p,
                  icon: Icons.speed_rounded,
                  title: 'AI',
                  subtitle: 'fallback',
                  selected: groq,
                  onTap: c.cues.isEmpty || c.translating
                      ? null
                      : () => c.setTranslateEngine('groq'),
                ),
              ),
              const SizedBox(width: 5),
              Expanded(
                child: _engineTile(
                  p: p,
                  icon: Icons.diamond_outlined,
                  title: 'Gemini',
                  subtitle: 'API key',
                  selected: c.translateEngine == 'gemini',
                  onTap: c.cues.isEmpty || c.translating
                      ? null
                      : () => c.setTranslateEngine('gemini'),
                ),
              ),
              const SizedBox(width: 5),
              Expanded(
                child: _engineTile(
                  p: p,
                  icon: Icons.offline_bolt_rounded,
                  title: 'Offline',
                  subtitle: c.translateReady ? 'NMT ✓' : 'NMT',
                  selected: c.translateEngine == 'offline',
                  onTap: c.cues.isEmpty || c.translating
                      ? null
                      : () => c.setTranslateEngine('offline'),
                ),
              ),
            ],
          ),
          if (c.translating || c.translateStage.isNotEmpty) ...<Widget>[
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: c.translateProgress <= 0 ? null : c.translateProgress,
                minHeight: 5,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              '${c.translateStage} '
              '${(c.translateProgress * 100).toStringAsFixed(0)}%',
              style: TextStyle(
                fontFamily: l.isMyanmar ? kMyanmarFont : null,
                fontSize: 10,
                color: p.muted,
              ),
            ),
          ],
          if (c.translateEngine == 'auto') ...<Widget>[
            const SizedBox(height: 6),
            _dropdown(
              p: p,
              label: l.translateModel,
              value: c.translateModel,
              items: const <DropdownMenuItem<String>>[
                DropdownMenuItem<String>(
                    value: 'deepseek-ai/DeepSeek-V4.1-Flash-1017',
                    child: Text('DeepSeek V4.1 Flash')),
                DropdownMenuItem<String>(
                    value: 'Qwen/Qwen3.5-35B-A3B',
                    child: Text('Qwen3.5 35B A3B')),
                DropdownMenuItem<String>(
                    value: 'deepseek-ai/DeepSeek-V4-Pro-0813',
                    child: Text('DeepSeek V4 Pro')),
              ],
              onChanged: c.cues.isEmpty || c.busy || c.translating
                  ? null
                  : c.setTranslateModel,
            ),
          ],
          if (c.translateEngine == 'gemini') ...<Widget>[
            const SizedBox(height: 6),
            Text(
              c.geminiKey.isEmpty
                  ? 'Gemini key မရှိပါ — Settings → Gemini API key'
                  : 'Gemini key → Cloudflare worker → Gemini API',
              style: TextStyle(
                fontFamily: l.isMyanmar ? kMyanmarFont : null,
                fontSize: 10,
                height: 1.4,
                color: p.gold,
              ),
            ),
          ],
          if (groq) ...<Widget>[
            const SizedBox(height: 6),
            Text(
              'AI fallback — Cloudflare worker',
              style: TextStyle(
                fontFamily: l.isMyanmar ? kMyanmarFont : null,
                fontSize: 10,
                height: 1.4,
                color: p.gold,
              ),
            ),
          ],
          if (!c.translateReady && c.translateEngine == 'offline') ...<Widget>[
            const SizedBox(height: 6),
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    'Offline NMT မော်ဒယ် ~317 MB',
                    style: TextStyle(
                      fontFamily: l.isMyanmar ? kMyanmarFont : null,
                      fontSize: 10,
                      color: p.muted,
                    ),
                  ),
                ),
                TextButton(
                  onPressed:
                      c.translateDownloading ? null : c.downloadTranslateModels,
                  style: _compactText(),
                  child: Text(
                    c.translateDownloading ? 'Downloading…' : 'Download',
                  ),
                ),
              ],
            ),
            if (c.translateDownloading) ...<Widget>[
              const SizedBox(height: 3),
              LinearProgressIndicator(
                value: c.translateProgress == 0 ? null : c.translateProgress,
                minHeight: 3,
              ),
            ],
          ],
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: c.busy || c.translating || c.cues.isEmpty || !paid
                  ? null
                  : c.translateCues,
              style: _compactFilled(),
              icon: c.translating
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.translate_rounded, size: 16),
              label: Text(
                c.translating ? l.translatingCues : l.translateToBurmese,
              ),
            ),
          ),
        ],
      ),
    );
  }

  ButtonStyle _compactFilled() => FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(36),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
      );

  ButtonStyle _compactOutlined() => OutlinedButton.styleFrom(
        minimumSize: const Size(0, 34),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        textStyle: const TextStyle(fontSize: 11.5),
      );

  ButtonStyle _compactText() => TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        minimumSize: const Size(0, 30),
        textStyle: const TextStyle(fontSize: 10.5),
      );

  Widget _miniChip(NaraPalette p, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }

  Widget _engineTile({
    required NaraPalette p,
    required IconData icon,
    required String title,
    required String subtitle,
    required bool selected,
    required VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 3),
        decoration: BoxDecoration(
          color: selected ? p.goldSoft.withValues(alpha: 0.65) : p.cream,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(
            color: selected ? p.gold : p.ink.withValues(alpha: 0.08),
            width: selected ? 1.4 : 1,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 15, color: selected ? p.teal : p.muted),
            const SizedBox(height: 2),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
                color: selected ? p.teal : p.ink,
              ),
            ),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 7.5, color: p.muted),
            ),
          ],
        ),
      ),
    );
  }

  Widget _recapScriptCard(NaraPalette p, L10n l) {
    final bool paid = widget.activation.isPaymentApproved || widget.activation.isAdmin;
    final RecapScript? script = c.recapScript;
    final String preview = script == null
        ? ''
        : (script.srt.length > 900
            ? '${script.srt.substring(0, 900)}…'
            : script.srt);
    return _Card(
      p: p,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(child: _title(l, '၁။ Auto Script (AI)')),
              if (c.scriptGenerating)
                _miniChip(p, c.scriptStage.isEmpty ? 'Writing…' : c.scriptStage, p.gold)
              else if (script != null)
                _miniChip(p, '${script.scenes.length} scenes', p.teal),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Movie ကို လေ့လာပြီး recap narration ရေးပါမယ်။ '
            'Whisper transcript သို့မဟုတ် SRT ကို အခြေခံတယ်။ '
            'Translate မလုပ်ခင် ဒါကို အရင် လုပ်ပါ။',
            style: TextStyle(
              fontFamily: l.isMyanmar ? kMyanmarFont : null,
              fontSize: 10.5,
              height: 1.5,
              color: p.muted,
            ),
          ),
          if (!paid) ...<Widget>[
            const SizedBox(height: 6),
            Text(
              '🔒 Payment ချေပြီးသူများသာ အသုံးပြုနိုင်ပါသည် · Admin ကို ဆက်သွယ်ပါ။',
              style: TextStyle(
                fontFamily: l.isMyanmar ? kMyanmarFont : null,
                fontSize: 10.5,
                height: 1.4,
                color: p.gold,
              ),
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: c.scriptGenerating || c.busy || c.cues.isEmpty || !paid
                      ? null
                      : c.generateRecapScript,
                  icon: c.scriptGenerating
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.auto_awesome_rounded, size: 18),
                  style: _compactFilled(),
                  label: Text(
                    script == null ? 'Auto Script ရေးမည်' : 'ပြန်ရေးမည်',
                    style: TextStyle(
                      fontFamily: l.isMyanmar ? kMyanmarFont : null,
                      fontSize: 11.5,
                    ),
                  ),
                ),
              ),
              if (script != null) ...<Widget>[
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: c.busy ? null : c.applyRecapScript,
                    icon: const Icon(Icons.check_rounded, size: 18),
                    style: _compactFilled(),
                    label: Text(
                      'Narration အနေနဲ့ သုံး',
                      style: TextStyle(
                        fontFamily: l.isMyanmar ? kMyanmarFont : null,
                        fontSize: 11.5,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (c.scriptError != null) ...<Widget>[
            const SizedBox(height: 6),
            Text(
              c.scriptError!,
              style: TextStyle(
                fontFamily: l.isMyanmar ? kMyanmarFont : null,
                fontSize: 10,
                height: 1.4,
                color: p.gold,
              ),
            ),
          ],
          if (script != null) ...<Widget>[
            const SizedBox(height: 10),
            if (script.title.isNotEmpty)
              Text(
                script.title,
                style: TextStyle(
                  fontFamily: l.isMyanmar ? kMyanmarFont : null,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: p.ink,
                ),
              ),
            if (script.logline.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  script.logline,
                  style: TextStyle(
                    fontFamily: l.isMyanmar ? kMyanmarFont : null,
                    fontSize: 10.5,
                    height: 1.4,
                    fontStyle: FontStyle.italic,
                    color: p.muted,
                  ),
                ),
              ),
            const SizedBox(height: 6),
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    'SRT preview',
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      color: p.muted,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: script.srt));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('SRT ကို copy လုပ်ပြီးပါပြီ။'),
                      ),
                    );
                  },
                  icon: const Icon(Icons.copy_rounded, size: 14),
                  label: const Text('Copy SRT', style: TextStyle(fontSize: 10)),
                ),
              ],
            ),
            Container(
              width: double.infinity,
              constraints: const BoxConstraints(maxHeight: 180),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: p.cream,
                borderRadius: BorderRadius.circular(10),
              ),
              child: SingleChildScrollView(
                child: Text(
                preview,
                style: TextStyle(
                  fontFamily: l.isMyanmar ? kMyanmarFont : null,
                  fontSize: 10.5,
                  height: 1.55,
                  color: p.ink,
                ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '${script.engine} · ${script.model}',
              style: TextStyle(fontSize: 9.5, color: p.muted),
            ),
          ],
        ],
      ),
    );
  }

  Widget _subtitleQuickCard(NaraPalette p, L10n l) {
    return _Card(
      p: p,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(child: _title(l, 'Subtitle style')),
              OutlinedButton.icon(
                onPressed: c.busy ? null : () => _openSubtitleEditor(p, l),
                icon: const Icon(Icons.tune_rounded, size: 16),
                label: Text(l.edit),
                style: OutlinedButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  minimumSize: const Size(0, 32),
                  textStyle: const TextStyle(fontSize: 11.5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ..._subtitleControls(p, l),
        ],
      ),
    );
  }

  void _openSubtitleEditor(NaraPalette p, L10n l) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (BuildContext sheetContext) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.82,
          minChildSize: 0.45,
          maxChildSize: 0.95,
          builder: (BuildContext context, ScrollController scrollController) {
            return Container(
              decoration: BoxDecoration(
                color: p.card,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: AnimatedBuilder(
                animation: c,
                builder: (BuildContext context, Widget? _) {
                  return ListView(
                    controller: scrollController,
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                    children: <Widget>[
                      Center(
                        child: Container(
                          width: 44,
                          height: 4,
                          decoration: BoxDecoration(
                            color: p.muted.withValues(alpha: 0.3),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: <Widget>[
                          Expanded(child: _title(l, l.subtitleEditor)),
                          IconButton(
                            onPressed: () => Navigator.of(sheetContext).pop(),
                            icon: const Icon(Icons.close_rounded),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      _cueEditor(p, l),
                      const SizedBox(height: 14),
                      ..._subtitleControls(p, l),
                    ],
                  );
                },
              ),
            );
          },
        );
      },
    );
  }

  Widget _cueEditor(NaraPalette p, L10n l) {
    final SrtCue? cue = c.currentCue;
    final int index = c.currentCueSelectedIndex;
    if (cue == null || index < 0) {
      return Text(
        l.noSrt,
        style: TextStyle(
          fontFamily: l.isMyanmar ? kMyanmarFont : null,
          fontSize: 12,
          color: p.muted,
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(child: _title(l, l.cueEditor)),
            Text(
              '${index + 1} / ${c.cues.length}',
              style: TextStyle(fontSize: 11, color: p.muted),
            ),
          ],
        ),
        const SizedBox(height: 6),
        _CueTile(
          key: ValueKey<int>(index),
          p: p,
          index: index,
          cue: cue,
          myanmar: l.isMyanmar,
          onText: (String value) => c.updateCueText(index, value),
          onGender: (String? gender) => c.setCueGender(index, gender),
        ),
      ],
    );
  }

  Widget _sheetHandle(NaraPalette p) {
    return Center(
      child: Container(
        width: 44,
        height: 4,
        decoration: BoxDecoration(
          color: p.muted.withValues(alpha: 0.3),
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
  }

  Widget _sheetHeader(
    NaraPalette p,
    L10n l,
    String title,
    BuildContext sheetContext,
  ) {
    return Row(
      children: <Widget>[
        Expanded(child: _title(l, title)),
        IconButton(
          onPressed: () => Navigator.of(sheetContext).pop(),
          icon: const Icon(Icons.close_rounded),
        ),
      ],
    );
  }

  void _openWritingDialog(NaraPalette p, L10n l) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (BuildContext sheetContext) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.85,
          minChildSize: 0.4,
          maxChildSize: 0.95,
          builder: (BuildContext context, ScrollController scrollController) {
            return Container(
              decoration: BoxDecoration(
                color: p.card,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: AnimatedBuilder(
                animation: c,
                builder: (BuildContext context, Widget? _) {
                  return ListView(
                    controller: scrollController,
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                    children: <Widget>[
                      _sheetHandle(p),
                      _sheetHeader(p, l, l.subtitlesWriting, sheetContext),
                      const SizedBox(height: 6),
                      _cueEditor(p, l),
                      const SizedBox(height: 10),
                      FilledButton.icon(
                        onPressed: () {
                          Navigator.of(sheetContext).pop();
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(l.savedNotice)),
                          );
                        },
                        icon: const Icon(Icons.save_rounded, size: 18),
                        label: Text(l.saveEdits),
                      ),
                    ],
                  );
                },
              ),
            );
          },
        );
      },
    );
  }

  List<Widget> _subtitleControls(NaraPalette p, L10n l) {
    return <Widget>[
      Row(
        children: <Widget>[
          Expanded(
            child: _dropdown(
              p: p,
              label: l.subtitlePosition,
              value: c.subtitlePosition,
              items: <DropdownMenuItem<String>>[
                DropdownMenuItem<String>(
                    value: 'bottom', child: Text(l.positionBottom)),
                DropdownMenuItem<String>(
                    value: 'middle', child: Text(l.positionMiddle)),
                DropdownMenuItem<String>(
                    value: 'top', child: Text(l.positionTop)),
              ],
              onChanged: c.busy ? null : c.setSubtitlePosition,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _dropdown(
              p: p,
              label: l.subtitleAlign,
              value: c.subtitleAlign,
              items: <DropdownMenuItem<String>>[
                DropdownMenuItem<String>(
                    value: 'left', child: Text(l.alignLeft)),
                DropdownMenuItem<String>(
                    value: 'center', child: Text(l.alignCenter)),
                DropdownMenuItem<String>(
                    value: 'right', child: Text(l.alignRight)),
              ],
              onChanged: c.busy ? null : c.setSubtitleAlign,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _dropdown(
              p: p,
              label: l.subtitleMaxLines,
              value: '${c.subtitleMaxLines}',
              items: <DropdownMenuItem<String>>[
                for (final int lines in <int>[1, 2, 3])
                  DropdownMenuItem<String>(
                    value: '$lines',
                    child: Text('$lines'),
                  ),
              ],
              onChanged: c.busy
                  ? null
                  : (String value) => c.setSubtitleMaxLines(int.parse(value)),
            ),
          ),
        ],
      ),
      const SizedBox(height: 10),
      _dropdown(
        p: p,
        label: l.subtitleFormat,
        value: c.subtitleFormat.name,
        items: <DropdownMenuItem<String>>[
          DropdownMenuItem<String>(value: 'srt', child: Text(l.formatSrt)),
          DropdownMenuItem<String>(value: 'ass', child: Text(l.formatAss)),
          DropdownMenuItem<String>(value: 'vtt', child: Text(l.formatVtt)),
        ],
        onChanged: c.busy
            ? null
            : (String value) => c.setSubtitleFormat(
                  SubtitleFormat.values.firstWhere(
                    (SubtitleFormat format) => format.name == value,
                  ),
                ),
      ),
      const SizedBox(height: 10),
      Text(
        '${l.subtitleSize}: ${(c.subtitleSize * 100).toStringAsFixed(1)}%',
        style: TextStyle(fontSize: 11, color: p.muted),
      ),
      Slider(
        value: c.subtitleSize,
        min: 0.03,
        max: 0.10,
        divisions: 14,
        onChanged: c.busy ? null : c.setSubtitleSize,
      ),
      Text(l.textColor, style: TextStyle(fontSize: 11, color: p.muted)),
      const SizedBox(height: 6),
      _colourChips(
        p: p,
        l: l,
        selected: c.textColor,
        options: <int>[0xFFFFFFFF, 0xFFFFE066, 0xFF000000, 0xFFC4B5FD],
        labels: <String>[
          l.colourWhite,
          l.colourYellow,
          l.colourBlack,
          l.colourPurple,
        ],
        onSelected: c.busy ? null : c.setTextColor,
      ),
      const SizedBox(height: 10),
      Text(l.backgroundColor, style: TextStyle(fontSize: 11, color: p.muted)),
      const SizedBox(height: 6),
      _colourChips(
        p: p,
        l: l,
        selected: c.backgroundColor,
        options: <int>[0x00000000, 0xFF000000, 0xFFFFFFFF, 0xFF5B21B6],
        labels: <String>[
          l.colourTransparent,
          l.colourBlack,
          l.colourWhite,
          l.colourPurple,
        ],
        onSelected: c.busy ? null : c.setBackgroundColor,
      ),
      const SizedBox(height: 8),
      Text(
        '${l.backgroundOpacity}: ${(c.backgroundOpacity * 100).toStringAsFixed(0)}%',
        style: TextStyle(fontSize: 11, color: p.muted),
      ),
      Slider(
        value: c.backgroundOpacity,
        min: 0,
        max: 1,
        divisions: 10,
        onChanged: c.busy ? null : c.setBackgroundOpacity,
      ),
    ];
  }

  Widget _colourChips({
    required NaraPalette p,
    required L10n l,
    required int selected,
    required List<int> options,
    required List<String> labels,
    required ValueChanged<int>? onSelected,
  }) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: <Widget>[
        for (var i = 0; i < options.length; i++)
          ChoiceChip(
            label: Text(labels[i], style: const TextStyle(fontSize: 11)),
            selected: selected == options[i],
            onSelected: onSelected == null ? null : (_) => onSelected(options[i]),
            avatar: CircleAvatar(
              backgroundColor: Color(options[i]),
              radius: 7,
            ),
            selectedColor: p.teal.withValues(alpha: 0.16),
            checkmarkColor: p.teal,
          ),
      ],
    );
  }

  Future<void> _openVoices() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => VoicesScreen(controller: c.studio),
      ),
    );
    if (mounted) setState(() {});
  }

  Widget _voiceCard(NaraPalette p, L10n l) {
    final voices = c.studio.installed;
    return _Card(
      p: p,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _title(l, 'Voice / narration'),
          Text(
            'Engine: Nara (offline)',
            style: TextStyle(fontSize: 12, color: p.muted),
          ),
          const SizedBox(height: 4),
          Text(
            c.studio.maleVoice != null && c.studio.femaleVoice != null
                ? 'Auto: ♂ ${c.studio.maleVoice!.name} · ♀ ${c.studio.femaleVoice!.name}'
                : 'ကျား/မ voice ၂ ခု install ထားရင် on-device ASR ရဲ့ speaker '
                    'အလိုက် narration ကို အလိုအလျောက် ပြောင်းပါမယ်။',
            style: TextStyle(
              fontFamily: l.isMyanmar ? kMyanmarFont : null,
              fontSize: 10.5,
              height: 1.5,
              color: p.muted,
            ),
          ),
          const SizedBox(height: 8),
          if (voices.isEmpty)
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    'No Nara voice pack is installed yet.',
                    style: TextStyle(fontSize: 12, color: p.muted),
                  ),
                ),
                FilledButton.tonalIcon(
                  onPressed: c.busy ? null : _openVoices,
                  icon: const Icon(Icons.download_rounded, size: 17),
                  label: const Text('Open voices'),
                ),
              ],
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: voices.map((voice) {
                final bool on = c.studio.voice?.id == voice.voice.id;
                return InkWell(
                  onTap: c.busy
                      ? null
                      : () async {
                          await c.studio.selectVoice(voice.voice);
                          if (mounted) setState(() {});
                        },
                  borderRadius: BorderRadius.circular(9),
                  child: Container(
                    width: 112,
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: on ? p.teal.withValues(alpha: 0.12) : p.cream,
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(
                        color: on ? p.teal : p.muted.withValues(alpha: 0.25),
                        width: on ? 2 : 1,
                      ),
                    ),
                    child: Text(
                      voice.voice.name,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: p.ink,
                      ),
                    ),
                  ),
                );
              }).toList(growable: false),
            ),
          const SizedBox(height: 6),
          Text(
            '${voices.length} voices · '
            '${c.narrationEnabled ? 'narration on' : 'narration off'}',
            style: TextStyle(fontSize: 10.5, color: p.muted),
          ),
        ],
      ),
    );
  }

  String _sceneTime(int ms) {
    final int total = (ms / 1000).round();
    final int minutes = total ~/ 60;
    final int seconds = total % 60;
    return '${minutes.toString().padLeft(2, '0')}:'
        '${seconds.toString().padLeft(2, '0')}';
  }

  Future<void> _editSceneRange(RecapScene scene, int index) async {
    final int limit = c.videoDurationMs > 0 ? c.videoDurationMs : scene.endMs;
    double start = scene.startMs.toDouble();
    double end = scene.endMs.toDouble();
    await showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) => StatefulBuilder(
        builder: (BuildContext context, StateSetter setLocal) => AlertDialog(
          title: const Text('Scene ချိန်ညှိ'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text('${_sceneTime(start.round())} – ${_sceneTime(end.round())}'),
              RangeSlider(
                min: 0,
                max: limit.toDouble().clamp(1, double.infinity),
                values: RangeValues(
                  start.clamp(0, limit.toDouble()),
                  end.clamp(0, limit.toDouble()),
                ),
                labels: RangeLabels(
                  _sceneTime(start.round()),
                  _sceneTime(end.round()),
                ),
                onChanged: (RangeValues values) => setLocal(() {
                  start = values.start;
                  end = values.end;
                }),
              ),
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                c.updateSceneRange(index, start.round(), end.round());
                Navigator.pop(dialogContext);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _splitScene(RecapScene scene, int index) async {
    final int min = scene.startMs + 300;
    final int max = scene.endMs - 300;
    if (max <= min) return;
    double at = ((scene.startMs + scene.endMs) / 2)
        .clamp(min.toDouble(), max.toDouble());
    await showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) => StatefulBuilder(
        builder: (BuildContext context, StateSetter setLocal) => AlertDialog(
          title: const Text('Scene ခွဲ'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(_sceneTime(at.round())),
              Slider(
                min: min.toDouble(),
                max: max.toDouble(),
                value: at.clamp(min.toDouble(), max.toDouble()),
                label: _sceneTime(at.round()),
                onChanged: (double value) => setLocal(() => at = value),
              ),
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                c.splitScene(index, at.round());
                Navigator.pop(dialogContext);
              },
              child: const Text('Split'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _scenesCard(NaraPalette p, L10n l) {
    final int selected =
        c.scenes.where((RecapScene scene) => scene.selected).length;
    return _Card(
      p: p,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _title(l, 'Scenes'),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  c.scenes.isEmpty
                      ? 'Detect scenes to choose which parts go into the recap.'
                      : '${c.scenes.length} scenes · $selected selected',
                  style: TextStyle(
                    fontFamily: l.isMyanmar ? kMyanmarFont : null,
                    fontSize: 12,
                    height: 1.5,
                    color: p.muted,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.tonalIcon(
                onPressed: c.detectingScenes ? null : c.detectScenes,
                icon: c.detectingScenes
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.grid_view_rounded, size: 17),
                label: Text(c.detectingScenes ? 'Detecting…' : 'Detect'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  'Scene sensitivity',
                  style: TextStyle(
                    fontFamily: l.isMyanmar ? kMyanmarFont : null,
                    fontSize: 12,
                    color: p.ink,
                  ),
                ),
              ),
              Text(
                '${(c.sceneThreshold * 100).round()}%',
                style: TextStyle(fontSize: 11.5, color: p.muted),
              ),
            ],
          ),
          Slider(
            value: c.sceneThreshold,
            min: 0.12,
            max: 0.6,
            divisions: 24,
            onChanged: c.detectingScenes ? null : c.setSceneThreshold,
          ),
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  'Max scenes',
                  style: TextStyle(
                    fontFamily: l.isMyanmar ? kMyanmarFont : null,
                    fontSize: 12,
                    color: p.ink,
                  ),
                ),
              ),
              Text(
                '${c.sceneMax}',
                style: TextStyle(fontSize: 11.5, color: p.muted),
              ),
            ],
          ),
          Slider(
            value: c.sceneMax.toDouble(),
            min: 4,
            max: 60,
            divisions: 56,
            onChanged: c.detectingScenes
                ? null
                : (double value) => c.setSceneMax(value.round()),
          ),
          if (c.scenes.isNotEmpty) ...<Widget>[
            const SizedBox(height: 6),
            Row(
              children: <Widget>[
                TextButton(
                  onPressed: c.busy ? null : () => c.setAllScenes(true),
                  child: const Text('Select all'),
                ),
                TextButton(
                  onPressed: c.busy ? null : () => c.setAllScenes(false),
                  child: const Text('Clear'),
                ),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: c.scenes
                  .asMap()
                  .entries
                  .map((MapEntry<int, RecapScene> entry) =>
                      _sceneTile(p, entry.key, entry.value))
                  .toList(growable: false),
            ),
          ],
        ],
      ),
    );
  }

  Widget _sceneTile(NaraPalette p, int index, RecapScene scene) {
    return SizedBox(
      width: 132,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Stack(
            children: <Widget>[
              GestureDetector(
                onTap: c.busy ? null : () => c.toggleScene(index),
                child: Container(
                  height: 74,
                  width: double.infinity,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: p.cream,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: scene.selected
                          ? p.teal
                          : p.muted.withValues(alpha: 0.25),
                      width: scene.selected ? 2 : 1,
                    ),
                  ),
                  child: scene.thumbPath.isEmpty
                      ? Center(
                          child: Icon(Icons.movie_outlined, color: p.muted),
                        )
                      : Image.file(
                          File(scene.thumbPath),
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Center(
                            child: Icon(Icons.movie_outlined, color: p.muted),
                          ),
                        ),
                ),
              ),
              Positioned(
                top: 2,
                right: 2,
                child: GestureDetector(
                  onTap: c.busy ? null : () => c.deleteScene(index),
                  child: Container(
                    padding: const EdgeInsets.all(2),
                    decoration: const BoxDecoration(
                      color: Colors.black54,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.close_rounded,
                      size: 14,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
              if (scene.selected)
                Positioned(
                  left: 4,
                  bottom: 4,
                  child: Icon(
                    Icons.check_circle_rounded,
                    size: 17,
                    color: p.teal,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            scene.clock,
            style: TextStyle(fontSize: 10.5, color: p.muted),
          ),
          Row(
            children: <Widget>[
              IconButton(
                onPressed:
                    c.busy ? null : () => _editSceneRange(scene, index),
                icon: const Icon(Icons.tune_rounded, size: 16),
                tooltip: 'Trim',
                padding: EdgeInsets.zero,
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
              ),
              IconButton(
                onPressed: c.busy || scene.durationMs < 700
                    ? null
                    : () => _splitScene(scene, index),
                icon: const Icon(Icons.content_cut_rounded, size: 16),
                tooltip: 'Split',
                padding: EdgeInsets.zero,
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _promptGallery(NaraPalette p, L10n l) {
    return _Card(
      p: p,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          InkWell(
            onTap: () => setState(() => _promptsOpen = !_promptsOpen),
            borderRadius: BorderRadius.circular(8),
            child: Row(
              children: <Widget>[
                Expanded(child: _title(l, l.promptGallery)),
                Icon(
                  _promptsOpen
                      ? Icons.expand_less_rounded
                      : Icons.expand_more_rounded,
                  color: p.muted,
                ),
              ],
            ),
          ),
          if (_promptsOpen) ...<Widget>[
            const SizedBox(height: 4),
            Text(
              c.selectedPrompt?.prompt ?? l.promptHint,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: l.isMyanmar ? kMyanmarFont : null,
                fontSize: 11.5,
                height: 1.55,
                color: p.muted,
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 166,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: c.prompts.length,
                separatorBuilder: (BuildContext _, int __) =>
                    const SizedBox(width: 10),
                itemBuilder: (BuildContext context, int index) {
                  final RecapPrompt prompt = c.prompts[index];
                  return _PromptTile(
                    p: p,
                    prompt: prompt,
                    selected: prompt.id == c.selectedPromptId,
                    onTap: c.busy ? null : () => c.selectPrompt(prompt.id),
                    onPreview: c.busy || prompt.demoVideo == null
                        ? null
                        : () => _openVideo(
                              assetPath: 'assets/${prompt.demoVideo}',
                              title: prompt.name,
                            ),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _effectsCard(NaraPalette p, L10n l) {
    final List<RecapEffect> available = c.availableEffects;
    return _Card(
      p: p,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          InkWell(
            onTap: () => setState(() => _effectsOpen = !_effectsOpen),
            borderRadius: BorderRadius.circular(8),
            child: Row(
              children: <Widget>[
                Expanded(child: _title(l, l.effectsMotion)),
                Text(
                  '${l.effectsSelected}: ${c.selectedEffectIds.length}',
                  style: TextStyle(fontSize: 11, color: p.muted),
                ),
                const SizedBox(width: 4),
                Icon(
                  _effectsOpen
                      ? Icons.expand_less_rounded
                      : Icons.expand_more_rounded,
                  color: p.muted,
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Colour grades preview live; particles and transitions apply on render.',
            style: TextStyle(fontSize: 10.5, color: p.muted),
          ),
          if (_effectsOpen) ...<Widget>[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: available.map((RecapEffect effect) {
                final bool selected = c.selectedEffectIds.contains(effect.id);
                return FilterChip(
                  label: Text(
                    effect.name,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontFamily: l.isMyanmar ? kMyanmarFont : null,
                      color: selected ? p.tealDeep : p.ink,
                    ),
                  ),
                  selected: selected,
                  onSelected: c.busy ? null : (_) => c.toggleEffect(effect.id),
                  selectedColor: p.teal.withValues(alpha: 0.18),
                  checkmarkColor: p.teal,
                  backgroundColor: p.ink.withValues(alpha: 0.03),
                  side: BorderSide(
                    color: selected
                        ? p.teal.withValues(alpha: 0.55)
                        : p.ink.withValues(alpha: 0.08),
                  ),
                  showCheckmark: true,
                );
              }).toList(growable: false),
            ),
            const SizedBox(height: 8),
            Text(
              '${l.effectIntensity}: '
              '${(c.effectIntensity * 100).toStringAsFixed(0)}%',
              style: TextStyle(fontSize: 11, color: p.muted),
            ),
            Slider(
              value: c.effectIntensity,
              min: 0,
              max: 1,
              divisions: 10,
              onChanged: c.busy ? null : c.setEffectIntensity,
            ),
          ],
        ],
      ),
    );
  }

  Widget _fontPicker(NaraPalette p) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: recapFonts.map((RecapFontOption f) {
        final bool on = c.fontId == f.id;
        return InkWell(
          onTap: c.busy ? null : () => c.setFont(f.id),
          borderRadius: BorderRadius.circular(9),
          child: Container(
            width: 64,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: on ? p.teal.withValues(alpha: 0.12) : p.cream,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(
                color: on ? p.teal : p.muted.withValues(alpha: 0.25),
                width: on ? 2 : 1,
              ),
            ),
            child: Text(
              'မင်္ဂလာပါ',
              maxLines: 1,
              overflow: TextOverflow.clip,
              style: TextStyle(
                fontFamily: f.family,
                fontSize: 12,
                height: 1.15,
                color: p.ink,
              ),
            ),
          ),
        );
      }).toList(growable: false),
    );
  }

  List<MapEntry<String, String>> _transitionOptions(L10n l) {
    return <MapEntry<String, String>>[
      MapEntry<String, String>('none', l.animNone),
      MapEntry<String, String>('fade', l.animFade),
      MapEntry<String, String>('slide_up', l.animSlideUp),
      MapEntry<String, String>('slide_left', l.animSlideLeft),
      MapEntry<String, String>('pop', l.animPop),
      MapEntry<String, String>('blur_in', l.animBlurIn),
      MapEntry<String, String>('bounce', l.animBounce),
      MapEntry<String, String>('rotate', l.animRotate),
      MapEntry<String, String>('zoom_out', l.animZoomOut),
      MapEntry<String, String>('typewriter', l.animTypewriter),
      MapEntry<String, String>('karaoke', l.animKaraoke),
    ];
  }

  Widget _transitionCards(NaraPalette p, L10n l) {
    return Wrap(
      spacing: 5,
      runSpacing: 5,
      children: _transitionOptions(l)
          .map((MapEntry<String, String> option) => _TransitionCard(
                palette: p,
                animation: option.key,
                label: option.value,
                selected: c.subtitleAnimation == option.key,
                onTap: c.busy
                    ? null
                    : () => c.setSubtitleAnimation(option.key),
              ))
          .toList(growable: false),
    );
  }

  Widget _titleTextCard(NaraPalette p, L10n l) {
    return _Card(
      p: p,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _title(l, l.recapTitleLabel),
          const SizedBox(height: 8),
          TextField(
            controller: _titleCtrl,
            focusNode: _titleFocus,
            enabled: !c.busy,
            onChanged: c.setTitle,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              hintText: l.recapTitleLabel,
              isDense: true,
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _styleCard(NaraPalette p, L10n l) {
    return _Card(
      p: p,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _title(l, l.styleOptions),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      l.subtitleFont,
                      style: TextStyle(fontSize: 10, color: p.muted),
                    ),
                    const SizedBox(height: 5),
                    _fontPicker(p),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      l.textTransitions,
                      style: TextStyle(fontSize: 10, color: p.muted),
                    ),
                    const SizedBox(height: 5),
                    _transitionCards(p, l),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _dropdown(
            p: p,
            label: l.outputSize,
            value: c.resolutionId,
            items: recapResolutions
                .map((RecapResolution r) => DropdownMenuItem<String>(
                      value: r.id,
                      child: Text(r.label),
                    ))
                .toList(growable: false),
            onChanged: c.busy ? null : c.setResolution,
          ),
          const SizedBox(height: 6),
          Text(
            '${l.outputSize}: ${c.effectiveResolution.label}'
            ' · ${l.sourceOrientation}',
            style: TextStyle(fontSize: 11, color: p.muted),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _watermarkCtrl,
            focusNode: _watermarkFocus,
            enabled: !c.busy && _canEditWatermark,
            onChanged: c.setWatermark,
            decoration: InputDecoration(
              labelText: l.watermarkLabel,
              isDense: true,
              suffixIcon: _canEditWatermark
                  ? null
                  : const Icon(Icons.lock_outline_rounded, size: 18),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          if (!_canEditWatermark) ...<Widget>[
            const SizedBox(height: 4),
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    l.watermarkLocked,
                    style: TextStyle(
                      fontFamily: l.isMyanmar ? kMyanmarFont : null,
                      fontSize: 11.5,
                      height: 1.5,
                      color: p.muted,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: widget.activation.connectAdmin,
                  child: Text(l.connectAdmin),
                ),
              ],
            ),
          ],
          const SizedBox(height: 4),
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  l.narrationLabel,
                  style: TextStyle(
                    fontFamily: l.isMyanmar ? kMyanmarFont : null,
                    fontSize: 13,
                  ),
                ),
              ),
              Switch(
                value: c.narrationEnabled,
                onChanged: c.busy ? null : c.setNarration,
                activeTrackColor: p.teal,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _dropdown({
    required NaraPalette p,
    required String label,
    required String value,
    required List<DropdownMenuItem<String>> items,
    required ValueChanged<String>? onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(label, style: TextStyle(fontSize: 11, color: p.muted)),
        const SizedBox(height: 4),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: p.ink.withValues(alpha: 0.12)),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: value,
              isExpanded: true,
              isDense: true,
              items: items,
              onChanged: onChanged == null ? null : (String? v) {
                if (v != null) onChanged(v);
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _renderCard(NaraPalette p, L10n l) {
    return _Card(
      p: p,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _title(l, l.renderRecap),
          const SizedBox(height: 6),
          Text(
            '${l.recapTarget}: '
            '${recapDurationLabel(c.targetSeconds.round(), myanmar: l.isMyanmar)} · '
            '${l.cuesSelected}: ${c.selectedCount} · Auto Script မှာ ရွေးပါ',
            style: TextStyle(
              fontFamily: l.isMyanmar ? kMyanmarFont : null,
              fontSize: 11,
              color: p.muted,
            ),
          ),
          if (c.script.isNotEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: p.ink.withValues(alpha: 0.035),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                c.script,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: kMyanmarFont,
                  fontSize: 11.5,
                  height: 1.6,
                  color: p.ink,
                ),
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
                      l.streamCopyTitle,
                      style: TextStyle(
                        fontFamily: l.isMyanmar ? kMyanmarFont : null,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: p.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      c.streamCopyFailed
                          ? 'ဒီဖုန်းမှာ Stream Copy မရပါ — re-encode နဲ့ ထုတ်ပါမယ်။'
                          : c.narrationEnabled && c.selectedCues.isNotEmpty
                              ? 'Nara အသံ ပါလို့ Stream Copy မသုံးနိုင်ပါ။'
                              : l.streamCopyBody,
                      style: TextStyle(
                        fontFamily: l.isMyanmar ? kMyanmarFont : null,
                        fontSize: 10,
                        height: 1.5,
                        color: p.muted,
                      ),
                    ),
                  ],
                ),
              ),
              Switch(
                value: c.streamCopy,
                onChanged: c.busy ||
                        c.streamCopyFailed ||
                        (c.narrationEnabled && c.selectedCues.isNotEmpty)
                    ? null
                    : c.setStreamCopy,
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (c.busy) ...<Widget>[
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: c.renderProgress == 0 ? null : c.renderProgress,
                minHeight: 8,
                backgroundColor: p.goldSoft,
              ),
            ),
            const SizedBox(height: 8),
            _ProcessingScript(
              stages: l.processingStages,
              stage: c.renderStage,
              progress: c.renderProgress,
              myanmar: l.isMyanmar,
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: c.cancelRender,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 30),
                  textStyle: const TextStyle(fontSize: 11.5),
                ),
                child: Text(l.cancelRender),
              ),
            ),
          ] else
            FilledButton.icon(
              onPressed: c.selectedCount == 0 ||
                      c.videoUri == null ||
                      c.quota.remaining(QuotaFeature.recap) == 0
                  ? null
                  : c.generate,
              icon: Icon(
                c.streamCopy ? Icons.bolt_rounded : Icons.movie_filter_rounded,
                size: 18,
              ),
              label: Text(c.streamCopy ? l.streamCopyRender : l.renderRecap),
            ),
          if (c.quota.remaining(QuotaFeature.recap) == 0)
            TextButton.icon(
              onPressed: () => showPaymentDialog(
                context,
                widget.activation,
                message: l.quotaExhaustedBody,
              ),
              icon: const Icon(Icons.payment_rounded, size: 18),
              label: Text(l.paymentNow),
            ),
          if (c.output != null) ...<Widget>[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: p.teal.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    l.recapVideoReady,
                    style: TextStyle(
                      fontFamily: l.isMyanmar ? kMyanmarFont : null,
                      fontWeight: FontWeight.w700,
                      color: p.tealDeep,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${_duration(c.output!.durationMs)} · ${c.output!.width}×${c.output!.height}',
                    style: TextStyle(fontSize: 11.5, color: p.muted),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: <Widget>[
                      OutlinedButton.icon(
                        onPressed: () => _openVideo(
                          filePath: c.output!.path,
                          title: l.recapVideoReady,
                        ),
                        style: _smallButtonStyle,
                        icon: const Icon(Icons.play_arrow_rounded, size: 16),
                        label: Text(l.watchVideo),
                      ),
                      OutlinedButton.icon(
                        onPressed: () async {
                          final List<String> paths = await c.saveOutput();
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('${l.savedTo}: ${paths.join(', ')}'),
                            ),
                          );
                        },
                        style: _smallButtonStyle,
                        icon: const Icon(Icons.download_rounded, size: 16),
                        label: Text(l.save),
                      ),
                      OutlinedButton.icon(
                        onPressed: c.shareOutput,
                        style: _smallButtonStyle,
                        icon: const Icon(Icons.share_outlined, size: 16),
                        label: Text(l.share),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            l.recapHowItWorks,
            style: TextStyle(
              fontFamily: l.isMyanmar ? kMyanmarFont : null,
              fontSize: 11.5,
              height: 1.6,
              color: p.muted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _title(L10n l, String text) {
    return Text(
      text,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontFamily: l.isMyanmar ? kMyanmarFont : null,
        fontSize: 13.5,
        fontWeight: FontWeight.w800,
      ),
    );
  }

  Widget _banner(String message, NaraPalette p, {required bool error}) {
    final Color bg =
        error ? p.goldSoft.withValues(alpha: 0.25) : p.teal.withValues(alpha: 0.12);
    final Color fg = error ? p.gold : p.teal;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: fg.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: SelectableText(
              message,
              style: TextStyle(fontSize: 12.5, color: fg),
            ),
          ),
          if (error)
            IconButton(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: message));
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Error copied')),
                );
              },
              tooltip: 'Copy',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 30, height: 30),
              visualDensity: VisualDensity.compact,
              icon: Icon(Icons.copy_rounded, size: 16, color: fg),
            ),
        ],
      ),
    );
  }
}

class _PromptTile extends StatelessWidget {
  const _PromptTile({
    required this.p,
    required this.prompt,
    required this.selected,
    required this.onTap,
    required this.onPreview,
  });

  final NaraPalette p;
  final RecapPrompt prompt;
  final bool selected;
  final VoidCallback? onTap;
  final VoidCallback? onPreview;

  @override
  Widget build(BuildContext context) {
    final Color fg = selected ? p.onTeal : p.ink;
    return SizedBox(
      width: 184,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            gradient: selected
                ? LinearGradient(colors: <Color>[p.gold, p.teal])
                : null,
            color: selected ? null : p.ink.withValues(alpha: 0.03),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected ? p.gold : p.ink.withValues(alpha: 0.08),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Icon(Icons.auto_awesome, size: 16, color: fg),
                  const Spacer(),
                  if (onPreview != null)
                    SizedBox(
                      width: 26,
                      height: 26,
                      child: IconButton(
                        onPressed: onPreview,
                        padding: EdgeInsets.zero,
                        iconSize: 18,
                        icon: Icon(
                          Icons.play_circle_outline_rounded,
                          color: fg,
                        ),
                        tooltip: 'Demo',
                      ),
                    ),
                  if (selected) Icon(Icons.check_circle, size: 16, color: fg),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                prompt.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: fg,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                prompt.category.toUpperCase(),
                style: TextStyle(
                  fontSize: 9.5,
                  letterSpacing: 0.6,
                  fontWeight: FontWeight.w700,
                  color: fg.withValues(alpha: 0.75),
                ),
              ),
              const SizedBox(height: 6),
              Expanded(
                child: Text(
                  prompt.description,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    height: 1.45,
                    color: fg.withValues(alpha: 0.85),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({
    required this.p,
    required this.child,
    this.padding = const EdgeInsets.all(14),
  });

  final NaraPalette p;
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => NaraCard(padding: padding, child: child);
}

/// Cycles through the render stages while the recap is being produced, so the
/// waiting state reads like a processing script instead of a frozen bar.
class _ProcessingScript extends StatefulWidget {
  const _ProcessingScript({
    required this.stages,
    required this.stage,
    required this.progress,
    required this.myanmar,
  });

  final List<String> stages;
  final String stage;
  final double progress;
  final bool myanmar;

  @override
  State<_ProcessingScript> createState() => _ProcessingScriptState();
}

class _ProcessingScriptState extends State<_ProcessingScript>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  )..repeat();
  Timer? _timer;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 1300), (_) {
      if (!mounted || widget.stages.isEmpty) return;
      setState(() => _index = (_index + 1) % widget.stages.length);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final String script = widget.stages.isEmpty
        ? ''
        : widget.stages[_index % widget.stages.length];
    final String stage = widget.stage.trim();
    final String percent = (widget.progress * 100).toStringAsFixed(0);
    return Row(
      children: <Widget>[
        RotationTransition(
          turns: _spin,
          child: Icon(Icons.movie_filter_rounded, size: 18, color: p.gold),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                '$script…',
                style: TextStyle(
                  fontFamily: widget.myanmar ? kMyanmarFont : null,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: p.ink,
                ),
              ),
              Text(
                stage.isEmpty ? '$percent%' : '$stage · $percent%',
                style: TextStyle(fontSize: 10.5, color: p.muted),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// One editable SRT cue. The controller keeps its own text so the list can
/// rebuild on every keystroke without losing the cursor.
class _CueTile extends StatefulWidget {
  const _CueTile({
    super.key,
    required this.p,
    required this.index,
    required this.cue,
    required this.myanmar,
    required this.onText,
    this.onGender,
  });

  final NaraPalette p;
  final int index;
  final SrtCue cue;
  final bool myanmar;
  final ValueChanged<String> onText;
  final ValueChanged<String?>? onGender;

  @override
  State<_CueTile> createState() => _CueTileState();
}

class _CueTileState extends State<_CueTile> {
  late final TextEditingController _text =
      TextEditingController(text: widget.cue.text);
  final FocusNode _focus = FocusNode();

  @override
  void didUpdateWidget(covariant _CueTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_focus.hasFocus && _text.text != widget.cue.text) {
      _text.text = widget.cue.text;
    }
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  String _time(int ms) {
    final int seconds = ms ~/ 1000;
    final int minutes = seconds ~/ 60;
    final int rest = seconds % 60;
    return '$minutes:${rest.toString().padLeft(2, '0')}';
  }

  Widget _genderDot(String value, IconData icon, Color color) {
    final bool on = widget.cue.gender == value;
    return GestureDetector(
      onTap: widget.onGender == null ? null : () => widget.onGender!(value),
      child: Container(
        width: 24,
        height: 20,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: on ? color.withValues(alpha: 0.16) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: on ? color : widget.p.ink.withValues(alpha: 0.10),
          ),
        ),
        child: Icon(icon, size: 13, color: on ? color : widget.p.muted),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = widget.p;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
      decoration: BoxDecoration(
        color: p.ink.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: p.ink.withValues(alpha: 0.07)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Text(
                '#${widget.index + 1}',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: p.teal,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '${_time(widget.cue.startMs)} → ${_time(widget.cue.endMs)}',
                style: TextStyle(fontSize: 10.5, color: p.muted),
              ),
              const Spacer(),
              _genderDot('male', Icons.male_rounded, p.teal),
              const SizedBox(width: 4),
              _genderDot('female', Icons.female_rounded, p.gold),
            ],
          ),
          TextField(
            controller: _text,
            focusNode: _focus,
            minLines: 1,
            maxLines: 3,
            style: TextStyle(
              fontFamily: widget.myanmar ? kMyanmarFont : null,
              fontSize: 12.5,
              height: 1.5,
            ),
            decoration: const InputDecoration(
              isDense: true,
              border: InputBorder.none,
              hintText: 'Subtitle text',
            ),
            onChanged: widget.onText,
          ),
        ],
      ),
    );
  }
}


class _TransitionCard extends StatefulWidget {
  const _TransitionCard({
    required this.palette,
    required this.animation,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final NaraPalette palette;
  final String animation;
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  State<_TransitionCard> createState() => _TransitionCardState();
}

class _TransitionCardState extends State<_TransitionCard>
    with SingleTickerProviderStateMixin {
  static const String _sample = 'Zero Recap';
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void initState() {
    super.initState();
    if (widget.selected) _controller.forward(from: 0);
  }

  @override
  void didUpdateWidget(covariant _TransitionCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selected && !oldWidget.selected) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _play() {
    if (widget.onTap == null) return;
    _controller.forward(from: 0);
  }

  Widget _animatedText(Color color) {
    final double t = Curves.easeOut.transform(_controller.value);
    Widget text = Text(
      widget.animation == 'typewriter'
          ? _sample.substring(
              0,
              (_sample.length * _controller.value).round().clamp(0, _sample.length),
            )
          : _sample,
      maxLines: 1,
      overflow: TextOverflow.clip,
      style: TextStyle(
        fontSize: 8,
        fontWeight: FontWeight.w700,
        color: color,
      ),
    );
    switch (widget.animation) {
      case 'none':
        return text;
      case 'fade':
        return Opacity(opacity: t, child: text);
      case 'slide_up':
        return Transform.translate(
          offset: Offset(0, (1 - t) * 14),
          child: Opacity(opacity: t, child: text),
        );
      case 'slide_left':
        return Transform.translate(
          offset: Offset((1 - t) * 16, 0),
          child: Opacity(opacity: t, child: text),
        );
      case 'pop':
        return Transform.scale(
          scale: 0.72 + 0.28 * Curves.elasticOut.transform(_controller.value),
          child: Opacity(opacity: t, child: text),
        );
      case 'blur_in':
        return Transform.scale(
          scale: 0.96 + 0.04 * t,
          child: Opacity(opacity: t, child: text),
        );
      case 'bounce':
        final double bounce = Curves.elasticOut.transform(_controller.value);
        return Transform.translate(
          offset: Offset(0, (1 - bounce) * -10),
          child: Opacity(opacity: t, child: text),
        );
      case 'rotate':
        return Transform.rotate(
          angle: (1 - t) * -0.18,
          child: Opacity(opacity: t, child: text),
        );
      case 'zoom_out':
        return Transform.scale(
          scale: 1.3 - 0.3 * t,
          child: Opacity(opacity: t, child: text),
        );
      case 'karaoke':
        return Transform.scale(
          scale: 0.95 + 0.05 * t,
          child: Opacity(opacity: t, child: text),
        );
      default:
        return Opacity(opacity: t, child: text);
    }
  }

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = widget.palette;
    final bool on = widget.selected;
    return MouseRegion(
      onEnter: (_) => _play(),
      child: GestureDetector(
        onTap: () {
          widget.onTap?.call();
          _play();
        },
        child: Container(
          width: 64,
          height: 32,
          clipBehavior: Clip.antiAlias,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? p.teal.withValues(alpha: 0.12) : p.cream,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: on ? p.teal : p.muted.withValues(alpha: 0.25),
              width: on ? 2 : 1,
            ),
          ),
          child: AnimatedBuilder(
            animation: _controller,
            builder: (BuildContext context, Widget? _) {
              return Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  _animatedText(on ? p.teal : p.ink),
                  const SizedBox(height: 2),
                  Text(
                    widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.clip,
                    style: TextStyle(
                      fontSize: 6.5,
                      letterSpacing: 0.02,
                      color: p.muted,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
