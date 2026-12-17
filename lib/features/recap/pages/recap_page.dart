import 'dart:async';
import 'dart:io';

import 'package:audio_waveforms/audio_waveforms.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';
import 'package:record/record.dart';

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
import 'package:nara_tts/features/recap/widgets/editor_timeline.dart';
import 'package:nara_tts/features/recap/widgets/motion_library_panel.dart';
import 'package:nara_tts/features/recap/pages/video_preview_page.dart';
import 'package:nara_tts/features/recap/providers/recap_controller.dart';
import 'package:nara_tts/features/recap/services/recap_script_service.dart';
import 'package:nara_tts/features/voices/voice_page.dart';
import 'package:nara_tts/features/tts/services/nara_frontend.dart';

enum RecapWorkspaceMode { full, motion, movie, recap, render }

class RecapPage extends StatefulWidget {
  const RecapPage({
    super.key,
    required this.controller,
    required this.activation,
    this.overlayEditor,
    this.mode = RecapWorkspaceMode.full,
    this.showBack = true,
    this.embedded = false,
  });

  final RecapController controller;
  final ActivationController activation;
  final ImageEditorController? overlayEditor;
  final RecapWorkspaceMode mode;
  final bool showBack;
  final bool embedded;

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
  bool _subtitleOpen = false;
  String _tool = 'recap';
  final GlobalKey<OverlayToolsPanelState> _overlayKey =
      GlobalKey<OverlayToolsPanelState>();
  final GlobalKey<RecapLivePreviewState> _previewKey =
      GlobalKey<RecapLivePreviewState>();
  final PlayerController _wavePlayer = PlayerController();
  AudioRecorder? _recorder;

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
    _wavePlayer.dispose();
    _recorder?.dispose();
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
    if (widget.mode != RecapWorkspaceMode.full) {
      if (widget.embedded) return _editorBody(context);
      return _editorScaffold(context);
    }
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    return Scaffold(
      backgroundColor: p.cream,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: Column(
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 6, 10, 0),
                  child: _recapTopBar(p, l),
                ),
                if (c.loading)
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: LinearProgressIndicator(minHeight: 2),
                  ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(10, 6, 10, 16),
                    children: <Widget>[
                      _liveBox(p, l),
                      const SizedBox(height: 6),
                      _subtitleStreamBox(p, l),
                      const SizedBox(height: 6),
                      _timelineBox(p, l),
                      const SizedBox(height: 6),
                      _toolButtons(p, l),
                      const SizedBox(height: 6),
                      _renderSystem(p, l),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _recapTopBar(NaraPalette p, L10n l) {
    return Row(
      children: <Widget>[
        NaraSvgBadge(svg: 'recap', size: 34),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Recap Studio',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: l.isMyanmar ? kMyanmarFont : null,
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                  color: p.ink,
                ),
              ),
              Text(
                c.videoName ?? 'Offline editor',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: l.isMyanmar ? kMyanmarFont : null,
                  fontSize: 9.5,
                  color: p.muted,
                ),
              ),
            ],
          ),
        ),
        _modeChip(p, 'offline', 'Offline'),
        const SizedBox(width: 4),
        _modeChip(p, 'online', 'Online'),
        IconButton(
          onPressed: c.busy ? null : () => c.toggleEffect('scene_transitions'),
          tooltip: 'Wiper',
          visualDensity: VisualDensity.compact,
          icon: Icon(
            Icons.swipe_rounded,
            size: 19,
            color: c.selectedEffectIds.contains('scene_transitions')
                ? p.teal
                : p.muted,
          ),
        ),
        IconButton(
          onPressed: c.busy ? null : c.translateCues,
          tooltip: 'Translate',
          visualDensity: VisualDensity.compact,
          icon: Icon(Icons.translate_rounded, size: 19, color: p.teal),
        ),
      ],
    );
  }

  Widget _modeChip(NaraPalette p, String mode, String label) {
    final bool on = c.systemMode == mode;
    return InkWell(
      onTap: c.busy ? null : () => c.setSystemMode(mode),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
        decoration: BoxDecoration(
          color: on ? p.teal : p.cream,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: on ? p.teal : p.ink.withValues(alpha: 0.08),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 8.5,
            fontWeight: FontWeight.w700,
            color: on ? p.onTeal : p.muted,
          ),
        ),
      ),
    );
  }

  Widget _liveBox(NaraPalette p, L10n l) {
    return NaraCard(
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _layoutChips(p, l),
          const SizedBox(height: 4),
          _preview(p, l),
        ],
      ),
    );
  }

  Widget _layoutChips(NaraPalette p, L10n l) {
    const List<(String, String)> targets = <(String, String)>[
      ('title', 'Title'),
      ('subtitle', 'Subtitles'),
      ('watermark', 'Watermark'),
      ('logo', 'Logo'),
      ('template', 'Text cover'),
    ];
    return Wrap(
      spacing: 5,
      runSpacing: 5,
      children: targets.map(((String, String) target) {
        final bool on = c.layoutTarget == target.$1;
        return InkWell(
          onTap: c.busy ? null : () => _setLayoutTarget(target.$1),
          borderRadius: BorderRadius.circular(8),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
            decoration: BoxDecoration(
              color: on ? p.teal : p.cream,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: on ? p.teal : p.ink.withValues(alpha: 0.08),
              ),
            ),
            child: Text(
              target.$2,
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                color: on ? p.onTeal : p.muted,
              ),
            ),
          ),
        );
      }).toList(growable: false),
    );
  }

  Widget _subtitleStreamBox(NaraPalette p, L10n l) {
    return NaraCard(
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              NaraSvg('subtitle', size: 16, color: p.teal),
              const SizedBox(width: 6),
              Text(
                'Subtitles Stream',
                style: TextStyle(
                  fontFamily: l.isMyanmar ? kMyanmarFont : null,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: p.ink,
                ),
              ),
              const Spacer(),
              Text(
                '${c.cues.length} cues',
                style: TextStyle(fontSize: 9.5, color: p.muted),
              ),
              IconButton(
                onPressed: c.busy ? null : () => _openWritingDialog(p, l),
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                icon: Icon(
                  Icons.open_in_full_rounded,
                  size: 15,
                  color: p.muted,
                ),
              ),
            ],
          ),
          if (c.cues.isEmpty)
            Text(
              l.noSrt,
              style: TextStyle(
                fontFamily: l.isMyanmar ? kMyanmarFont : null,
                fontSize: 11,
                color: p.muted,
              ),
            )
          else
            SizedBox(
              height: 38,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: c.cues.length,
                separatorBuilder: (BuildContext _, int __) =>
                    const SizedBox(width: 4),
                itemBuilder: (BuildContext context, int index) {
                  final SrtCue cue = c.cues[index];
                  final bool on = c.currentCueSelectedIndex == index;
                  return InkWell(
                    onTap:
                        c.busy ? null : () => c.setCurrentPosition(cue.startMs),
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      width: 108,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: on ? p.teal.withValues(alpha: 0.14) : p.cream,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: on ? p.teal : p.ink.withValues(alpha: 0.08),
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            '${index + 1}',
                            style: TextStyle(fontSize: 7.5, color: p.muted),
                          ),
                          Text(
                            cue.text,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: l.isMyanmar ? kMyanmarFont : null,
                              fontSize: 9.5,
                              color: p.ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          const SizedBox(height: 6),
          _cueEditor(p, l),
        ],
      ),
    );
  }

  Widget _timelineBox(NaraPalette p, L10n l) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            NaraSvg('timeline', size: 16, color: p.teal),
            const SizedBox(width: 6),
            Text(
              'Upload template',
              style: TextStyle(
                fontFamily: l.isMyanmar ? kMyanmarFont : null,
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: p.ink,
              ),
            ),
            const Spacer(),
            TextButton.icon(
              onPressed: c.busy ? null : () => _openUploadSheet(p, l),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                minimumSize: const Size(0, 30),
                textStyle: const TextStyle(fontSize: 9.5),
              ),
              icon: const Icon(Icons.upload_rounded, size: 14),
              label: const Text('Add'),
            ),
          ],
        ),
        const SizedBox(height: 2),
        RecapTimeline(controller: c),
      ],
    );
  }

  Widget _toolButtons(NaraPalette p, L10n l) {
    return Row(
      children: <Widget>[
        Expanded(
          child: _toolCard(
            p,
            'upload',
            'Upload',
            'Movie · SRT · Audio\nVoice · Image',
            () => _openUploadSheet(p, l),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: _toolCard(
            p,
            'text',
            'Text tools',
            'Title · Subtitles\nAdd Text',
            () => _openTextSheet(p, l),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: _toolCard(
            p,
            'image',
            'Image tools',
            'Frame · Border\nShadow · Opacity',
            () => _openImageSheet(p, l),
          ),
        ),
      ],
    );
  }

  Widget _toolCard(
    NaraPalette p,
    String svg,
    String title,
    String subtitle,
    VoidCallback onTap,
  ) {
    return NaraCard(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      onTap: onTap,
      child: Column(
        children: <Widget>[
          NaraSvgBadge(svg: svg, size: 34),
          const SizedBox(height: 5),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              color: p.ink,
            ),
          ),
          Text(
            subtitle,
            maxLines: 2,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 7.5, height: 1.25, color: p.muted),
          ),
        ],
      ),
    );
  }

  void _openUploadSheet(NaraPalette p, L10n l) {
    showNaraSheet<void>(
      context,
      builder: (BuildContext sheet) => ListView(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
        children: <Widget>[
          const NaraSheetHeader(
            title: 'Upload',
            subtitle: 'Movie · SRT · Audio · Voice · Image',
            svg: 'upload',
          ),
          _uploadAction('Movie', 'movie', 'Import a video', () {
            Navigator.of(sheet).pop();
            c.pickVideo();
          }),
          _uploadAction('SRT', 'srt', 'Import subtitles', () {
            Navigator.of(sheet).pop();
            c.importSrt();
          }),
          _uploadAction('Audio', 'audio', 'Background music', () {
            Navigator.of(sheet).pop();
            _pickAudio();
          }),
          _uploadAction('Voice', 'voice', 'Record a voice clip', () {
            Navigator.of(sheet).pop();
            _recordVoice(p, l);
          }),
          _uploadAction('Image', 'image', 'Overlay image', () {
            Navigator.of(sheet).pop();
            _pickImage();
          }),
        ],
      ),
    );
  }

  Widget _uploadAction(
    String title,
    String svg,
    String subtitle,
    VoidCallback onTap,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: NaraSvgCard(
        svg: svg,
        title: title,
        subtitle: subtitle,
        dense: true,
        onTap: onTap,
      ),
    );
  }

  Future<void> _pickImage() async {
    final ImageEditorController? editor = widget.overlayEditor;
    if (editor == null) return;
    await editor.importImages(kind: OverlayKind.image);
  }

  void _recordVoice(NaraPalette p, L10n l) {
    final AudioRecorder recorder = _recorder ??= AudioRecorder();
    final ValueNotifier<bool> recording = ValueNotifier<bool>(false);
    showNaraSheet<void>(
      context,
      builder: (BuildContext sheet) => ValueListenableBuilder<bool>(
        valueListenable: recording,
        builder: (BuildContext context, bool isRecording, Widget? _) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const NaraSheetHeader(
                  title: 'Voice record',
                  subtitle: 'Record a short voice clip',
                  svg: 'voice',
                ),
                Text(
                  isRecording ? 'Recording…' : 'Ready',
                  style: TextStyle(fontSize: 11, color: p.muted),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () async {
                      if (!isRecording) {
                        if (!await recorder.hasPermission()) return;
                        final String path =
                            '${Directory.systemTemp.path}/nara-voice-'
                            '${DateTime.now().millisecondsSinceEpoch}.wav';
                        await recorder.start(
                          const RecordConfig(encoder: AudioEncoder.wav),
                          path: path,
                        );
                        recording.value = true;
                      } else {
                        final String? path = await recorder.stop();
                        if (path != null) {
                          c.setRecordedAudio(
                            path: path,
                            name: 'Recorded voice',
                            size: File(path).lengthSync(),
                          );
                          if (sheet.mounted) Navigator.of(sheet).pop();
                        }
                      }
                    },
                    icon: Icon(
                      isRecording ? Icons.stop_rounded : Icons.mic_rounded,
                      size: 18,
                    ),
                    label: Text(
                      isRecording ? 'Stop & use' : 'Start recording',
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    ).whenComplete(recording.dispose);
  }

  void _openTextSheet(NaraPalette p, L10n l) {
    showNaraSheet<void>(
      context,
      builder: (BuildContext sheet) => ListView(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
        children: <Widget>[
          const NaraSheetHeader(
            title: 'Text tools',
            subtitle: 'Title · Subtitles · Add Text',
            svg: 'text',
          ),
          _titleTextCard(p, l),
          const SizedBox(height: 6),
          _cueEditor(p, l),
          const SizedBox(height: 6),
          ..._subtitleControls(p, l),
          const SizedBox(height: 6),
          Text(
            'Fonts',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: p.muted,
            ),
          ),
          const SizedBox(height: 4),
          _fontPicker(p),
          const SizedBox(height: 6),
          Text(
            'Size',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: p.muted,
            ),
          ),
          const SizedBox(height: 4),
          _sizeCards(p, l),
          const SizedBox(height: 6),
          Text('Text colour', style: TextStyle(fontSize: 10, color: p.muted)),
          const SizedBox(height: 4),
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
          const SizedBox(height: 6),
          Text(
            'Border / shadow',
            style: TextStyle(fontSize: 10, color: p.muted),
          ),
          const SizedBox(height: 4),
          _colourChips(
            p: p,
            l: l,
            selected: c.outlineColor,
            options: <int>[0xFF000000, 0xFFFFFFFF, 0xFF5B21B6, 0xFF7C3AED],
            labels: <String>[
              l.colourBlack,
              l.colourWhite,
              l.colourPurple,
              l.colourPurple,
            ],
            onSelected: c.busy ? null : c.setOutlineColor,
          ),
          const SizedBox(height: 6),
          Text(
            'Overlay opacity: '
            '${(c.backgroundOpacity * 100).toStringAsFixed(0)}%',
            style: TextStyle(fontSize: 10, color: p.muted),
          ),
          Slider(
            value: c.backgroundOpacity,
            min: 0,
            max: 1,
            divisions: 10,
            onChanged: c.busy ? null : c.setBackgroundOpacity,
          ),
          if (widget.overlayEditor != null) ...<Widget>[
            const SizedBox(height: 6),
            Text(
              'Add Text overlay',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: p.muted,
              ),
            ),
            const SizedBox(height: 4),
            OverlayToolsPanel(
              key: _overlayKey,
              controller: widget.overlayEditor!,
              onIntroAdded: () => _previewKey.currentState?.seekToStart(),
              onTargetChanged: _setLayoutTarget,
              layoutTarget: c.layoutTarget,
            ),
          ],
        ],
      ),
    );
  }

  Widget _sizeCards(NaraPalette p, L10n l) {
    const List<(double, String)> sizes = <(double, String)>[
      (0.045, 'S'),
      (0.060, 'M'),
      (0.075, 'L'),
    ];
    return Row(
      children: sizes.map(((double, String) size) {
        final bool on = (c.subtitleSize - size.$1).abs() < 0.004;
        return Expanded(
          child: Padding(
            padding: const EdgeInsets.only(right: 6),
            child: InkWell(
              onTap: c.busy ? null : () => c.setSubtitleSize(size.$1),
              borderRadius: BorderRadius.circular(8),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 8),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: on ? p.teal.withValues(alpha: 0.14) : p.cream,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: on ? p.teal : p.ink.withValues(alpha: 0.08),
                  ),
                ),
                child: Text(
                  size.$2,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: on ? p.teal : p.muted,
                  ),
                ),
              ),
            ),
          ),
        );
      }).toList(growable: false),
    );
  }

  void _openImageSheet(NaraPalette p, L10n l) {
    final ImageEditorController? editor = widget.overlayEditor;
    showNaraSheet<void>(
      context,
      builder: (BuildContext sheet) => ListView(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
        children: <Widget>[
          const NaraSheetHeader(
            title: 'Image tools',
            subtitle: 'Frame · Border · Shadow · Opacity',
            svg: 'image',
          ),
          if (editor == null)
            Text(
              'Image editor မရနိုင်ပါ။',
              style: TextStyle(fontSize: 11, color: p.muted),
            )
          else
            OverlayToolsPanel(
              key: _overlayKey,
              controller: editor,
              onIntroAdded: () => _previewKey.currentState?.seekToStart(),
              onTargetChanged: _setLayoutTarget,
              layoutTarget: c.layoutTarget,
            ),
        ],
      ),
    );
  }

  Widget _renderSystem(NaraPalette p, L10n l) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const NaraSectionTitle(title: 'Render system'),
        const SizedBox(height: 6),
        NaraCard(
          padding: const EdgeInsets.all(8),
          child: Column(
            children: <Widget>[
              _toggleRow(
                p,
                'Songs on / off',
                'မူရင်းအသံဖျောက်',
                c.muteOriginal,
                c.setMuteOriginal,
              ),
              Divider(height: 12, color: p.ink.withValues(alpha: 0.06)),
              _toggleRow(
                p,
                'Nara on / off',
                'Nara အသံ',
                c.narrationEnabled,
                c.setNarration,
              ),
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Scene auto',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: p.ink,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: <int>[2, 3, 4, 5].map((int minutes) {
                  final bool on = c.targetSeconds.round() == minutes * 60;
                  return ChoiceChip(
                    label: Text('$minutes min'),
                    selected: on,
                    onSelected: c.busy
                        ? null
                        : (bool _) => c.setTargetSeconds(
                              (minutes * 60).toDouble(),
                            ),
                    visualDensity: VisualDensity.compact,
                    labelStyle: const TextStyle(fontSize: 10.5),
                  );
                }).toList(growable: false),
              ),
              const SizedBox(height: 6),
              Row(
                children: <Widget>[
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: c.detectingScenes ? null : c.detectScenes,
                      icon: c.detectingScenes
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.grid_view_rounded, size: 16),
                      label: Text(
                        c.detectingScenes ? 'Detecting…' : 'Detect scenes',
                        style: const TextStyle(fontSize: 10.5),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed:
                          c.autoRunning || c.busy ? null : c.runAutoPipeline,
                      icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                      label: const Text(
                        'Auto script',
                        style: TextStyle(fontSize: 10.5),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        _renderCard(p, l),
      ],
    );
  }

  Widget _toggleRow(
    NaraPalette p,
    String title,
    String subtitle,
    bool value,
    ValueChanged<bool> onChanged,
  ) {
    return Row(
      children: <Widget>[
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                title,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: p.ink,
                ),
              ),
              Text(subtitle, style: TextStyle(fontSize: 9, color: p.muted)),
            ],
          ),
        ),
        Switch(
          value: value,
          onChanged: c.busy ? null : onChanged,
          activeTrackColor: p.teal,
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------
  // Focused editor modes (Motion / Movie / Recap / Render).
  // ---------------------------------------------------------------------

  List<Widget> _editorContent(NaraPalette p, L10n l) {
    final bool showLive = widget.mode != RecapWorkspaceMode.render;
    return <Widget>[
      if (showLive) ...<Widget>[
        _liveCard(p, l, showActions: false),
        const SizedBox(height: 6),
      ],
      ..._editorPanel(p, l),
      if (c.error != null) ...<Widget>[
        const SizedBox(height: 6),
        _banner(c.error!, p, error: true),
      ],
      if (c.notice != null) ...<Widget>[
        const SizedBox(height: 6),
        _banner(c.notice!, p, error: false),
      ],
    ];
  }

  Widget _editorBody(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    return ListView(
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 16),
      children: _editorContent(p, l),
    );
  }

  Widget _editorScaffold(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    final List<Widget> children = _editorContent(p, l);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: Column(
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 6, 10, 0),
                  child: _editorHeader(p, l),
                ),
                if (c.loading)
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: LinearProgressIndicator(minHeight: 2),
                  ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(10, 6, 10, 16),
                    children: children,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _editorHeader(NaraPalette p, L10n l) {
    final int remaining = c.quota.remaining(QuotaFeature.recap);
    final int limit = c.quota.limit(QuotaFeature.recap);
    return NaraPageHeader(
      title: _editorTitle(l),
      subtitle: _editorSubtitle(l),
      svg: _editorSvg,
      onBack: widget.showBack
          ? () => Navigator.of(context).maybePop()
          : null,
      trailing: <Widget>[
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: p.goldSoft.withValues(alpha: 0.75),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Text(
            c.quota.unlimited ? '∞' : '$remaining/$limit',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: p.teal,
            ),
          ),
        ),
      ],
    );
  }

  String _editorTitle(L10n l) => switch (widget.mode) {
        RecapWorkspaceMode.motion => 'Motion Editor',
        RecapWorkspaceMode.movie => 'Movie Editing',
        RecapWorkspaceMode.recap => 'Recap Editor',
        RecapWorkspaceMode.render => 'Render',
        RecapWorkspaceMode.full => l.recapTitle,
      };

  String _editorSubtitle(L10n l) => switch (widget.mode) {
        RecapWorkspaceMode.motion =>
          'Title · Subtitles · Text · Animation · Keyframes',
        RecapWorkspaceMode.movie =>
          'Size · Resolution · Effects · In / Out',
        RecapWorkspaceMode.recap =>
          'SRT · Image · Audio · AI · Scenes · Voice',
        RecapWorkspaceMode.render => 'Export the finished recap video',
        RecapWorkspaceMode.full => l.recapSubtitle,
      };

  String get _editorSvg => switch (widget.mode) {
        RecapWorkspaceMode.motion => 'motion',
        RecapWorkspaceMode.movie => 'movie',
        RecapWorkspaceMode.recap => 'recap',
        RecapWorkspaceMode.render => 'render',
        RecapWorkspaceMode.full => 'recap',
      };

  List<Widget> _editorPanel(NaraPalette p, L10n l) {
    switch (widget.mode) {
      case RecapWorkspaceMode.motion:
        return <Widget>[
          _subtitlePanel(p, l),
          const SizedBox(height: 6),
          _titleTextCard(p, l),
          const SizedBox(height: 6),
          _textStyleCard(p, l),
          const SizedBox(height: 6),
          _motionLibraryCard(p, l),
          const SizedBox(height: 6),
          _audioTimelineCard(p, l),
          const SizedBox(height: 6),
          _liveTouchCard(p, l),
        ];
      case RecapWorkspaceMode.movie:
        return <Widget>[
          _movieSettingsCard(p, l),
          const SizedBox(height: 6),
          _effectsCard(p, l),
          const SizedBox(height: 6),
          _scenesCard(p, l),
        ];
      case RecapWorkspaceMode.recap:
        return <Widget>[
          _videoCard(p, l),
          const SizedBox(height: 6),
          _srtCard(p, l),
          const SizedBox(height: 6),
          _imageUploadCard(p, l),
          const SizedBox(height: 6),
          _audioUploadCard(p, l),
          const SizedBox(height: 6),
          _recapScriptCard(p, l),
          const SizedBox(height: 6),
          _translateCard(p, l),
          const SizedBox(height: 6),
          _promptGallery(p, l),
          const SizedBox(height: 6),
          _scenesCard(p, l),
          const SizedBox(height: 6),
          _voiceCard(p, l),
        ];
      case RecapWorkspaceMode.render:
        return <Widget>[_renderCard(p, l)];
      case RecapWorkspaceMode.full:
        return const <Widget>[];
    }
  }

  Widget _subtitlePanel(NaraPalette p, L10n l) {
    return NaraCollapsibleCard(
      title: l.subtitleEditor,
      svg: 'subtitle',
      initiallyOpen: _subtitleOpen,
      onToggle: (bool value) => _subtitleOpen = value,
      trailing: Text(
        '${c.cues.length} cues',
        style: TextStyle(fontSize: 10, color: p.muted),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _cueEditor(p, l),
          const SizedBox(height: 8),
          ..._subtitleControls(p, l),
        ],
      ),
    );
  }

  Widget _textStyleCard(NaraPalette p, L10n l) {
    return _Card(
      p: p,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _title(l, 'Text style'),
          const SizedBox(height: 6),
          Text(l.subtitleFont, style: TextStyle(fontSize: 10, color: p.muted)),
          const SizedBox(height: 5),
          _fontPicker(p),
          const SizedBox(height: 8),
          Text(l.textTransitions,
              style: TextStyle(fontSize: 10, color: p.muted)),
          const SizedBox(height: 5),
          _transitionCards(p, l),
        ],
      ),
    );
  }

  Widget _movieSettingsCard(NaraPalette p, L10n l) {
    return _Card(
      p: p,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _title(l, 'Movie size & resolution'),
          const SizedBox(height: 6),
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
          const SizedBox(height: 8),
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
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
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
                      fontSize: 11,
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
        ],
      ),
    );
  }

  Widget _imageUploadCard(NaraPalette p, L10n l) {
    final bool paid =
        widget.activation.isPaymentApproved || widget.activation.isAdmin;
    final ImageEditorController? editor = widget.overlayEditor;
    return NaraCollapsibleCard(
      title: 'Image / Logo upload',
      svg: 'image',
      initiallyOpen: false,
      trailing: editor == null
          ? null
          : Text(
              '${editor.overlays.length}',
              style: TextStyle(fontSize: 10, color: p.muted),
            ),
      child: !paid
          ? Text(
              'Image editor ကို payment ချေပြီးသူများသာ အသုံးပြုနိုင်ပါသည်။ '
              'Admin ကို ဆက်သွယ်ပါ။',
              style: TextStyle(
                fontFamily: l.isMyanmar ? kMyanmarFont : null,
                fontSize: 11,
                height: 1.5,
                color: p.muted,
              ),
            )
          : editor == null
              ? Text(
                  'Image editor မရနိုင်ပါ။',
                  style: TextStyle(fontSize: 11.5, color: p.muted),
                )
              : OverlayToolsPanel(
                  key: _overlayKey,
                  controller: editor,
                  onIntroAdded: () => _previewKey.currentState?.seekToStart(),
                  onTargetChanged: _setLayoutTarget,
                  layoutTarget: c.layoutTarget,
                ),
    );
  }

  Widget _audioUploadCard(NaraPalette p, L10n l) {
    return NaraCollapsibleCard(
      title: 'Audio upload',
      svg: 'audio',
      initiallyOpen: c.audioPath != null,
      trailing: c.audioName == null
          ? null
          : Text(
              '${(c.audioSize / (1024 * 1024)).toStringAsFixed(1)} MB',
              style: TextStyle(fontSize: 10, color: p.muted),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  c.audioName ?? 'Background music မရှိသေးပါ။',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: p.muted),
                ),
              ),
              FilledButton.tonalIcon(
                onPressed: c.busy ? null : _pickAudio,
                style: _compactFilled(),
                icon: const Icon(Icons.audio_file_rounded, size: 16),
                label: Text(
                  c.audioName == null ? 'Upload' : 'Change',
                  style: const TextStyle(fontSize: 11),
                ),
              ),
            ],
          ),
          if (c.audioPath != null) ...<Widget>[
            const SizedBox(height: 6),
            Row(
              children: <Widget>[
                Text('Music volume',
                    style: TextStyle(fontSize: 10.5, color: p.muted)),
                Expanded(
                  child: Slider(
                    value: c.musicVolume,
                    min: 0,
                    max: 1,
                    onChanged: c.busy ? null : c.setMusicVolume,
                  ),
                ),
                Text(
                  '${(c.musicVolume * 100).round()}%',
                  style: TextStyle(fontSize: 10.5, color: p.muted),
                ),
              ],
            ),
            SizedBox(
              height: 64,
              child: AudioFileWaveforms(
                size: const Size(double.infinity, 64),
                playerController: _wavePlayer,
                continuousWaveform: true,
                playerWaveStyle: PlayerWaveStyle(
                  fixedWaveColor: p.muted.withValues(alpha: 0.45),
                  liveWaveColor: p.teal,
                  spacing: 4,
                  showSeekLine: false,
                  backgroundColor: p.cream,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _pickAudio() async {
    await c.pickAudioFile();
    final String? path = c.audioPath;
    if (path == null) return;
    try {
      await _wavePlayer.preparePlayer(path: path);
    } catch (_) {}
    if (mounted) setState(() {});
  }

  Widget _audioTimelineCard(NaraPalette p, L10n l) {
    return _audioUploadCard(p, l);
  }

  Widget _liveTouchCard(NaraPalette p, L10n l) {
    return _Card(
      p: p,
      child: Row(
        children: <Widget>[
          NaraSvg('motion', size: 16, color: p.teal),
          const SizedBox(width: 7),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'Live view touch',
                  style: TextStyle(
                    fontFamily: l.isMyanmar ? kMyanmarFont : null,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: p.ink,
                  ),
                ),
                Text(
                  'ဖွင့်ထားရင် live view ကို ဆွဲ/ချဲ့/လှည့် လုပ်နိုင်တယ်',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: l.isMyanmar ? kMyanmarFont : null,
                    fontSize: 9.5,
                    height: 1.3,
                    color: p.muted,
                  ),
                ),
              ],
            ),
          ),
          Switch(
            value: c.motionTouchMode,
            onChanged: c.busy ? null : c.setMotionTouchMode,
            activeTrackColor: p.teal,
          ),
        ],
      ),
    );
  }

  Widget _motionLibraryCard(NaraPalette p, L10n l) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 2, 2, 4),
          child: NaraSectionTitle(
            title: 'Motion library',
            action: Text(
              '4 categories',
              style: TextStyle(fontSize: 10, color: p.muted),
            ),
          ),
        ),
        MotionLibraryPanel(controller: c),
      ],
    );
  }

  Widget _preview(NaraPalette p, L10n l) {
    final List<SrtCue> cues = c.cues;
    final String fallback = cues.isNotEmpty
        ? cues.first.text
        : (c.script.isNotEmpty
            ? c.script.split('\n').first
            : l.subtitleSample);
    return RecapLivePreview(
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
      motionTouch: c.motionTouchMode,
      onMotionGesture:
          (double scale, double dx, double dy, double rotation) =>
              c.applyMotionGesture(
                scale: scale,
                dx: dx,
                dy: dy,
                rotation: rotation,
              ),
      onPosition: c.setCurrentPosition,
      overlayEditor: widget.overlayEditor,
      overlayInteractive: false,
      overlayEditMode: _tool == 'recap',
      onOverlayEdit: (OverlayItem item) {
        widget.overlayEditor?.select(item.id);
        _overlayKey.currentState?.openEditor();
      },
      onOverlayLayerMenu: (OverlayItem item) =>
          _overlayKey.currentState?.openLayers(item),
      headerTitle: 'Live Box Player',
      onMotionTouchChanged: c.busy ? null : c.setMotionTouchMode,
      onEditSubtitles: () => _openWritingDialog(p, l),
      onOpenFull: () => _openVideo(
        filePath: c.videoPath,
        contentUri: c.videoUri,
        title: c.videoName ?? l.importVideo,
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

  Widget _liveCard(NaraPalette p, L10n l, {bool showActions = true}) {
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
            motionTouch: c.motionTouchMode,
            onMotionGesture:
                (double scale, double dx, double dy, double rotation) =>
                    c.applyMotionGesture(
                      scale: scale,
                      dx: dx,
                      dy: dy,
                      rotation: rotation,
                    ),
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
          if (showActions) ...<Widget>[
          const SizedBox(height: 6),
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
          const SizedBox(height: 6),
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
          const SizedBox(height: 8),
          Text(
            'Recap Time',
            style: TextStyle(
              fontFamily: l.isMyanmar ? kMyanmarFont : null,
              fontSize: 11.5,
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
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              Text(
                'System',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: p.muted,
                ),
              ),
              ChoiceChip(
                label: const Text('Offline', style: TextStyle(fontSize: 10.5)),
                selected: c.systemMode == 'offline',
                onSelected: c.busy ? null : (_) => c.setSystemMode('offline'),
                visualDensity: VisualDensity.compact,
              ),
              ChoiceChip(
                label: const Text('Online', style: TextStyle(fontSize: 10.5)),
                selected: c.systemMode == 'online',
                onSelected: c.busy ? null : (_) => c.setSystemMode('online'),
                visualDensity: VisualDensity.compact,
              ),
              SizedBox(
                height: 30,
                child: FilledButton.icon(
                  onPressed: c.autoRunning || c.busy ? null : c.runAutoPipeline,
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    minimumSize: const Size(0, 30),
                    textStyle: const TextStyle(fontSize: 10.5),
                  ),
                  icon: c.autoRunning
                      ? const SizedBox(
                          width: 13,
                          height: 13,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.play_arrow_rounded, size: 16),
                  label: Text(c.autoRunning ? 'Running…' : 'Run'),
                ),
              ),
            ],
          ),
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
    final bool paid =
        widget.activation.isPaymentApproved || widget.activation.isAdmin;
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
        ],
      ),
    );
  }

  ButtonStyle _compactFilled() => FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(30),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        textStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
      );

  ButtonStyle _compactOutlined() => OutlinedButton.styleFrom(
        minimumSize: const Size(0, 30),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        textStyle: const TextStyle(fontSize: 11),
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
            const SizedBox(height: 6),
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

  void _openWritingDialog(NaraPalette p, L10n l) {
    showNaraSheet<void>(
      context,
      tall: true,
      builder: (BuildContext sheetContext) {
        return AnimatedBuilder(
          animation: c,
          builder: (BuildContext context, Widget? _) {
            return ListView(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
              children: <Widget>[
                NaraSheetHeader(
                  title: l.subtitlesWriting,
                  subtitle: 'တစ်ကြောင်းချင်း စာတန်းထိုး ပြင်ပါ',
                  svg: 'subtitle',
                ),
                _cueEditor(p, l),
                const SizedBox(height: 8),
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
      const SizedBox(height: 6),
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
      const SizedBox(height: 6),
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
      const SizedBox(height: 6),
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
          Row(
            children: <Widget>[
              Expanded(child: _title(l, 'Voice / narration')),
              Text(
                c.narrationEnabled ? 'ON' : 'OFF',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  color: c.narrationEnabled ? p.teal : p.muted,
                ),
              ),
              Switch(
                value: c.narrationEnabled,
                onChanged: c.busy ? null : c.setNarration,
                activeTrackColor: p.teal,
              ),
            ],
          ),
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
      barrierColor: Colors.black.withValues(alpha: 0.70),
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
      barrierColor: Colors.black.withValues(alpha: 0.70),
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
            const SizedBox(height: 6),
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
            const SizedBox(height: 6),
            LayoutBuilder(
              builder: (BuildContext context, BoxConstraints box) {
                const double gap = 6;
                final double width = (box.maxWidth - gap * 2) / 3;
                return Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: available.map((RecapEffect effect) {
                    final bool selected =
                        c.selectedEffectIds.contains(effect.id);
                    return _effectTile(p, l, width, effect, selected);
                  }).toList(growable: false),
                );
              },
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

  String _effectSvg(String id) => switch (id) {
        'film_look' => 'movie',
        'scene_transitions' => 'transition',
        'cinematic_colours' || 'grade_slider' || 'day_dial' => 'style',
        'light_effects' || 'particle_effects' => 'ai',
        'video_overlay' => 'image',
        'playing_grid' => 'scene',
        _ => 'effects',
      };

  Widget _effectTile(
    NaraPalette p,
    L10n l,
    double width,
    RecapEffect effect,
    bool selected,
  ) {
    return SizedBox(
      width: width,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: c.busy ? null : () => c.toggleEffect(effect.id),
          borderRadius: BorderRadius.circular(10),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            height: 56,
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
            decoration: BoxDecoration(
              color: selected ? p.teal.withValues(alpha: 0.14) : p.cream,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: selected ? p.teal : p.ink.withValues(alpha: 0.08),
                width: selected ? 1.6 : 1,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                NaraSvg(_effectSvg(effect.id),
                    size: 17, color: selected ? p.teal : p.muted),
                const SizedBox(height: 3),
                Text(
                  effect.name,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: l.isMyanmar ? kMyanmarFont : null,
                    fontSize: 8.5,
                    height: 1.15,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? p.teal : p.ink,
                  ),
                ),
              ],
            ),
          ),
        ),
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
          const SizedBox(height: 6),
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
            const SizedBox(height: 8),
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
    this.padding = const EdgeInsets.all(10),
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
