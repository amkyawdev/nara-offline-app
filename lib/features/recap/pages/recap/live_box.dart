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
      onMotionTouchChanged: c.busy ? null : c.setMotionTouchMode,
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
      children: targets
          .map(((String, String) target) {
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
          })
          .toList(growable: false),
    );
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

  Widget _preview(NaraPalette p, L10n l) => _previewBinding.build(
    p,
    l,
    overlayEditMode: _tool == 'recap',
    headerTitle: 'Live Box Player',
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
                            leading: const Icon(
                              Icons.restart_alt_rounded,
                              size: 18,
                            ),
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
}
