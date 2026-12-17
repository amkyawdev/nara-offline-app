part of '../recap_page.dart';

/// Builds the one and only [RecapLivePreview] the page can show.
///
/// Both the compact live box and the full editor card use this binding, so the
/// controller-to-preview mapping lives in exactly one place.
class LivePreviewBinding {
  const LivePreviewBinding({
    required this.controller,
    required this.overlayEditor,
    required this.previewKey,
    required this.overlayKey,
    required this.onLayoutTarget,
    required this.onEditSubtitles,
    required this.onOpenFull,
  });

  final RecapController controller;
  final ImageEditorController? overlayEditor;
  final GlobalKey<RecapLivePreviewState> previewKey;
  final GlobalKey<OverlayToolsPanelState> overlayKey;
  final ValueChanged<String> onLayoutTarget;
  final void Function(NaraPalette p, L10n l) onEditSubtitles;
  final void Function(L10n l) onOpenFull;

  Widget build(
    NaraPalette p,
    L10n l, {
    required bool overlayEditMode,
    String? headerTitle,
    bool headerTouch = true,
  }) {
    final RecapController c = controller;
    final List<SrtCue> cues = c.cues;
    final String fallback = cues.isNotEmpty
        ? cues.first.text
        : (c.script.isNotEmpty ? c.script.split('\n').first : l.subtitleSample);
    return RecapLivePreview(
      key: previewKey,
      videoPath: c.videoPath,
      contentUri: c.videoUri,
      sourceWidth: c.videoWidth,
      sourceHeight: c.videoHeight,
      outputWidth: c.effectiveResolution.width,
      outputHeight: c.effectiveResolution.height,
      cues: cues,
      fallbackText: fallback,
      style: PreviewTextStyle(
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
      ),
      motionKeyframes: c.motionKeyframes,
      effects: c.selectedEffectIds.toList(growable: false),
      effectIntensity: c.effectIntensity,
      layoutTarget: c.layoutTarget,
      onLayout: (String element, double? x, double? y, double? scale) =>
          c.setLayout(element, x: x, y: y, scale: scale),
      onLayoutTarget: onLayoutTarget,
      onOverlayLayout: (double cx, double cy, double w, double h) {
        overlayEditor?.updateSelected((OverlayItem item) {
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
      onOverlayReset: overlayEditor?.snapSelected,
      motionTouch: c.motionTouchMode,
      onMotionGesture: (double scale, double dx, double dy, double rotation) =>
          c.applyMotionGesture(
            scale: scale,
            dx: dx,
            dy: dy,
            rotation: rotation,
          ),
      onPosition: c.setCurrentPosition,
      overlayEditor: overlayEditor,
      overlayInteractive: false,
      overlayEditMode: overlayEditMode,
      onOverlayEdit: (OverlayItem item) {
        overlayEditor?.select(item.id);
        overlayKey.currentState?.openEditor();
      },
      onOverlayLayerMenu: (OverlayItem item) =>
          overlayKey.currentState?.openLayers(item),
      headerTitle: headerTitle,
      onMotionTouchChanged: headerTouch
          ? (c.busy ? null : c.setMotionTouchMode)
          : null,
      onEditSubtitles: () => onEditSubtitles(p, l),
      onOpenFull: () => onOpenFull(l),
    );
  }
}

/// Live box widgets shared by the full page and the embedded editor modes.
extension _LiveBoxSection on _RecapPageState {
  LivePreviewBinding get _previewBinding => LivePreviewBinding(
    controller: c,
    overlayEditor: widget.overlayEditor,
    previewKey: _previewKey,
    overlayKey: _overlayKey,
    onLayoutTarget: _setLayoutTarget,
    onEditSubtitles: _openWritingDialog,
    onOpenFull: (L10n l) => _openVideo(
      filePath: c.videoPath,
      contentUri: c.videoUri,
      title: c.videoName ?? l.importVideo,
    ),
  );

  Widget _liveBox(NaraPalette p, L10n l) {
    return NaraCard(
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.tune_rounded, size: 16, color: p.teal),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${l.editingLabel}: ${_layoutTargetLabel(l)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: l.isMyanmar ? kMyanmarFont : null,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: p.ink,
                  ),
                ),
              ),
              Semantics(
                label: l.liveViewTouch,
                toggled: c.motionTouchMode,
                child: Switch(
                  value: c.motionTouchMode,
                  onChanged: c.busy ? null : c.setMotionTouchMode,
                  activeTrackColor: p.teal,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          _layoutChips(p, l),
          const SizedBox(height: 4),
          _TouchHint(
            active: c.motionTouchMode,
            hint: l.liveViewTouchHint,
            child: _preview(p, l),
          ),
        ],
      ),
    );
  }

