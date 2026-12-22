import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:audio_waveforms/audio_waveforms.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';
import 'package:record/record.dart';

import 'package:nara_tts/app/palette.dart';
import 'package:nara_tts/app/progress_monitor.dart';
import 'package:nara_tts/app/ui.dart';
import 'package:nara_tts/app/theme.dart';
import 'package:nara_tts/core/quota/quota_service.dart';
import 'package:nara_tts/core/settings/app_settings.dart';
import 'package:nara_tts/core/settings/app_strings.dart';
import 'package:nara_tts/core/utils/duration_label.dart';
import 'package:nara_tts/core/utils/language_hint.dart';
import 'package:nara_tts/core/utils/subtitle_codec.dart';
import 'package:nara_tts/features/auth/providers/activation_controller.dart';
import 'package:nara_tts/features/recap/models/recap_catalog.dart';
import 'package:nara_tts/features/recap/models/recap_scene.dart';
import 'package:nara_tts/features/payment/payment_page.dart';
import 'package:nara_tts/features/image_editor/controllers/image_editor_controller.dart';
import 'package:nara_tts/features/image_editor/models/overlay_item.dart';
import 'package:nara_tts/features/image_editor/widgets/overlay_tools_panel.dart';
import 'package:nara_tts/features/recap/pages/live_preview.dart';
import 'package:nara_tts/features/recap/pages/preview_style.dart';
import 'package:nara_tts/features/recap/widgets/editor_timeline.dart';
import 'package:nara_tts/features/recap/widgets/motion_library_panel.dart';
import 'package:nara_tts/features/recap/pages/video_preview_page.dart';
import 'package:nara_tts/features/recap/providers/recap_controller.dart';
import 'package:nara_tts/features/recap/services/recap_script_service.dart';
import 'package:nara_tts/features/voices/voice_page.dart';
import 'package:nara_tts/features/tts/services/nara_frontend.dart';
import 'package:nara_tts/app/pixel_ui.dart';

part 'recap/live_box.dart';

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
  late final TextEditingController _titleCtrl = TextEditingController(
    text: widget.controller.title,
  );
  late final TextEditingController _watermarkCtrl = TextEditingController(
    text: widget.controller.watermark,
  );
  final FocusNode _titleFocus = FocusNode();
  final FocusNode _watermarkFocus = FocusNode();
  bool _promptsOpen = false;
  bool _effectsOpen = false;
  bool _subtitleOpen = false;
  final String _tool = 'recap';
  String _dockTool = 'clip';
  final List<Map<String, Object?>> _undoStack = <Map<String, Object?>>[];
  final List<Map<String, Object?>> _redoStack = <Map<String, Object?>>[];
  late Map<String, Object?> _currentEdit = c.captureEdit();
  Timer? _historyTimer;
  bool _restoring = false;
  int _audioDurationMs = 0;
  final GlobalKey<OverlayToolsPanelState> _overlayKey =
      GlobalKey<OverlayToolsPanelState>();
  // Sheets open above the page, so they need their own key: reusing the inline
  // key while the inline panel is mounted would duplicate a GlobalKey.
  final GlobalKey<OverlayToolsPanelState> _sheetOverlayKey =
      GlobalKey<OverlayToolsPanelState>();
  final GlobalKey<RecapLivePreviewState> _previewKey =
      GlobalKey<RecapLivePreviewState>();
  final PlayerController _wavePlayer = PlayerController();
  AudioRecorder? _recorder;

  RecapController get c => widget.controller;

  bool get _canEditWatermark => widget.activation.paymentStatus == 'approved';

  bool get _canExtractSubtitles =>
      widget.activation.paymentStatus == 'approved';

  @override
  void initState() {
    super.initState();
    c.addListener(_onControllerChanged);
    widget.activation.addListener(_refresh);
    _currentEdit = c.captureEdit();
    c.init();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    c.geminiKey = context.appSettings.geminiKey;
  }

  @override
  void dispose() {
    _historyTimer?.cancel();
    c.removeListener(_onControllerChanged);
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

  // --- Undo / redo -------------------------------------------------------
  // The controller notifies on every change, so the pre-change snapshot is
  // only committed after a short pause. That coalesces slider drags and text
  // typing into one history entry.

  void _onControllerChanged() {
    _refresh();
    if (_restoring) return;
    _historyTimer?.cancel();
    _historyTimer = Timer(const Duration(milliseconds: 400), _commitHistory);
  }

  void _commitHistory() {
    if (!mounted) return;
    final Map<String, Object?> next = c.captureEdit();
    if (jsonEncode(next) == jsonEncode(_currentEdit)) return;
    _undoStack.add(_currentEdit);
    if (_undoStack.length > 60) _undoStack.removeAt(0);
    _currentEdit = next;
    _redoStack.clear();
    setState(() {});
  }

  bool get _canUndo => _undoStack.isNotEmpty;

  bool get _canRedo => _redoStack.isNotEmpty;

  void _undo() {
    if (_undoStack.isEmpty) return;
    _historyTimer?.cancel();
    _redoStack.add(c.captureEdit());
    _applyEdit(_undoStack.removeLast());
  }

  void _redo() {
    if (_redoStack.isEmpty) return;
    _historyTimer?.cancel();
    _undoStack.add(c.captureEdit());
    _applyEdit(_redoStack.removeLast());
  }

  void _applyEdit(Map<String, Object?> edit) {
    _restoring = true;
    c.applyEdit(edit);
    _restoring = false;
    _currentEdit = edit;
    setState(() {});
  }

  bool get _canExport =>
      !c.busy &&
      c.videoUri != null &&
      c.selectedCount > 0 &&
      c.quota.remaining(QuotaFeature.recap) > 0;

  Future<void> _export() async {
    if (!_canExport) return;
    await c.generate();
  }

  Future<void> _saveDraft(L10n l) async {
    try {
      final Directory dir = Directory(await c.engine.filesDir());
      await dir.create(recursive: true);
      final File file = File('${dir.path}/recap_draft.json');
      await file.writeAsString(
        jsonEncode(<String, Object?>{
          'savedAt': DateTime.now().toIso8601String(),
          'videoName': c.videoName,
          'srtName': c.srtName,
          'edit': c.captureEdit(),
        }),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('${l.draftSaved} · ${file.path}')),
        );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(l.draftFailed)));
    }
  }

  void _closeStudio() {
    if (!widget.showBack) return;
    Navigator.of(context).maybePop();
  }

  String _clock(int ms) {
    final int total = (ms / 1000).round();
    final String minutes = (total ~/ 60).toString().padLeft(2, '0');
    final String seconds = (total % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  String _size(int bytes) {
    if (bytes <= 0) return '—';
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / 1024).toStringAsFixed(0)} KB';
  }

  Future<void> _openVideo({
    String? filePath,
    String? contentUri,
    String? assetPath,
    required String title,
  }) async {
    final int? position = await Navigator.of(context).push<int>(
      MaterialPageRoute<int>(
        builder: (_) => VideoPreviewPage(
          title: title,
          filePath: filePath,
          contentUri: contentUri,
          assetPath: assetPath,
          initialPositionMs: _previewKey.currentState?.positionMs ?? 0,
        ),
      ),
    );
    if (position != null) _previewKey.currentState?.seekTo(position);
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
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    minimumSize: const Size(0, 44),
    textStyle: const TextStyle(fontSize: 13.5),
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
                _studioTopBar(p, l),
                if (c.loading)
                  const Padding(
                    padding: EdgeInsets.only(top: 2),
                    child: LinearProgressIndicator(minHeight: 2),
                  ),
                // Preview stage, timeline and dock never move; only the tool
                // panel below the timeline swaps.
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 2, 10, 0),
                  child: _LiveBoxSection(this)._liveBox(p, l),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 4, 10, 0),
                  child: RecapTimeline(controller: c, compact: true),
                ),
                Expanded(child: _toolPanel(p, l)),
                _toolDock(p, l),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Studio chrome: exit, history, draft and the single primary action.
  Widget _studioTopBar(NaraPalette p, L10n l) {
    final Color disabled = p.muted.withValues(alpha: 0.4);
    return SizedBox(
      height: 54,
      child: Row(
        children: <Widget>[
          if (widget.showBack && (ModalRoute.of(context)?.canPop ?? false))
            IconButton(
              onPressed: _closeStudio,
              tooltip: l.close,
              icon: PixelIcon(Icons.close_rounded, size: 24, color: p.ink),
            )
          else
            const SizedBox(
              width: 48,
              height: 48,
              child: Center(child: NaraSvgBadge(svg: 'recap', size: 28)),
            ),
          Container(width: 1, height: 22, color: p.ink.withValues(alpha: 0.12)),
          const SizedBox(width: 2),
          IconButton(
            onPressed: _canUndo ? _undo : null,
            tooltip: l.undoAction,
            icon: PixelIcon(
              Icons.undo_rounded,
              size: 22,
              color: _canUndo ? p.ink : disabled,
            ),
          ),
          IconButton(
            onPressed: _canRedo ? _redo : null,
            tooltip: l.redoAction,
            icon: PixelIcon(
              Icons.redo_rounded,
              size: 22,
              color: _canRedo ? p.ink : disabled,
            ),
          ),
          // Both actions shrink together on narrow phones so the bar never
          // overflows with long Burmese labels.
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    TextButton(
                      onPressed: c.busy ? null : () => _saveDraft(l),
                      style: TextButton.styleFrom(
                        foregroundColor: p.teal,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        minimumSize: const Size(0, 40),
                        textStyle: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      child: Text(l.saveDraft),
                    ),
                    const SizedBox(width: 2),
                    SizedBox(
                      height: 40,
                      child: FilledButton(
                        onPressed: _canExport ? _export : null,
                        style: FilledButton.styleFrom(
                          backgroundColor: p.teal,
                          foregroundColor: p.onTeal,
                          disabledBackgroundColor: p.teal.withValues(
                            alpha: 0.35,
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 18),
                          shape: const StadiumBorder(),
                          textStyle: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        child: Text(l.exportAction),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
        ],
      ),
    );
  }

  // --- Contextual tool panel ---------------------------------------------

  Widget _toolPanel(NaraPalette p, L10n l) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 12),
      children: <Widget>[
        switch (_dockTool) {
          'text' => _textPanel(p, l),
          'sticker' => _stickerPanel(p, l),
          'mark' => _markPanel(p, l),
          'music' => _musicPanel(p, l),
          'frame' => _framePanel(p, l),
          _ => _clipPanel(p, l),
        },
      ],
    );
  }

  Widget _clipPanel(NaraPalette p, L10n l) {
    final String keep = c.videoDurationMs > 0
        ? '00:00 - ${_clock(c.videoDurationMs)}'
        : '—';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Flexible(
              child: Text(
                '${l.clipLabel} 1 · Video',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: p.ink,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                '${l.keepRange} $keep',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.end,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: p.teal,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (c.videoUri == null) ...<Widget>[
          _dropZone(
            p,
            icon: Icons.movie_outlined,
            label: l.importVideo,
            onTap: c.busy || c.pickingVideo ? null : c.pickVideo,
          ),
          const SizedBox(height: 8),
        ],
        _actionGrid(<Widget>[
          _gridAction(
            p,
            l,
            svg: 'movie',
            label: l.uploadMovie,
            onTap: c.busy ? null : c.pickVideo,
          ),
          _gridAction(
            p,
            l,
            svg: 'srt',
            label: l.uploadSrt,
            onTap: c.busy ? null : c.importSrt,
          ),
          _gridAction(
            p,
            l,
            svg: 'audio',
            label: l.uploadAudio,
            onTap: c.busy ? null : _pickAudio,
          ),
          _gridAction(
            p,
            l,
            svg: 'voice',
            label: l.uploadVoice,
            onTap: c.busy ? null : () => _recordVoice(p, l),
          ),
          _gridAction(
            p,
            l,
            svg: 'image',
            label: l.uploadImage,
            onTap: c.busy ? null : _pickImage,
          ),
          _gridAction(
            p,
            l,
            icon: Icons.auto_awesome_rounded,
            label: 'Auto script',
            onTap: c.busy || c.autoRunning ? null : c.runAutoPipeline,
          ),
          _gridAction(
            p,
            l,
            icon: Icons.delete_outline_rounded,
            label: l.remove,
            destructive: true,
            onTap: c.busy ? null : c.removeVideo,
          ),
        ]),
        const SizedBox(height: 8),
        _subtitleStreamBox(p, l),
      ],
    );
  }

  Widget _textPanel(NaraPalette p, L10n l) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                l.textToolsTitle,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: p.ink,
                ),
              ),
            ),
            IconButton(
              onPressed: c.busy ? null : c.translateCues,
              tooltip: l.translate,
              icon: PixelIcon(Icons.translate_rounded, size: 20, color: p.teal),
            ),
          ],
        ),
        SizedBox(
          height: 44,
          width: double.infinity,
          child: SegmentedButton<String>(
            segments: <ButtonSegment<String>>[
              ButtonSegment<String>(
                value: 'offline',
                label: Text(l.featureOffline),
              ),
              ButtonSegment<String>(value: 'online', label: Text(l.online)),
            ],
            selected: <String>{c.systemMode},
            showSelectedIcon: false,
            expandedInsets: EdgeInsets.zero,
            style: const ButtonStyle(
              visualDensity: VisualDensity.compact,
              textStyle: WidgetStatePropertyAll<TextStyle>(
                TextStyle(fontSize: 12),
              ),
            ),
            onSelectionChanged: c.busy
                ? null
                : (Set<String> selection) => c.setSystemMode(selection.first),
          ),
        ),
        const SizedBox(height: 6),
        _titleTextCard(p, l),
        const SizedBox(height: 6),
        ..._subtitleControls(p, l),
        const SizedBox(height: 6),
        Text(
          l.fontsLabel,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: p.muted,
          ),
        ),
        const SizedBox(height: 4),
        _fontPicker(p),
        const SizedBox(height: 6),
        Text(
          l.sizeLabel,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: p.muted,
          ),
        ),
        const SizedBox(height: 4),
        _sizeCards(p, l),
        const SizedBox(height: 6),
        Text(l.textColourLabel, style: TextStyle(fontSize: 12, color: p.muted)),
        const SizedBox(height: 4),
        _colourChips(
          p: p,
          l: l,
          selected: c.textColor,
          options: <int>[
            0xFFFFFFFF,
            0xFF000000,
            0xFFBDBDBD,
            0xFFFFE066,
            0xFFFFB74D,
            0xFFEF5350,
            0xFFEC407A,
            0xFFAB47BC,
            0xFF7E57C2,
            0xFF42A5F5,
            0xFF26A69A,
            0xFF66BB6A,
            0xFF8D6E63,
            0xFFFFF3E0,
          ],
          labels: <String>[
            l.colourWhite,
            l.colourBlack,
            l.colourGray,
            l.colourYellow,
            l.colourOrange,
            l.colourRed,
            l.colourPink,
            l.colourPurple,
            l.colourIndigo,
            l.colourBlue,
            l.colourTeal,
            l.colourGreen,
            l.colourBrown,
            l.colourCream,
          ],
          onSelected: c.busy ? null : c.setTextColor,
        ),
        const SizedBox(height: 6),
        Text(l.titleColourLabel, style: TextStyle(fontSize: 12, color: p.muted)),
        const SizedBox(height: 4),
        _colourChips(
          p: p,
          l: l,
          selected: c.titleColor,
          options: <int>[0xFFFFFFFF, 0x000000, 0xFFFFE066, 0xFFC4B5FD],
          labels: <String>[
            l.colourWhite,
            l.colourBlack,
            l.colourYellow,
            l.colourPurple,
          ],
          onSelected: c.busy ? null : c.setTitleColor,
        ),
        const SizedBox(height: 6),
        Text(l.titleSizeLabel, style: TextStyle(fontSize: 12, color: p.muted)),
        const SizedBox(height: 4),
        _titleSizeCards(p),
        const SizedBox(height: 6),
        Text(
          l.overlayOpacityLabel(
            '${(c.backgroundOpacity * 100).toStringAsFixed(0)}%',
          ),
          style: TextStyle(fontSize: 12, color: p.muted),
        ),
        Slider(
          value: c.backgroundOpacity,
          min: 0,
          max: 1,
          divisions: 10,
          onChanged: c.busy ? null : c.setBackgroundOpacity,
        ),
        Text(
          l.textTransitions,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: p.muted,
          ),
        ),
        const SizedBox(height: 4),
        _transitionCards(p, l),
        if (widget.overlayEditor != null) ...<Widget>[
          const SizedBox(height: 6),
          Text(
            l.addTextOverlay,
            style: TextStyle(
              fontSize: 12,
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
    );
  }

  Widget _stickerPanel(NaraPalette p, L10n l) {
    final ImageEditorController? editor = widget.overlayEditor;
    if (editor == null) {
      return Text(
        'Image editor မရနိုင်ပါ။',
        style: TextStyle(fontSize: 12, color: p.muted),
      );
    }
    return AnimatedBuilder(
      animation: editor,
      builder: (BuildContext context, Widget? _) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  editor.overlays.isEmpty
                      ? l.noStickerYet
                      : '${editor.overlays.length} · ${l.toolSticker}',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: editor.overlays.isEmpty ? p.muted : p.ink,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: c.busy ? null : _pickImage,
                icon: const PixelIcon(Icons.add_photo_alternate_outlined, size: 18),
                label: Text(l.addSticker),
              ),
            ],
          ),
          if (editor.overlays.isEmpty) ...<Widget>[
            const SizedBox(height: 4),
            _dropZone(
              p,
              icon: Icons.add_photo_alternate_outlined,
              label: l.addSticker,
              onTap: c.busy ? null : _pickImage,
            ),
            const SizedBox(height: 8),
          ],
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

  Widget _markPanel(NaraPalette p, L10n l) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                l.effects,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: p.ink,
                ),
              ),
            ),
            TextButton.icon(
              onPressed: c.busy ? null : () => _openWiperSheet(p, l),
              icon: const PixelIcon(Icons.swipe_rounded, size: 18),
              label: Text(l.wiper),
            ),
          ],
        ),
        _effectsCard(p, l),
        const SizedBox(height: 6),
        _motionLibraryCard(p, l),
      ],
    );
  }

  Widget _musicPanel(NaraPalette p, L10n l) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _dropZone(
          p,
          icon: Icons.music_note_rounded,
          label: l.chooseMusic,
          onTap: c.busy ? null : _pickAudio,
        ),
        const SizedBox(height: 6),
        Text(
          l.musicMixedHint,
          style: TextStyle(fontSize: 12, height: 1.4, color: p.muted),
        ),
        const SizedBox(height: 8),
        _audioUploadCard(p, l),
        const SizedBox(height: 6),
        _voiceCard(p, l),
      ],
    );
  }

  Widget _framePanel(NaraPalette p, L10n l) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          l.outputFrameTitle,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: p.ink,
          ),
        ),
        const SizedBox(height: 8),
        _movieSettingsCard(p, l),
        const SizedBox(height: 6),
        _renderSystem(p, l, showAction: false),
      ],
    );
  }

  Widget _actionGrid(List<Widget> children) {
    return GridView.count(
      crossAxisCount: 4,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      childAspectRatio: 0.86,
      children: children,
    );
  }

  Widget _gridAction(
    NaraPalette p,
    L10n l, {
    String? svg,
    IconData? icon,
    required String label,
    VoidCallback? onTap,
    bool destructive = false,
    bool selected = false,
  }) {
    final Color colour = destructive ? Colors.redAccent : p.ink;
    final Widget glyph = svg != null
        ? NaraSvg(svg, size: 24, color: colour)
        : PixelIcon(icon!, size: 24, color: colour);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
          decoration: BoxDecoration(
            color: p.card,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(
              color: selected ? p.teal : p.ink.withValues(alpha: 0.08),
              width: selected ? 2 : 1,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              glyph,
              const SizedBox(height: 6),
              Text(
                label,
                maxLines: 2,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: l.isMyanmar ? kMyanmarFont : null,
                  fontSize: 11,
                  height: 1.2,
                  fontWeight: FontWeight.w700,
                  color: colour,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _dropZone(
    NaraPalette p, {
    required IconData icon,
    required String label,
    VoidCallback? onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: Container(
          width: double.infinity,
          height: 88,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(4),
            border: Border.all(
              color: p.teal.withValues(alpha: 0.45),
              width: 1.2,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              PixelIcon(icon, size: 22, color: p.teal),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: p.teal,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // --- Bottom dock -------------------------------------------------------

  Widget _toolDock(NaraPalette p, L10n l) {
    final List<(String, String, String)> items = <(String, String, String)>[
      ('clip', 'film', l.toolClip),
      ('text', 'text', l.toolText),
      ('sticker', 'smile', l.toolSticker),
      ('mark', 'pen', l.toolMark),
      ('music', 'music', l.toolMusic),
      ('frame', 'frame', l.toolFrame),
    ];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
      decoration: BoxDecoration(
        color: p.card,
        border: Border(top: BorderSide(color: p.ink.withValues(alpha: 0.08))),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: <Widget>[
          for (final (String id, String icon, String label) in items)
            _dockItem(p, id, icon, label),
        ],
      ),
    );
  }

  Widget _dockItem(NaraPalette p, String id, String icon, String label) {
    final bool active = _dockTool == id;
    final Widget glyph = PixelSvgIcon(
      icon,
      size: active ? 18 : 23,
      color: active ? p.onTeal : p.muted,
    );
    final Widget button = Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: c.busy ? null : () => setState(() => _dockTool = id),
        borderRadius: BorderRadius.circular(4),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          height: 44,
          padding: EdgeInsets.symmetric(horizontal: active ? 12 : 10),
          decoration: BoxDecoration(
            color: active ? p.teal : Colors.transparent,
            borderRadius: BorderRadius.circular(4),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              glyph,
              if (active) ...<Widget>[
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontFamily: context.l10n.isMyanmar ? kMyanmarFont : null,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: p.onTeal,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    return Tooltip(message: label, child: button);
  }

  void _openWiperSheet(NaraPalette p, L10n l) {
    showNaraSheet<void>(
      context,
      builder: (BuildContext sheet) => StatefulBuilder(
        builder: (BuildContext context, StateSetter setLocal) {
          final bool on = c.selectedEffectIds.contains('scene_transitions');
          return Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                NaraSheetHeader(
                  title: l.wiper,
                  subtitle: l.wiperBody,
                  svg: 'effects',
                  onClose: () => Navigator.of(sheet).pop(),
                ),
                const SizedBox(height: 4),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(l.wiper),
                  subtitle: Text(l.wiperBody),
                  value: on,
                  activeTrackColor: p.teal,
                  onChanged: c.busy
                      ? null
                      : (bool value) {
                          c.toggleEffect('scene_transitions');
                          setLocal(() {});
                        },
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: FilledButton(
                    onPressed: () => Navigator.of(sheet).pop(),
                    child: Text(l.close),
                  ),
                ),
              ],
            ),
          );
        },
      ),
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
                style: TextStyle(fontSize: 12, color: p.muted),
              ),
              IconButton(
                onPressed: c.busy ? null : () => _openWritingDialog(p, l),
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                icon: PixelIcon(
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
              height: 52,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: c.cues.length,
                separatorBuilder: (_, _) => const SizedBox(width: 4),
                itemBuilder: (BuildContext context, int index) {
                  final SrtCue cue = c.cues[index];
                  final bool on = c.currentCueSelectedIndex == index;
                  return InkWell(
                    onTap: c.busy
                        ? null
                        : () => c.setCurrentPosition(cue.startMs),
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
                            style: TextStyle(fontSize: 12, color: p.muted),
                          ),
                          Text(
                            cue.text,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: l.isMyanmar ? kMyanmarFont : null,
                              fontSize: 11,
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
                NaraSheetHeader(
                  title: l.voiceRecordTitle,
                  subtitle: l.voiceRecordBody,
                  svg: 'voice',
                  onClose: () => Navigator.of(sheet).pop(),
                ),
                Text(
                  isRecording ? 'Recording…' : 'Ready',
                  style: TextStyle(fontSize: 12, color: p.muted),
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
                    icon: PixelIcon(
                      isRecording ? Icons.stop_rounded : Icons.mic_rounded,
                      size: 18,
                    ),
                    label: Text(isRecording ? 'Stop & use' : 'Start recording'),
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
      builder: (BuildContext sheet) => AnimatedBuilder(
        animation: c,
        builder: (BuildContext context, Widget? _) => ListView(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
          children: <Widget>[
            NaraSheetHeader(
              title: l.textToolsTitle,
              subtitle: l.textToolsSubtitle,
              svg: 'text',
              onClose: () => Navigator.of(sheet).pop(),
            ),
            _titleTextCard(p, l),
            const SizedBox(height: 6),
            _cueEditor(p, l),
            const SizedBox(height: 6),
            ..._subtitleControls(p, l),
            const SizedBox(height: 6),
            Text(
              l.fontsLabel,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: p.muted,
              ),
            ),
            const SizedBox(height: 4),
            _fontPicker(p),
            const SizedBox(height: 6),
            Text(
              l.sizeLabel,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: p.muted,
              ),
            ),
            const SizedBox(height: 4),
            _sizeCards(p, l),
            const SizedBox(height: 6),
            Text(
              l.overlayOpacityLabel(
                '${(c.backgroundOpacity * 100).toStringAsFixed(0)}%',
              ),
              style: TextStyle(fontSize: 12, color: p.muted),
            ),
            Slider(
              value: c.backgroundOpacity,
              min: 0,
              max: 1,
              divisions: 10,
              onChanged: c.busy ? null : c.setBackgroundOpacity,
            ),
            Text(
              l.textTransitions,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: p.muted,
              ),
            ),
            const SizedBox(height: 4),
            _transitionCards(p, l),
            const SizedBox(height: 6),
            if (widget.overlayEditor != null) ...<Widget>[
              const SizedBox(height: 6),
              Text(
                l.addTextOverlay,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: p.muted,
                ),
              ),
              const SizedBox(height: 4),
              OverlayToolsPanel(
                key: _sheetOverlayKey,
                controller: widget.overlayEditor!,
                onIntroAdded: () => _previewKey.currentState?.seekToStart(),
                onTargetChanged: _setLayoutTarget,
                layoutTarget: c.layoutTarget,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _sizeCards(NaraPalette p, L10n l) {
    const List<(double, String)> sizes = <(double, String)>[
      (0.045, 'S'),
      (0.060, 'M'),
      (0.075, 'L'),
    ];
    final double current = sizes
        .map(((double, String) size) => size.$1)
        .reduce(
          (double a, double b) =>
              (a - c.subtitleSize).abs() <= (b - c.subtitleSize).abs() ? a : b,
        );
    return SizedBox(
      height: 48,
      child: SegmentedButton<double>(
        segments: sizes
            .map(
              ((double, String) size) =>
                  ButtonSegment<double>(value: size.$1, label: Text(size.$2)),
            )
            .toList(growable: false),
        selected: <double>{current},
        showSelectedIcon: false,
        expandedInsets: EdgeInsets.zero,
        style: const ButtonStyle(
          visualDensity: VisualDensity.compact,
          textStyle: WidgetStatePropertyAll<TextStyle>(TextStyle(fontSize: 12)),
        ),
        onSelectionChanged: c.busy
            ? null
            : (Set<double> selection) => c.setSubtitleSize(selection.first),
      ),
    );
  }

  void _openImageSheet(NaraPalette p, L10n l) {
    final ImageEditorController? editor = widget.overlayEditor;
    showNaraSheet<void>(
      context,
      builder: (BuildContext sheet) => AnimatedBuilder(
        animation: c,
        builder: (BuildContext context, Widget? _) => ListView(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
          children: <Widget>[
            NaraSheetHeader(
              title: l.imageToolsTitle,
              subtitle: l.imageToolsSubtitle,
              svg: 'image',
              onClose: () => Navigator.of(sheet).pop(),
            ),
            if (editor == null)
              Text(
                'Image editor မရနိုင်ပါ။',
                style: TextStyle(fontSize: 12, color: p.muted),
              )
            else
              OverlayToolsPanel(
                key: _sheetOverlayKey,
                controller: editor,
                onIntroAdded: () => _previewKey.currentState?.seekToStart(),
                onTargetChanged: _setLayoutTarget,
                layoutTarget: c.layoutTarget,
              ),
          ],
        ),
      ),
    );
  }

  Widget _renderSystem(NaraPalette p, L10n l, {bool showAction = true}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        NaraSectionTitle(title: l.renderSystemTitle),
        const SizedBox(height: 6),
        NaraCard(
          padding: const EdgeInsets.all(8),
          child: Column(
            children: <Widget>[
              _toggleRow(
                p,
                l.renderAsrTitle,
                l.renderAsrBody,
                c.renderAsr,
                c.setRenderAsr,
              ),
              if (c.renderAsr) ...<Widget>[
                const SizedBox(height: 4),
                _asrWorkflow(p, l),
              ],
              Divider(height: 12, color: p.ink.withValues(alpha: 0.06)),
              _toggleRow(
                p,
                l.speakerTitle,
                l.speakerBody,
                c.narrationEnabled,
                c.setNarration,
              ),
              if (c.narrationEnabled) ...<Widget>[
                const SizedBox(height: 6),
                _speakerPicker(p, l),
              ],
              Divider(height: 12, color: p.ink.withValues(alpha: 0.06)),
              _toggleRow(
                p,
                l.sceneAutoTitle,
                l.sceneAutoBody,
                c.autoScene,
                c.setAutoScene,
              ),
              if (c.autoScene) ...<Widget>[
                const SizedBox(height: 4),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    l.autoSceneTarget(
                      (c.videoDurationMs / 60000).round(),
                      c.autoTargetSeconds.$1 ~/ 60,
                      c.autoTargetSeconds.$2 ~/ 60,
                    ),
                    style: TextStyle(
                      fontFamily: l.isMyanmar ? kMyanmarFont : null,
                      fontSize: 11.5,
                      height: 1.35,
                      color: p.muted,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: <int>[
                    for (
                      int m = 1;
                      m <=
                          (c.autoTargetSeconds.$2 ~/ 60).clamp(5, 60);
                      m++
                    )
                      m,
                  ].map((int minutes) {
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
                      labelStyle: const TextStyle(fontSize: 12),
                    );
                  }).toList(growable: false),
                ),
                const SizedBox(height: 4),
                Row(
                  children: <Widget>[
                    Icon(
                      Icons.shield_outlined,
                      size: 13,
                      color: p.teal,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        l.continuityNote,
                        style: TextStyle(
                          fontFamily: l.isMyanmar ? kMyanmarFont : null,
                          fontSize: 10.5,
                          height: 1.4,
                          color: p.muted,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              Divider(height: 12, color: p.ink.withValues(alpha: 0.06)),
              _toggleRow(
                p,
                'Songs on / off',
                'မူရင်းအသံဖျောက်',
                c.muteOriginal,
                c.setMuteOriginal,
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
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: c.autoRunning || c.busy
                          ? null
                          : c.runAutoPipeline,
                      icon: const PixelIcon(Icons.auto_awesome_rounded, size: 16),
                      label: const Text(
                        'Auto script',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        _sceneModelsCard(p, l),
        const SizedBox(height: 6),
        _renderCard(p, l, showAction: showAction),
      ],
    );
  }

  Widget _sceneModelsCard(NaraPalette p, L10n l) {
    final bool ready = c.sceneModelsReady;
    return NaraCard(
      padding: const EdgeInsets.all(9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.memory_rounded, size: 16, color: p.teal),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  l.sceneModelsTitle,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: p.ink,
                  ),
                ),
              ),
              Text(
                ready ? '3 / 3' : '${_readyModels()} / 3',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: ready ? p.teal : p.muted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            l.sceneModelsBody,
            style: TextStyle(fontSize: 10.5, height: 1.4, color: p.muted),
          ),
          const SizedBox(height: 6),
          _modelRow('TransNetV2', '31 MB', c.sceneTransnetReady, p),
          _modelRow('MobileNetV3-Small', '2.7 MB', c.sceneMobilenetReady, p),
          _modelRow('Silero VAD', '0.6 MB', c.sceneVadReady, p),
          const SizedBox(height: 6),
          if (c.sceneModelsDownloading) ...<Widget>[
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: c.sceneModelsProgress <= 0 ? null : c.sceneModelsProgress,
                minHeight: 5,
                backgroundColor: p.goldSoft,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              '${c.sceneModelsStage} '
              '${(c.sceneModelsProgress * 100).toStringAsFixed(0)}%',
              style: TextStyle(fontSize: 10.5, color: p.muted),
            ),
          ] else if (!ready)
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: c.busy ? null : c.downloadSceneModels,
                icon: const Icon(Icons.download_rounded, size: 16),
                label: Text(l.downloadSceneModels),
              ),
            )
          else
            Row(
              children: <Widget>[
                Icon(Icons.check_circle_rounded, size: 15, color: p.teal),
                const SizedBox(width: 5),
                Text(
                  l.sceneModelsReadyLabel,
                  style: TextStyle(fontSize: 11, color: p.teal),
                ),
              ],
            ),
        ],
      ),
    );
  }

  int _readyModels() => <bool>[
    c.sceneTransnetReady,
    c.sceneMobilenetReady,
    c.sceneVadReady,
  ].where((bool value) => value).length;

  Widget _modelRow(
    String name,
    String size,
    bool ready,
    NaraPalette p,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1.5),
      child: Row(
        children: <Widget>[
          Icon(
            ready ? Icons.check_circle_rounded : Icons.circle_outlined,
            size: 12,
            color: ready ? p.teal : p.muted,
          ),
          const SizedBox(width: 5),
          Expanded(
            child: Text(
              name,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: p.ink,
              ),
            ),
          ),
          Text(size, style: TextStyle(fontSize: 10, color: p.muted)),
        ],
      ),
    );
  }

  Widget _asrWorkflow(NaraPalette p, L10n l) {
    final List<String> steps = <String>[
      l.asrStepExtract,
      l.asrStepRun,
      l.asrStepDone,
    ];
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: p.cream,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: p.ink.withValues(alpha: 0.06)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            l.asrWorkflowTitle,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              color: p.ink,
            ),
          ),
          const SizedBox(height: 5),
          for (var i = 0; i < steps.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 1.5),
              child: Row(
                children: <Widget>[
                  Icon(
                    Icons.check_circle_outline_rounded,
                    size: 13,
                    color: p.teal,
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      '${i + 1}. ${steps[i]}',
                      style: TextStyle(
                        fontFamily: l.isMyanmar ? kMyanmarFont : null,
                        fontSize: 11,
                        height: 1.35,
                        color: p.muted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (c.asrStage.isNotEmpty) ...<Widget>[
            const SizedBox(height: 5),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: c.asrProgress <= 0 ? null : c.asrProgress,
                minHeight: 4,
                backgroundColor: p.goldSoft,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              '${c.asrStage} ${(c.asrProgress * 100).toStringAsFixed(0)}%',
              style: TextStyle(fontSize: 10.5, color: p.muted),
            ),
          ],
        ],
      ),
    );
  }

  Widget _speakerPicker(NaraPalette p, L10n l) {
    final voices = c.studio.installed;
    if (voices.isEmpty) {
      return Row(
        children: <Widget>[
          Expanded(
            child: Text(
              l.speakerNoModel,
              style: TextStyle(fontSize: 11.5, color: p.muted),
            ),
          ),
          TextButton(
            onPressed: c.busy ? null : _openVoices,
            child: Text(l.openVoices),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          l.speakerModelList,
          style: TextStyle(fontSize: 11.5, color: p.muted),
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: voices
              .map((voice) {
                final bool on = c.studio.voice?.id == voice.voice.id;
                return ChoiceChip(
                  label: Text(voice.voice.name),
                  selected: on,
                  onSelected: c.busy
                      ? null
                      : (bool _) async {
                          await c.studio.selectVoice(voice.voice);
                          if (mounted) setState(() {});
                        },
                  visualDensity: VisualDensity.compact,
                  labelStyle: const TextStyle(fontSize: 12),
                );
              })
              .toList(growable: false),
        ),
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
              Text(subtitle, style: TextStyle(fontSize: 11, color: p.muted)),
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
        _LiveBoxSection(this)._liveCard(p, l, showActions: false),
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
      onBack: widget.showBack ? () => Navigator.of(context).maybePop() : null,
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
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: p.teal,
            ),
          ),
        ),
      ],
    );
  }

  String _editorTitle(L10n l) => switch (widget.mode) {
    RecapWorkspaceMode.motion => l.motionEditorTitle,
    RecapWorkspaceMode.movie => l.movieEditingTitle,
    RecapWorkspaceMode.recap => l.recapEditorTitle,
    RecapWorkspaceMode.render => l.renderTitle,
    RecapWorkspaceMode.full => l.recapTitle,
  };

  String _editorSubtitle(L10n l) => switch (widget.mode) {
    RecapWorkspaceMode.motion => l.motionEditorSubtitle,
    RecapWorkspaceMode.movie => l.movieEditingSubtitle,
    RecapWorkspaceMode.recap => l.recapEditorSubtitle,
    RecapWorkspaceMode.render => l.renderSubtitle,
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
          _LiveBoxSection(this)._motionLibraryCard(p, l),
          const SizedBox(height: 6),
          _audioTimelineCard(p, l),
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
        style: TextStyle(fontSize: 12, color: p.muted),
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
          Text(l.subtitleFont, style: TextStyle(fontSize: 12, color: p.muted)),
          const SizedBox(height: 5),
          _fontPicker(p),
          const SizedBox(height: 8),
          Text(
            l.textTransitions,
            style: TextStyle(fontSize: 12, color: p.muted),
          ),
          const SizedBox(height: 5),
          _transitionCards(p, l),
        ],
      ),
    );
  }

  Widget _movieSettingsCard(NaraPalette p, L10n l) {
    final RecapResolution size = c.effectiveResolution;
    final String ratio = _aspectLabel(size.width, size.height);
    final TextStyle caption = TextStyle(
      fontFamily: l.isMyanmar ? kMyanmarFont : null,
      fontSize: 12,
      fontWeight: FontWeight.w600,
      color: p.muted,
    );
    return _Card(
      p: p,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _title(l, l.movieSizeTitle),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(l.outputSize, style: caption),
                    _dropdown(
                      p: p,
                      label: l.outputSize,
                      value: c.resolutionId,
                      items: recapResolutions
                          .map(
                            (RecapResolution r) => DropdownMenuItem<String>(
                              value: r.id,
                              child: Text(r.label),
                            ),
                          )
                          .toList(growable: false),
                      onChanged: c.busy ? null : c.setResolution,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(l.aspectRatioLabel, style: caption),
                    Container(
                      height: 44,
                      alignment: Alignment.centerLeft,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: p.cream,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: p.ink.withValues(alpha: 0.12),
                        ),
                      ),
                      child: Text(ratio, style: TextStyle(color: p.ink)),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${l.outputPixels(size.width, size.height)} · '
            '${l.sourceOrientation}',
            style: TextStyle(fontSize: 13, color: p.muted),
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
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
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

  String _languageName(L10n l) =>
      switch (detectLanguageHint(c.cues.map((SrtCue cue) => cue.text))) {
        'my' => l.languageMyanmar,
        'en' => l.languageEnglish,
        'other' => l.languageOther,
        _ => l.languageUnknown,
      };

  String _aspectLabel(int width, int height) {
    if (width <= 0 || height <= 0) return '16:9';
    int a = width;
    int b = height;
    while (b != 0) {
      final int t = b;
      b = a % b;
      a = t;
    }
    return '${width ~/ a}:${height ~/ a}';
  }

  Widget _imageUploadCard(NaraPalette p, L10n l) {
    final bool paid =
        widget.activation.isPaymentApproved || widget.activation.isAdmin;
    final ImageEditorController? editor = widget.overlayEditor;
    final OverlayItem? selected = editor?.selected;
    return NaraCollapsibleCard(
      title: l.imageUploadTitle,
      svg: 'image',
      initiallyOpen: false,
      trailing: editor == null
          ? null
          : Text(
              '${editor.overlays.length}',
              style: TextStyle(fontSize: 12, color: p.muted),
            ),
      child: !paid
          ? Text(
              l.imageLocked,
              style: TextStyle(
                fontFamily: l.isMyanmar ? kMyanmarFont : null,
                fontSize: 13,
                height: 1.5,
                color: p.muted,
              ),
            )
          : editor == null
          ? Text(
              l.imageUnavailable,
              style: TextStyle(fontSize: 13, color: p.muted),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Container(
                      width: 64,
                      height: 48,
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: p.ink.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: selected == null || selected.path.isEmpty
                          ? Icon(
                              selected == null
                                  ? Icons.image_outlined
                                  : Icons.text_fields_rounded,
                              color: p.muted,
                              size: 20,
                            )
                          : Image.file(
                              File(selected.path),
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => Icon(
                                Icons.image_outlined,
                                color: p.muted,
                                size: 20,
                              ),
                            ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        selected == null ? l.imageEmpty : selected.kind.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13, color: p.muted),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    SizedBox(
                      height: 48,
                      child: OutlinedButton.icon(
                        onPressed: c.busy ? null : _pickImage,
                        icon: const PixelIcon(Icons.swap_horiz_rounded, size: 18),
                        label: Text(
                          editor.overlays.isEmpty ? l.addImage : l.replace,
                        ),
                      ),
                    ),
                    if (selected != null)
                      SizedBox(
                        height: 48,
                        child: OutlinedButton.icon(
                          onPressed: c.busy ? null : editor.deleteSelected,
                          icon: const PixelIcon(
                            Icons.delete_outline_rounded,
                            size: 18,
                          ),
                          label: Text(l.remove),
                        ),
                      ),
                    SizedBox(
                      height: 48,
                      child: FilledButton.tonalIcon(
                        onPressed: () => _openImageSheet(p, l),
                        icon: const PixelIcon(Icons.tune_rounded, size: 18),
                        label: Text(l.openImageEditor),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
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

  Widget _audioUploadCard(NaraPalette p, L10n l) {
    return NaraCollapsibleCard(
      title: l.audioUploadTitle,
      svg: 'audio',
      initiallyOpen: c.audioPath != null,
      trailing: c.audioName == null
          ? null
          : Text(
              '${(c.audioSize / (1024 * 1024)).toStringAsFixed(1)} MB',
              style: TextStyle(fontSize: 12, color: p.muted),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            c.audioName ?? l.audioEmpty,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: l.isMyanmar ? kMyanmarFont : null,
              fontSize: 13,
              color: c.audioName == null ? p.muted : p.ink,
            ),
          ),
          if (_audioDurationMs > 0)
            Text(
              '${l.durationLabel}: ${_duration(_audioDurationMs)}',
              style: TextStyle(fontSize: 12, color: p.muted),
            ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              SizedBox(
                height: 48,
                child: OutlinedButton.icon(
                  onPressed: c.busy ? null : _pickAudio,
                  icon: const PixelIcon(Icons.audio_file_rounded, size: 18),
                  label: Text(c.audioName == null ? l.chooseMusic : l.replace),
                ),
              ),
              if (c.audioPath != null)
                SizedBox(
                  height: 48,
                  child: OutlinedButton.icon(
                    onPressed: c.busy
                        ? null
                        : () async {
                            c.removeAudio();
                            await _wavePlayer.stopPlayer();
                            if (mounted) setState(() {});
                          },
                    icon: const PixelIcon(Icons.delete_outline_rounded, size: 18),
                    label: Text(l.remove),
                  ),
                ),
            ],
          ),
          if (c.audioPath != null) ...<Widget>[
            const SizedBox(height: 6),
            Row(
              children: <Widget>[
                Text(
                  l.musicVolume,
                  style: TextStyle(fontSize: 13, color: p.muted),
                ),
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
                  style: TextStyle(fontSize: 12, color: p.muted),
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
      _audioDurationMs = _wavePlayer.maxDuration < 0
          ? 0
          : _wavePlayer.maxDuration;
    } catch (_) {}
    if (mounted) setState(() {});
  }

  Widget _audioTimelineCard(NaraPalette p, L10n l) {
    return _audioUploadCard(p, l);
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
    final List<OverlayItem> candidates = editor.overlays
        .where(matchesTarget)
        .toList(growable: false);
    // With no matching item the old selection must not stay active, otherwise
    // dragging "Logo" would silently move the text cover instead.
    editor.select(candidates.isEmpty ? null : candidates.last.id);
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
      icon: PixelIcon(icon, size: 16),
      label: Text(label),
    );
  }

  Widget _videoCard(NaraPalette p, L10n l) {
    final bool hasVideo = c.videoName != null;
    final TextStyle caption = TextStyle(
      fontFamily: l.isMyanmar ? kMyanmarFont : null,
      fontSize: 12,
      fontWeight: FontWeight.w600,
      color: p.muted,
    );
    return _Card(
      p: p,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              NaraSvg('movie', size: 16, color: p.teal),
              const SizedBox(width: 6),
              Expanded(child: _title(l, l.importVideo)),
              _miniChip(
                p,
                c.systemMode == 'offline' ? l.featureOffline : l.online,
                p.teal,
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (!hasVideo) ...<Widget>[
            Text(
              l.videoEmptyBody,
              style: TextStyle(
                fontFamily: l.isMyanmar ? kMyanmarFont : null,
                fontSize: 13,
                height: 1.5,
                color: p.muted,
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton.icon(
                onPressed: c.busy || c.pickingVideo ? null : c.pickVideo,
                icon: c.pickingVideo
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.movie_outlined, size: 18),
                label: Text(l.importVideo),
              ),
            ),
          ] else ...<Widget>[
            Text(
              c.videoName!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: l.isMyanmar ? kMyanmarFont : null,
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: p.ink,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              '${l.durationLabel}: ${_duration(c.videoDurationMs)} · '
              '${l.sizeLabel}: ${_size(c.videoSize)}',
              style: TextStyle(fontSize: 13, color: p.muted),
            ),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                Expanded(
                  child: SizedBox(
                    height: 48,
                    child: OutlinedButton.icon(
                      onPressed: c.busy || c.pickingVideo ? null : c.pickVideo,
                      icon: const PixelIcon(Icons.swap_horiz_rounded, size: 18),
                      label: Text(l.replace),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  height: 48,
                  child: OutlinedButton.icon(
                    onPressed: c.busy ? null : c.removeVideo,
                    icon: const PixelIcon(Icons.delete_outline_rounded, size: 18),
                    label: Text(l.remove),
                  ),
                ),
                const SizedBox(width: 4),
                SizedBox(
                  height: 48,
                  width: 48,
                  child: IconButton.filledTonal(
                    onPressed: c.videoUri == null
                        ? null
                        : () => _openVideo(
                            filePath: c.videoPath,
                            contentUri: c.videoUri,
                            title: c.videoName ?? l.importVideo,
                          ),
                    tooltip: l.watchVideo,
                    icon: const PixelIcon(Icons.play_arrow_rounded, size: 20),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          Text(l.recapTime, style: caption),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              for (final int minutes in const <int>[2, 3, 4, 5])
                SizedBox(
                  height: 48,
                  child: ChoiceChip(
                    label: Text('$minutes ${l.minuteUnit}'),
                    selected: c.targetSeconds.round() == minutes * 60,
                    onSelected: c.busy
                        ? null
                        : (bool _) => c.setTargetSeconds(minutes * 60.0),
                    labelStyle: const TextStyle(fontSize: 12),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 48,
            child: FilledButton.icon(
              onPressed: c.autoRunning || c.busy ? null : c.runAutoPipeline,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                textStyle: const TextStyle(fontSize: 13),
              ),
              icon: c.autoRunning
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.play_arrow_rounded, size: 18),
              label: Text(c.autoRunning ? 'Running…' : 'Run'),
            ),
          ),
          if (hasVideo) ...<Widget>[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: OutlinedButton.icon(
                onPressed: () => _openVideo(
                  filePath: c.videoPath,
                  contentUri: c.videoUri,
                  title: c.videoName ?? l.importVideo,
                ),
                icon: const PixelIcon(Icons.smart_display_rounded, size: 18),
                label: Text(l.watchVideo),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _srtCard(NaraPalette p, L10n l) {
    final int male = c.cues.where((SrtCue cue) => cue.gender == 'male').length;
    final int female = c.cues
        .where((SrtCue cue) => cue.gender == 'female')
        .length;
    return _Card(
      p: p,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(child: _title(l, l.subtitlesTitle)),
              _miniChip(p, l.cueCount(c.cues.length), p.teal),
              const SizedBox(width: 4),
              SizedBox(
                width: 48,
                height: 48,
                child: IconButton(
                  onPressed: c.cues.isEmpty
                      ? null
                      : () async {
                          await Clipboard.setData(
                            ClipboardData(
                              text: encodeSubtitle(c.cues, SubtitleFormat.srt),
                            ),
                          );
                          if (!mounted) return;
                          ScaffoldMessenger.of(context)
                            ..hideCurrentSnackBar()
                            ..showSnackBar(
                              SnackBar(content: Text(l.copySrtDone)),
                            );
                        },
                  tooltip: l.copySrt,
                  icon: const PixelIcon(Icons.copy_rounded, size: 20),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          if (c.cues.isNotEmpty)
            Text(
              '${l.languageLabel}: ${_languageName(l)}',
              style: TextStyle(fontSize: 12, color: p.muted),
            ),
          Text(
            c.srtName ?? l.srtEmpty,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: l.isMyanmar ? kMyanmarFont : null,
              fontSize: 13,
              color: c.srtName == null ? p.muted : p.ink,
            ),
          ),
          if (c.autoRunning) ...<Widget>[
            const SizedBox(height: 6),
            const LinearProgressIndicator(minHeight: 3),
            const SizedBox(height: 8),
            _ProcessingScript(
              stage: c.autoStage,
              progress: _autoProgress,
              myanmar: l.isMyanmar,
            ),
          ],
          const SizedBox(height: 8),
          SizedBox(
            height: 48,
            child: Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: c.busy ? null : c.importSrt,
                    icon: const PixelIcon(Icons.subtitles_outlined, size: 18),
                    label: Text(
                      c.srtName == null ? l.importSrt : l.replace,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          l.videoCc,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: l.isMyanmar ? kMyanmarFont : null,
                            fontSize: 13,
                            color: p.ink,
                          ),
                        ),
                      ),
                      Semantics(
                        label: l.videoCc,
                        toggled: c.originalSrtPath != null,
                        child: Switch(
                          value: c.originalSrtPath != null,
                          onChanged:
                              c.busy ||
                                  c.videoUri == null ||
                                  !_canExtractSubtitles
                              ? null
                              : (bool value) {
                                  if (value) c.extractEmbedded();
                                },
                          activeTrackColor: p.teal,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (!_canExtractSubtitles) ...<Widget>[
            const SizedBox(height: 4),
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    l.watermarkLocked,
                    style: TextStyle(
                      fontFamily: l.isMyanmar ? kMyanmarFont : null,
                      fontSize: 12,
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
          if (c.originalSrtPath != null) ...<Widget>[
            const SizedBox(height: 4),
            Text(
              l.copySrtDone,
              style: TextStyle(
                fontFamily: l.isMyanmar ? kMyanmarFont : null,
                fontSize: 12,
                color: p.teal,
              ),
            ),
          ],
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
              style: TextStyle(fontSize: 12, color: p.muted),
            ),
          ],
          if (c.cues.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                _miniChip(p, l.genderMaleCount(male), p.teal),
                _miniChip(p, l.genderFemaleCount(female), p.gold),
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
                fontSize: 12,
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
                fontSize: 12,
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
                      fontSize: 12,
                      color: p.muted,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: c.translateDownloading
                      ? null
                      : c.downloadTranslateModels,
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

  ButtonStyle _compactText() => TextButton.styleFrom(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    minimumSize: const Size(0, 40),
    textStyle: const TextStyle(fontSize: 13),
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
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }

  Widget _recapScriptCard(NaraPalette p, L10n l) {
    final bool paid =
        widget.activation.isPaymentApproved || widget.activation.isAdmin;
    final RecapScript? script = c.recapScript;
    final (String, Color) status = c.scriptError != null
        ? (l.scriptStatusError, p.gold)
        : c.scriptGenerating
        ? (l.scriptStatusWriting, p.gold)
        : script != null
        ? (l.scriptStatusReady, p.teal)
        : (l.scriptStatusIdle, p.muted);
    const List<String> scriptStages = <String>[
      'Studying the story',
      'Writing scenes',
      'Checking cues',
      'Finalising',
    ];
    final int stageIndex = c.scriptStage.isEmpty
        ? 0
        : scriptStages.indexOf(c.scriptStage).clamp(0, scriptStages.length - 1);
    return _Card(
      p: p,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(child: _title(l, l.autoScriptTitle)),
              _miniChip(p, status.$1, status.$2),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            l.autoScriptBody,
            style: TextStyle(
              fontFamily: l.isMyanmar ? kMyanmarFont : null,
              fontSize: 13,
              height: 1.5,
              color: p.muted,
            ),
          ),
          if (!paid) ...<Widget>[
            const SizedBox(height: 6),
            Text(
              l.scriptLocked,
              style: TextStyle(
                fontFamily: l.isMyanmar ? kMyanmarFont : null,
                fontSize: 13,
                height: 1.4,
                color: p.gold,
              ),
            ),
          ],
          if (c.scriptGenerating) ...<Widget>[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: const LinearProgressIndicator(minHeight: 3),
            ),
            const SizedBox(height: 4),
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    c.scriptStage.isEmpty
                        ? l.scriptStatusWriting
                        : c.scriptStage,
                    style: TextStyle(
                      fontFamily: l.isMyanmar ? kMyanmarFont : null,
                      fontSize: 13,
                      color: p.ink,
                    ),
                  ),
                ),
                Text(
                  l.stepCounter(stageIndex + 1, scriptStages.length),
                  style: TextStyle(fontSize: 12, color: p.muted),
                ),
              ],
            ),
          ],
          if (c.scriptError != null) ...<Widget>[
            const SizedBox(height: 6),
            Text(
              c.scriptError!,
              style: TextStyle(
                fontFamily: l.isMyanmar ? kMyanmarFont : null,
                fontSize: 13,
                height: 1.4,
                color: p.gold,
              ),
            ),
          ],
          if (script != null) ...<Widget>[
            const SizedBox(height: 8),
            if (script.title.isNotEmpty)
              Text(
                script.title,
                style: TextStyle(
                  fontFamily: l.isMyanmar ? kMyanmarFont : null,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: p.ink,
                ),
              ),
            if (script.logline.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  script.logline,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: l.isMyanmar ? kMyanmarFont : null,
                    fontSize: 13,
                    height: 1.4,
                    fontStyle: FontStyle.italic,
                    color: p.muted,
                  ),
                ),
              ),
            const SizedBox(height: 6),
            Text(
              script.srt,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: l.isMyanmar ? kMyanmarFont : null,
                fontSize: 13,
                height: 1.55,
                color: p.ink,
              ),
            ),
            const SizedBox(height: 4),
            Row(
              children: <Widget>[
                SizedBox(
                  height: 48,
                  child: TextButton.icon(
                    onPressed: () => _openScriptSheet(script),
                    icon: const PixelIcon(Icons.open_in_full_rounded, size: 18),
                    label: Text(l.scriptExpand),
                  ),
                ),
                SizedBox(
                  height: 48,
                  child: TextButton.icon(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: script.srt));
                      ScaffoldMessenger.of(context)
                        ..hideCurrentSnackBar()
                        ..showSnackBar(SnackBar(content: Text(l.copySrtDone)));
                    },
                    icon: const PixelIcon(Icons.copy_rounded, size: 18),
                    label: Text(l.copySrt),
                  ),
                ),
              ],
            ),
            Text(
              '${script.engine} · ${script.model}',
              style: TextStyle(fontSize: 12, color: p.muted),
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: FilledButton.tonalIcon(
                    onPressed:
                        c.scriptGenerating || c.busy || c.cues.isEmpty || !paid
                        ? null
                        : c.generateRecapScript,
                    icon: c.scriptGenerating
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.auto_awesome_rounded, size: 18),
                    label: Text(
                      script == null ? l.scriptGenerate : l.scriptRewrite,
                      style: TextStyle(
                        fontFamily: l.isMyanmar ? kMyanmarFont : null,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
              ),
              if (script != null) ...<Widget>[
                const SizedBox(width: 8),
                Expanded(
                  child: SizedBox(
                    height: 48,
                    child: FilledButton.icon(
                      onPressed: c.busy ? null : c.applyRecapScript,
                      icon: const PixelIcon(Icons.check_rounded, size: 18),
                      label: Text(
                        l.scriptApply,
                        style: TextStyle(
                          fontFamily: l.isMyanmar ? kMyanmarFont : null,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  void _openScriptSheet(RecapScript script) {
    final L10n l = context.l10n;
    showNaraSheet<void>(
      context,
      tall: true,
      builder: (BuildContext sheet) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            NaraSheetHeader(
              title: l.scriptSheetTitle,
              subtitle: script.title.isEmpty ? script.model : script.title,
              svg: 'recap',
              onClose: () => Navigator.of(sheet).pop(),
            ),
            const SizedBox(height: 8),
            Flexible(
              child: SingleChildScrollView(
                child: SelectableText(
                  script.srt,
                  style: TextStyle(
                    fontFamily: l.isMyanmar ? kMyanmarFont : null,
                    fontSize: 13,
                    height: 1.6,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton.icon(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: script.srt));
                  ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(SnackBar(content: Text(l.copySrtDone)));
                },
                icon: const PixelIcon(Icons.copy_rounded, size: 18),
                label: Text(l.copySrt),
              ),
            ),
          ],
        ),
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
              style: TextStyle(fontSize: 12, color: p.muted),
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
          onGender: (String? gender) =>
              c.setCueGender(index, gender == 'auto' ? null : gender),
        ),
      ],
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
                  value: 'bottom',
                  child: Text(l.positionBottom),
                ),
                DropdownMenuItem<String>(
                  value: 'middle',
                  child: Text(l.positionMiddle),
                ),
                DropdownMenuItem<String>(
                  value: 'top',
                  child: Text(l.positionTop),
                ),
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
                  value: 'left',
                  child: Text(l.alignLeft),
                ),
                DropdownMenuItem<String>(
                  value: 'center',
                  child: Text(l.alignCenter),
                ),
                DropdownMenuItem<String>(
                  value: 'right',
                  child: Text(l.alignRight),
                ),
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

  /// Subtitle editing lives in the Text tools sheet; the old writing sheet
  /// (and its Save button) is no longer shown.
  void _openWritingDialog(NaraPalette p, L10n l) => _openTextSheet(p, l);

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
          Semantics(
            button: true,
            selected: selected == options[i],
            label: labels[i],
            child: SizedBox(
              height: 48,
              child: InkWell(
                onTap: onSelected == null ? null : () => onSelected(options[i]),
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: selected == options[i]
                          ? p.teal
                          : p.ink.withValues(alpha: 0.10),
                      width: selected == options[i] ? 2 : 1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Color(options[i]),
                          border: Border.all(
                            color: p.ink.withValues(alpha: 0.15),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(labels[i], style: const TextStyle(fontSize: 12)),
                      if (selected == options[i]) ...<Widget>[
                        const SizedBox(width: 4),
                        Icon(Icons.check_rounded, size: 16, color: p.teal),
                      ],
                    ],
                  ),
                ),
              ),
            ),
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
                  fontSize: 12,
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
                : 'ကျား/မ voice ၂ ခု install ထားရင် Nara ASR ရဲ့ speaker '
                      'အလိုက် narration ကို အလိုအလျောက် ပြောင်းပါမယ်။',
            style: TextStyle(
              fontFamily: l.isMyanmar ? kMyanmarFont : null,
              fontSize: 12,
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
                  icon: const PixelIcon(Icons.download_rounded, size: 17),
                  label: Text(l.openVoices),
                ),
              ],
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: voices
                  .map((voice) {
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
                            color: on
                                ? p.teal
                                : p.muted.withValues(alpha: 0.25),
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
                  })
                  .toList(growable: false),
            ),
          const SizedBox(height: 6),
          Text(
            '${voices.length} voices · '
            '${c.narrationEnabled ? 'narration on' : 'narration off'}',
            style: TextStyle(fontSize: 12, color: p.muted),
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
    final L10n l = context.l10n;
    final NaraPalette p = context.palette;
    final int limit = c.videoDurationMs > 0 ? c.videoDurationMs : scene.endMs;
    final TextEditingController startCtrl = TextEditingController(
      text: _sceneTime(scene.startMs),
    );
    final TextEditingController endCtrl = TextEditingController(
      text: _sceneTime(scene.endMs),
    );
    await showNaraSheet<void>(
      context,
      builder: (BuildContext sheet) => StatefulBuilder(
        builder: (BuildContext context, StateSetter setLocal) {
          int startMs = _parseSceneTime(startCtrl.text, scene.startMs);
          int endMs = _parseSceneTime(endCtrl.text, scene.endMs);
          final int durationMs = (endMs - startMs).clamp(0, limit);
          return Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                NaraSheetHeader(
                  title: l.sceneEditTitle,
                  subtitle: l.sceneTimeRange(scene.clock),
                  svg: 'movie',
                  onClose: () => Navigator.of(sheet).pop(),
                ),
                const SizedBox(height: 8),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        controller: startCtrl,
                        onChanged: (String _) => setLocal(() {}),
                        decoration: InputDecoration(
                          labelText: l.startFrame,
                          isDense: true,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: endCtrl,
                        onChanged: (String _) => setLocal(() {}),
                        decoration: InputDecoration(
                          labelText: l.endFrame,
                          isDense: true,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  l.durationValue(_duration(durationMs)),
                  style: TextStyle(fontSize: 13, color: p.muted),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: FilledButton(
                    onPressed: () {
                      final int start = _parseSceneTime(
                        startCtrl.text,
                        scene.startMs,
                      ).clamp(0, limit);
                      final int end = _parseSceneTime(
                        endCtrl.text,
                        scene.endMs,
                      ).clamp(0, limit);
                      if (end - start < 300) return;
                      c.updateSceneRange(index, start, end);
                      Navigator.of(sheet).pop();
                    },
                    child: Text(l.save),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
    startCtrl.dispose();
    endCtrl.dispose();
  }

  int _parseSceneTime(String value, int fallback) {
    final List<String> parts = value.trim().split(':');
    if (parts.isEmpty || parts.length > 2) return fallback;
    final int? first = int.tryParse(parts.first.trim());
    if (first == null) return fallback;
    if (parts.length == 1) return first * 1000;
    final int? second = int.tryParse(parts.last.trim());
    if (second == null) return fallback;
    return (first * 60 + second) * 1000;
  }

  Future<void> _splitScene(RecapScene scene, int index) async {
    final int min = scene.startMs + 300;
    final int max = scene.endMs - 300;
    if (max <= min) return;
    final L10n l = context.l10n;
    double at = ((scene.startMs + scene.endMs) / 2).clamp(
      min.toDouble(),
      max.toDouble(),
    );
    await showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.70),
      builder: (BuildContext dialogContext) => StatefulBuilder(
        builder: (BuildContext context, StateSetter setLocal) => AlertDialog(
          title: Text(l.sceneSplitTitle),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                l.sceneSplitBody,
                style: TextStyle(fontSize: 13, height: 1.5),
              ),
              const SizedBox(height: 8),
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
              child: Text(l.cancel),
            ),
            FilledButton(
              onPressed: () {
                c.splitScene(index, at.round());
                Navigator.pop(dialogContext);
              },
              child: Text(l.splitScene),
            ),
          ],
        ),
      ),
    );
  }

  Widget _scenesCard(NaraPalette p, L10n l) {
    final int selected = c.scenes
        .where((RecapScene scene) => scene.selected)
        .length;
    final int totalMs = c.scenes
        .where((RecapScene scene) => scene.selected)
        .fold<int>(0, (int sum, RecapScene scene) => sum + scene.durationMs);
    return _Card(
      p: p,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(child: _title(l, l.scenesTitle)),
              if (c.scenes.isNotEmpty)
                TextButton(
                  onPressed: () => _openScenesSheet(p, l),
                  child: Text(l.viewAllScenes),
                ),
            ],
          ),
          const SizedBox(height: 4),
          if (c.scenes.isEmpty) ...<Widget>[
            Text(
              l.scenesEmptyBody,
              style: TextStyle(
                fontFamily: l.isMyanmar ? kMyanmarFont : null,
                fontSize: 13,
                height: 1.5,
                color: p.muted,
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton.icon(
                onPressed: c.detectingScenes ? null : c.detectScenes,
                icon: c.detectingScenes
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.grid_view_rounded, size: 18),
                label: Text(c.detectingScenes ? l.detect : l.detectScenes),
              ),
            ),
          ] else ...<Widget>[
            Text(
              '${l.scenesSummary(c.scenes.length, selected)} · '
              '${l.sceneTotal(_duration(totalMs))}',
              style: TextStyle(
                fontFamily: l.isMyanmar ? kMyanmarFont : null,
                fontSize: 13,
                height: 1.5,
                color: p.muted,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                for (final int minutes in const <int>[2, 3, 4, 5])
                  SizedBox(
                    height: 48,
                    child: ChoiceChip(
                      label: Text('$minutes ${l.minuteUnit}'),
                      selected: c.targetSeconds.round() == minutes * 60,
                      onSelected: c.busy
                          ? null
                          : (bool _) => c.setTargetSeconds(minutes * 60.0),
                      labelStyle: const TextStyle(fontSize: 12),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: <Widget>[
                SizedBox(
                  height: 48,
                  child: TextButton(
                    onPressed: c.busy ? null : () => c.setAllScenes(true),
                    child: Text(l.selectAll),
                  ),
                ),
                SizedBox(
                  height: 48,
                  child: TextButton(
                    onPressed: c.busy ? null : () => c.setAllScenes(false),
                    child: Text(l.clearSelection),
                  ),
                ),
                const Spacer(),
                SizedBox(
                  height: 48,
                  child: OutlinedButton.icon(
                    onPressed: c.detectingScenes ? null : c.detectScenes,
                    icon: const PixelIcon(Icons.refresh_rounded, size: 18),
                    label: Text(l.detectScenes),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          Text(
            l.sceneSensitivity,
            style: TextStyle(
              fontFamily: l.isMyanmar ? kMyanmarFont : null,
              fontSize: 13,
              color: p.ink,
            ),
          ),
          Slider(
            value: c.sceneThreshold,
            min: 0.12,
            max: 0.6,
            divisions: 24,
            onChanged: c.detectingScenes ? null : c.setSceneThreshold,
          ),
          Text(
            l.maxScenes,
            style: TextStyle(
              fontFamily: l.isMyanmar ? kMyanmarFont : null,
              fontSize: 13,
              color: p.ink,
            ),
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
        ],
      ),
    );
  }

  void _openScenesSheet(NaraPalette p, L10n l) {
    showNaraSheet<void>(
      context,
      tall: true,
      builder: (BuildContext sheet) => Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: NaraSheetHeader(
              title: l.scenesTitle,
              subtitle: l.scenesSummary(
                c.scenes.length,
                c.scenes.where((RecapScene scene) => scene.selected).length,
              ),
              svg: 'movie',
              onClose: () => Navigator.of(sheet).pop(),
            ),
          ),
          Expanded(
            child: AnimatedBuilder(
              animation: c,
              builder: (BuildContext context, Widget? _) => ListView.separated(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
                itemCount: c.scenes.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (BuildContext context, int index) =>
                    _sceneRow(p, l, index, c.scenes[index]),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sceneRow(NaraPalette p, L10n l, int index, RecapScene scene) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: p.cream,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: scene.selected ? p.teal : p.ink.withValues(alpha: 0.08),
        ),
      ),
      child: Row(
        children: <Widget>[
          GestureDetector(
            onTap: c.busy ? null : () => c.toggleScene(index),
            child: Container(
              width: 64,
              height: 48,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                color: p.ink.withValues(alpha: 0.06),
              ),
              child: scene.thumbPath.isEmpty
                  ? Icon(Icons.movie_outlined, color: p.muted, size: 20)
                  : Image.file(
                      File(scene.thumbPath),
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) =>
                          Icon(Icons.movie_outlined, color: p.muted, size: 20),
                    ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  scene.clock,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: p.ink,
                  ),
                ),
                Text(
                  l.durationValue(_duration(scene.durationMs)),
                  style: TextStyle(fontSize: 12, color: p.muted),
                ),
              ],
            ),
          ),
          SizedBox(
            width: 48,
            height: 48,
            child: IconButton(
              onPressed: c.busy ? null : () => _editSceneRange(scene, index),
              tooltip: l.trimScene,
              icon: const PixelIcon(Icons.tune_rounded, size: 20),
            ),
          ),
          SizedBox(
            width: 48,
            height: 48,
            child: IconButton(
              onPressed: c.busy || scene.durationMs < 700
                  ? null
                  : () => _splitScene(scene, index),
              tooltip: l.splitScene,
              icon: const PixelIcon(Icons.content_cut_rounded, size: 20),
            ),
          ),
          SizedBox(
            width: 48,
            height: 48,
            child: IconButton(
              onPressed: c.busy ? null : () => c.deleteScene(index),
              tooltip: l.remove,
              icon: const PixelIcon(Icons.delete_outline_rounded, size: 20),
            ),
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
                fontSize: 13,
                height: 1.55,
                color: p.muted,
              ),
            ),
            const SizedBox(height: 6),
            SizedBox(
              height: 168,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: c.prompts.length,
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (BuildContext context, int index) {
                  final RecapPrompt prompt = c.prompts[index];
                  return _PromptTile(
                    p: p,
                    l: l,
                    prompt: prompt,
                    selected: prompt.id == c.selectedPromptId,
                    onTap: c.busy ? null : () => _applyPrompt(prompt),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Applying a preset replaces the title, effects and subtitle style, so ask
  /// first when the user already changed them.
  Future<void> _applyPrompt(RecapPrompt prompt) async {
    if (c.busy) return;
    if (_promptValuesEdited()) {
      final L10n l = context.l10n;
      final bool? confirmed = await showDialog<bool>(
        context: context,
        builder: (BuildContext context) => AlertDialog(
          title: Text(l.applyPrompt(prompt.name)),
          content: Text(l.applyPromptBody),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(l.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(l.apply),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }
    c.selectPrompt(prompt.id);
  }

  bool _promptValuesEdited() {
    final RecapPrompt? current = c.selectedPrompt;
    if (current == null) return false;
    final Set<String> expected = current.visualEffects
        .where(
          (String effect) =>
              effect != 'layer_explode' &&
              c.effects.any(
                (RecapEffect item) => item.id == effect && item.available,
              ),
        )
        .toSet();
    final bool sameEffects =
        expected.length == c.selectedEffectIds.length &&
        expected.containsAll(c.selectedEffectIds);
    return !sameEffects || c.title != current.name;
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
                  style: TextStyle(fontSize: 12, color: p.muted),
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
            l.effectsPreviewNote,
            style: TextStyle(fontSize: 12, color: p.muted),
          ),
          if (_effectsOpen) ...<Widget>[
            const SizedBox(height: 6),
            LayoutBuilder(
              builder: (BuildContext context, BoxConstraints box) {
                const double gap = 8;
                final int columns = box.maxWidth < 400 ? 2 : 3;
                final double width =
                    (box.maxWidth - gap * (columns - 1)) / columns;
                return Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: available
                      .map((RecapEffect effect) {
                        final bool selected = c.selectedEffectIds.contains(
                          effect.id,
                        );
                        return _effectTile(p, l, width, effect, selected);
                      })
                      .toList(growable: false),
                );
              },
            ),
            const SizedBox(height: 8),
            Text(
              '${l.effectIntensity}: '
              '${(c.effectIntensity * 100).toStringAsFixed(0)}%',
              style: TextStyle(fontSize: 12, color: p.muted),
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
            height: 76,
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
            decoration: BoxDecoration(
              color: selected ? p.teal.withValues(alpha: 0.14) : p.cream,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: selected ? p.teal : p.ink.withValues(alpha: 0.08),
                width: selected ? 2 : 1,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                NaraSvg(
                  _effectSvg(effect.id),
                  size: 24,
                  color: selected ? p.teal : p.muted,
                ),
                const SizedBox(height: 3),
                Text(
                  effect.name,
                  maxLines: 1,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: l.isMyanmar ? kMyanmarFont : null,
                    fontSize: 12,
                    height: 1.15,
                    fontWeight: FontWeight.w700,
                    color: selected ? p.teal : p.ink,
                  ),
                ),
                if (selected) Icon(Icons.check_circle, size: 14, color: p.teal),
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
      children: recapFonts
          .map((RecapFontOption f) {
            final bool on = c.fontId == f.id;
            return InkWell(
              onTap: c.busy ? null : () => c.setFont(f.id),
              borderRadius: BorderRadius.circular(9),
              child: Container(
                width: 64,
                height: 56,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: on ? p.teal.withValues(alpha: 0.12) : p.cream,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(
                    color: on ? p.teal : p.muted.withValues(alpha: 0.25),
                    width: on ? 2 : 1,
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    Text(
                      'မင်္ဂလာပါ',
                      maxLines: 1,
                      overflow: TextOverflow.clip,
                      style: TextStyle(
                        fontFamily: f.family,
                        fontSize: 15,
                        height: 1.1,
                        color: p.ink,
                      ),
                    ),
                    Text(
                      f.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: p.muted),
                    ),
                  ],
                ),
              ),
            );
          })
          .toList(growable: false),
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
    final List<MapEntry<String, String>> options = _transitionOptions(l);
    return SizedBox(
      height: 60,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: options.length,
        separatorBuilder: (BuildContext context, int index) =>
            const SizedBox(width: 6),
        itemBuilder: (BuildContext context, int index) {
          final MapEntry<String, String> option = options[index];
          return SizedBox(
            width: 96,
            child: _TransitionCard(
              palette: p,
              animation: option.key,
              label: option.value,
              selected: c.subtitleAnimation == option.key,
              onTap: c.busy ? null : () => c.setSubtitleAnimation(option.key),
            ),
          );
        },
      ),
    );
  }

  Widget _titleSizeCards(NaraPalette p) {
    const List<(double, String)> sizes = <(double, String)>[
      (0.035, 'S'),
      (0.045, 'M'),
      (0.060, 'L'),
    ];
    final double current = sizes
        .map(((double, String) size) => size.$1)
        .reduce(
          (double a, double b) =>
              (a - c.titleSize).abs() <= (b - c.titleSize).abs() ? a : b,
        );
    return SizedBox(
      height: 44,
      child: SegmentedButton<double>(
        segments: sizes
            .map(
              ((double, String) size) =>
                  ButtonSegment<double>(value: size.$1, label: Text(size.$2)),
            )
            .toList(growable: false),
        selected: <double>{current},
        showSelectedIcon: false,
        expandedInsets: EdgeInsets.zero,
        style: const ButtonStyle(
          visualDensity: VisualDensity.compact,
          textStyle: WidgetStatePropertyAll<TextStyle>(TextStyle(fontSize: 12)),
        ),
        onSelectionChanged: c.busy
            ? null
            : (Set<double> selection) => c.setTitleSize(selection.first),
      ),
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
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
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
              onChanged: onChanged == null
                  ? null
                  : (String? v) {
                      if (v != null) onChanged(v);
                    },
            ),
          ),
        ),
      ],
    );
  }

  Widget _renderCard(NaraPalette p, L10n l, {bool showAction = true}) {
    // The monitor must show the stage that is actually running: the render-time
    // ASR workflow first, then the encode stages.
    final bool asrActive = c.busy && c.asrInRender;
    final String liveStage = asrActive ? c.asrStage : c.renderStage;
    final double liveProgress = asrActive ? c.asrProgress : c.renderProgress;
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
                        fontSize: 12,
                        height: 1.5,
                        color: p.muted,
                      ),
                    ),
                  ],
                ),
              ),
              Switch(
                value: c.streamCopy,
                onChanged:
                    c.busy ||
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
                value: liveProgress == 0 ? null : liveProgress,
                minHeight: 8,
                backgroundColor: p.goldSoft,
              ),
            ),
            const SizedBox(height: 8),
            _ProcessingScript(
              stage: liveStage,
              progress: liveProgress,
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
          ] else if (showAction)
            FilledButton.icon(
              onPressed:
                  c.selectedCount == 0 ||
                      c.videoUri == null ||
                      c.quota.remaining(QuotaFeature.recap) == 0
                  ? null
                  : c.generate,
              icon: PixelIcon(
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
              icon: const PixelIcon(Icons.payment_rounded, size: 18),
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
                        icon: const PixelIcon(Icons.play_arrow_rounded, size: 16),
                        label: Text(l.watchVideo),
                      ),
                      OutlinedButton.icon(
                        onPressed: () async {
                          try {
                            final List<String> paths = await c.saveOutput();
                            if (!mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  paths.isEmpty
                                      ? 'Downloads သိမ်း၍ မရပါ'
                                      : '${l.savedTo}: ${paths.join(', ')}',
                                ),
                              ),
                            );
                          } on Object catch (exception) {
                            if (!mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('သိမ်း၍ မရပါ - $exception'),
                              ),
                            );
                          }
                        },
                        style: _smallButtonStyle,
                        icon: const PixelIcon(Icons.download_rounded, size: 16),
                        label: Text(l.save),
                      ),
                      OutlinedButton.icon(
                        onPressed: c.shareOutput,
                        style: _smallButtonStyle,
                        icon: const PixelIcon(Icons.share_outlined, size: 16),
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
    final L10n l = context.l10n;
    final Color bg = error
        ? p.goldSoft.withValues(alpha: 0.25)
        : p.teal.withValues(alpha: 0.12);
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
                ScaffoldMessenger.of(context)
                    .showSnackBar(SnackBar(content: Text(l.errorCopied)));
              },
              tooltip: l.copyLabel,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 30, height: 30),
              visualDensity: VisualDensity.compact,
              icon: PixelIcon(Icons.copy_rounded, size: 16, color: fg),
            ),
        ],
      ),
    );
  }
}

class _PromptTile extends StatelessWidget {
  const _PromptTile({
    required this.p,
    required this.l,
    required this.prompt,
    required this.selected,
    required this.onTap,
  });

  final NaraPalette p;
  final L10n l;
  final RecapPrompt prompt;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: prompt.name,
      child: SizedBox(
        width: 180,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            decoration: BoxDecoration(
              color: p.cream,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected ? p.gold : p.ink.withValues(alpha: 0.08),
                width: selected ? 2 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(12),
                  ),
                  child: Container(
                    height: 64,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: <Color>[
                          p.teal.withValues(alpha: 0.22),
                          p.gold.withValues(alpha: 0.28),
                        ],
                      ),
                    ),
                    child: Icon(
                      Icons.movie_filter_rounded,
                      size: 24,
                      color: p.ink.withValues(alpha: 0.55),
                      semanticLabel: l.promptThumbnail,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              prompt.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: l.isMyanmar ? kMyanmarFont : null,
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: p.ink,
                              ),
                            ),
                          ),
                          if (selected)
                            Icon(Icons.check_circle, size: 18, color: p.teal),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        prompt.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: l.isMyanmar ? kMyanmarFont : null,
                          fontSize: 11,
                          height: 1.35,
                          color: p.muted,
                        ),
                      ),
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
}

class _Card extends StatelessWidget {
  const _Card({
    required this.p,
    required this.child,
    this.padding = const EdgeInsets.all(12),
  });

  final NaraPalette p;
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) =>
      NaraCard(padding: padding, child: child);
}