  String _layoutTargetLabel(L10n l) => switch (c.layoutTarget) {
    'title' => l.layoutTitle,
    'watermark' => l.layoutWatermark,
    'logo' => l.layoutLogo,
    'template' => l.layoutTextCover,
    _ => l.layoutSubtitle,
  };

  Widget _layoutChips(NaraPalette p, L10n l) {
    final List<(String, String)> targets = <(String, String)>[
      ('title', l.layoutTitle),
      ('subtitle', l.layoutSubtitle),
      ('watermark', l.layoutWatermark),
      ('logo', l.layoutLogo),
      ('template', l.layoutTextCover),
    ];
    return Wrap(
      spacing: 5,
      runSpacing: 5,
      children: targets
          .map(((String, String) target) {
            final bool on = c.layoutTarget == target.$1;
            return Semantics(
              button: true,
              selected: on,
              label: target.$2,
              child: InkWell(
                onTap: c.busy ? null : () => _setLayoutTarget(target.$1),
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  height: 48,
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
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
                          fontSize: 11,
                          fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                          color: on ? p.onTeal : p.muted,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          })
          .toList(growable: false),
    );
  }

  Widget _motionLibraryCard(NaraPalette p, L10n l) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 2, 2, 4),
          child: NaraSectionTitle(
            title: l.motionLibrary,
            action: Text(
              l.motionCategoryCount(4),
              style: TextStyle(fontSize: 12, color: p.muted),
            ),
          ),
        ),
        MotionLibraryPanel(controller: c),
      ],
    );
  }

  Widget _preview(NaraPalette p, L10n l) => _previewBinding.build(
    p,
    l,
    overlayEditMode: _tool == 'recap',
    headerTitle: 'Live Box Player',
    headerTouch: false,
  );

  Widget _liveCard(NaraPalette p, L10n l, {bool showActions = true}) {
    return _Card(
      p: p,
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _previewBinding.build(p, l, overlayEditMode: _tool == 'overlay'),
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
                    if (value != 'reset') return;
                    c.resetLayout('subtitle');
                    c.resetLayout('title');
                    c.resetLayout('watermark');
                    // Logo and text cover reset through the overlay path the
                    // Image tool uses, so there is one reset implementation.
                    widget.overlayEditor?.snapSelected();
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(
                        SnackBar(content: Text(l.resetAllLayouts)),
                      );
                  },
                  itemBuilder: (BuildContext context) =>
                      <PopupMenuEntry<String>>[
                        PopupMenuItem<String>(
                          value: 'reset',
                          child: ListTile(
                            dense: true,
                            leading: const Icon(
                              Icons.restart_alt_rounded,
                              size: 18,
                            ),
                            title: Text(l.resetLayout),
                          ),
                        ),
                      ],
                  child: _MoreMenuLabel(label: l.more, busy: c.busy),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Shows a short gesture hint over the preview after touch mode is enabled.
class _TouchHint extends StatefulWidget {
  const _TouchHint({
    required this.active,
    required this.hint,
    required this.child,
  });

  final bool active;
  final String hint;
  final Widget child;

  @override
  State<_TouchHint> createState() => _TouchHintState();
}

class _TouchHintState extends State<_TouchHint> {
  Timer? _timer;
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    if (widget.active) _show();
  }

  @override
  void didUpdateWidget(covariant _TouchHint oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) _show();
  }

  void _show() {
    _timer?.cancel();
    _visible = true;
    _timer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _visible = false);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    return Stack(
      children: <Widget>[
        widget.child,
        if (_visible)
          Positioned(
            left: 8,
            top: 8,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: p.ink.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  child: Text(
                    widget.hint,
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Visual label for the More menu; the menu owns the tap target.
class _MoreMenuLabel extends StatelessWidget {
  const _MoreMenuLabel({required this.label, required this.busy});

  final String label;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: p.ink.withValues(alpha: busy ? 0.08 : 0.24)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            Icons.more_horiz_rounded,
            size: 16,
            color: busy ? p.muted : p.ink,
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: busy ? p.muted : p.ink,
            ),
          ),
        ],
      ),
    );
  }
}