/// Cycles through the render stages while the recap is being produced, so the
/// waiting state reads like a processing script instead of a frozen bar.
class _ProcessingScript extends StatefulWidget {
  const _ProcessingScript({
    required this.stage,
    required this.progress,
    required this.myanmar,
  });

  final String stage;
  final double progress;
  final bool myanmar;

  @override
  State<_ProcessingScript> createState() => _ProcessingScriptState();
}

class _ProcessingScriptState extends State<_ProcessingScript> {
  @override
  Widget build(BuildContext context) {
    // Only real engine stages are shown; no scripted rotation.
    final bool visible =
        TickerMode.valuesOf(context).enabled &&
        (ModalRoute.of(context)?.isCurrent ?? true);
    if (!visible) return const SizedBox.shrink();
    return ProgressMonitor(
      progress: widget.progress,
      stage: widget.stage,
      myanmar: widget.myanmar,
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
  late final TextEditingController _text = TextEditingController(
    text: widget.cue.text,
  );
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

  Widget _genderPicker(NaraPalette p) {
    final L10n l = L10n(widget.myanmar ? AppLanguage.my : AppLanguage.en);
    return SizedBox(
      height: 48,
      child: SegmentedButton<String>(
        segments: <ButtonSegment<String>>[
          ButtonSegment<String>(
            value: 'auto',
            icon: const PixelIcon(Icons.auto_awesome_rounded, size: 16),
            label: Text(l.genderAuto),
          ),
          ButtonSegment<String>(
            value: 'male',
            icon: const PixelIcon(Icons.male_rounded, size: 16),
            label: Text(l.genderMale),
          ),
          ButtonSegment<String>(
            value: 'female',
            icon: const PixelIcon(Icons.female_rounded, size: 16),
            label: Text(l.genderFemale),
          ),
        ],
        selected: <String>{widget.cue.gender ?? 'auto'},
        showSelectedIcon: false,
        style: ButtonStyle(
          visualDensity: VisualDensity.compact,
          textStyle: const WidgetStatePropertyAll<TextStyle>(
            TextStyle(fontSize: 12),
          ),
          minimumSize: const WidgetStatePropertyAll<Size>(Size(0, 44)),
        ),
        onSelectionChanged: widget.onGender == null
            ? null
            : (Set<String> selection) => widget.onGender!(selection.first),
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
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: p.teal,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '${_time(widget.cue.startMs)} → ${_time(widget.cue.endMs)}',
                style: TextStyle(fontSize: 12, color: p.muted),
              ),
              const Spacer(),
            ],
          ),
          const SizedBox(height: 6),
          _genderPicker(p),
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
              (_sample.length * _controller.value).round().clamp(
                0,
                _sample.length,
              ),
            )
          : _sample,
      maxLines: 1,
      overflow: TextOverflow.clip,
      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color),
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
          clipBehavior: Clip.antiAlias,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? p.teal.withValues(alpha: 0.12) : p.cream,
            borderRadius: BorderRadius.circular(10),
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
                  SizedBox(
                    height: 22,
                    child: Center(child: _animatedText(on ? p.teal : p.ink)),
                  ),
                  const SizedBox(height: 1),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      if (on) ...<Widget>[
                        Icon(Icons.check_rounded, size: 12, color: p.teal),
                        const SizedBox(width: 1),
                      ],
                      Flexible(
                        child: Text(
                          widget.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 10, color: p.muted),
                        ),
                      ),
                    ],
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
