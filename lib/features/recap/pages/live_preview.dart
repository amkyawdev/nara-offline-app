import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import 'package:nara_tts/app/palette.dart';
import 'package:nara_tts/app/theme.dart';
import 'package:nara_tts/core/settings/app_settings.dart';
import 'package:nara_tts/core/settings/app_strings.dart';
import 'package:nara_tts/features/image_editor/controllers/image_editor_controller.dart';
import 'package:nara_tts/features/image_editor/models/overlay_item.dart';
import 'package:nara_tts/features/image_editor/widgets/overlay_canvas.dart';
import 'package:nara_tts/features/recap/models/recap_catalog.dart';
import 'package:nara_tts/features/tts/services/nara_frontend.dart';

/// Inline live editor for the recap.
///
/// The source clip plays inside a box that keeps its original aspect ratio
/// (16:9 landscape or 9:16 portrait), auto-fitted to the available width. The
/// subtitle style and one of ten text animations are drawn on top while the
/// user edits. Playback controls hide themselves and reappear on tap.
class RecapLivePreview extends StatefulWidget {
  const RecapLivePreview({
    super.key,
    this.videoPath,
    this.contentUri,
    required this.sourceWidth,
    required this.sourceHeight,
    required this.outputWidth,
    required this.outputHeight,
    required this.cues,
    required this.fallbackText,
    required this.title,
    required this.watermark,
    required this.subtitlePosition,
    required this.subtitleAlign,
    required this.subtitleSize,
    required this.subtitleMaxLines,
    required this.textColor,
    required this.backgroundColor,
    required this.backgroundOpacity,
    required this.fontFamily,
    required this.animation,
    required this.subtitleX,
    required this.subtitleY,
    required this.subtitleScale,
    required this.titleX,
    required this.titleY,
    required this.titleScale,
    required this.watermarkX,
    required this.watermarkY,
    required this.watermarkScale,
    this.motionKeyframes = const <MotionKeyframe>[],
    this.effects = const <String>[],
    this.effectIntensity = 0.5,
    required this.layoutTarget,
    required this.onLayout,
    required this.onLayoutTarget,
    required this.onEditSubtitles,
    required this.onOpenFull,
    this.onPosition,
    this.overlayEditor,
    this.overlayInteractive = false,
    this.overlayEditMode = false,
    this.onOverlayEdit,
    this.onOverlayLayerMenu,
    this.onOverlayLayout,
    this.onOverlayReset,
    this.motionTouch = false,
    this.onMotionGesture,
    this.headerTitle,
    this.onMotionTouchChanged,
  });

  final String? videoPath;
  final String? contentUri;
  final int sourceWidth;
  final int sourceHeight;
  final int outputWidth;
  final int outputHeight;
  final List<SrtCue> cues;
  final String fallbackText;
  final String title;
  final String watermark;
  final String subtitlePosition;
  final String subtitleAlign;
  final double subtitleSize;
  final int subtitleMaxLines;
  final int textColor;
  final int backgroundColor;
  final double backgroundOpacity;
  final String fontFamily;
  final String animation;
  final double subtitleX;
  final double subtitleY;
  final double subtitleScale;
  final double titleX;
  final double titleY;
  final double titleScale;
  final double watermarkX;
  final double watermarkY;
  final double watermarkScale;
  final List<MotionKeyframe> motionKeyframes;
  final List<String> effects;
  final double effectIntensity;
  final String layoutTarget;
  final void Function(String element, double? x, double? y, double? scale)
      onLayout;
  final ValueChanged<String> onLayoutTarget;
  final VoidCallback onEditSubtitles;
  final VoidCallback onOpenFull;
  final ValueChanged<int>? onPosition;
  final ImageEditorController? overlayEditor;
  final bool overlayInteractive;

  /// The Image tool keeps every overlay visible while editing, independent of
  /// the playhead, so templates can always be seen and moved.
  final bool overlayEditMode;
  final ValueChanged<OverlayItem>? onOverlayEdit;
  final ValueChanged<OverlayItem>? onOverlayLayerMenu;

  /// Motion Editing: drag/pinch/rotate the live frame instead of overlays.
  final bool motionTouch;
  final void Function(double scale, double dx, double dy, double rotation)?
      onMotionGesture;

  /// Overrides the header label (for example "Live Box Player").
  final String? headerTitle;
  final ValueChanged<bool>? onMotionTouchChanged;

  /// Moves/scales the selected overlay (normalised centre + size).
  final void Function(double cx, double cy, double w, double h)? onOverlayLayout;
  final VoidCallback? onOverlayReset;

  @override
  State<RecapLivePreview> createState() => RecapLivePreviewState();
}

class RecapLivePreviewState extends State<RecapLivePreview>
    with TickerProviderStateMixin {
  VideoPlayerController? _controller;
  String? _error;
  bool _controlsVisible = true;
  bool _lastPlaying = false;
  Timer? _hideTimer;
  Timer? _typeTimer;
  late final AnimationController _intro;
  late final AnimationController _wave;
  String _activeText = '';
  int _visibleChars = 0;
  Offset _gestureStart = Offset.zero;
  double _startX = 0;
  double _startY = 0;
  double _startScale = 1;
  double _startOverlayW = 0.2;
  double _startOverlayH = 0.2;

  @override
  void initState() {
    super.initState();
    _intro = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    )..value = 1;
    _wave = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat();
    _activeText = widget.fallbackText;
    _visibleChars = _activeText.length;
    _open();
  }

  @override
  void didUpdateWidget(covariant RecapLivePreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.videoPath != widget.videoPath ||
        oldWidget.contentUri != widget.contentUri) {
      _open();
      return;
    }
    if (oldWidget.animation != widget.animation) {
      _startTypewriter(_activeText);
      _intro.forward(from: 0);
    }
    if (oldWidget.cues != widget.cues ||
        oldWidget.fallbackText != widget.fallbackText) {
      // Show the first SRT line immediately, even while the player is paused
      // or still initialising.
      if (widget.fallbackText.trim().isNotEmpty) {
        _activeText = widget.fallbackText;
        _startTypewriter(_activeText);
        _intro.forward(from: 0);
      }
      _tick();
      if (mounted) setState(() {});
    }
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _typeTimer?.cancel();
    _controller?.removeListener(_tick);
    _controller?.dispose();
    _intro.dispose();
    _wave.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    final List<VideoPlayerController> candidates = <VideoPlayerController>[];
    final String? path = widget.videoPath;
    if (path != null && path.isNotEmpty) {
      candidates.add(VideoPlayerController.file(File(path)));
    }
    final String? uri = widget.contentUri;
    if (uri != null && uri.isNotEmpty) {
      final Uri parsed = Uri.parse(uri);
      // A file:// URI is already covered by the local file controller.
      if (candidates.isEmpty || parsed.scheme != 'file') {
        candidates.add(VideoPlayerController.contentUri(parsed));
      }
    }
    if (candidates.isEmpty) return;
    Object? last;
    for (final VideoPlayerController next in candidates) {
      try {
        await next.initialize();
        next.setLooping(true);
        next.addListener(_tick);
        if (!mounted) {
          next.dispose();
          return;
        }
        final VideoPlayerController? old = _controller;
        old?.removeListener(_tick);
        old?.dispose();
        setState(() {
          _controller = next;
          _error = null;
        });
        _restartHide();
        _tick();
        return;
      } on Object catch (exception) {
        last = exception;
        next.dispose();
      }
    }
    if (mounted) setState(() => _error = '${last ?? 'video error'}');
  }

  double get _aspect {
    if (widget.outputWidth > 0 && widget.outputHeight > 0) {
      return widget.outputWidth / widget.outputHeight;
    }
    final VideoPlayerController? c = _controller;
    if (c != null && c.value.isInitialized && c.value.aspectRatio > 0) {
      return c.value.aspectRatio;
    }
    if (widget.sourceWidth > 0 && widget.sourceHeight > 0) {
      return widget.sourceWidth / widget.sourceHeight;
    }
    return 16 / 9;
  }

  void _tick() {
    final VideoPlayerController? c = _controller;
    if (c == null || !c.value.isInitialized) return;
    final int position = c.value.position.inMilliseconds;
    widget.onPosition?.call(position);
    int active = -1;
    for (var i = 0; i < widget.cues.length; i++) {
      final SrtCue cue = widget.cues[i];
      if (position >= cue.startMs && position <= cue.endMs) {
        active = i;
        break;
      }
    }
    final String text =
        active >= 0 ? widget.cues[active].text : widget.fallbackText;
    final bool playing = c.value.isPlaying;
    if (text != _activeText) {
      _activeText = text;
      _startTypewriter(text);
      _intro.forward(from: 0);
      if (mounted) setState(() {});
    } else if (playing != _lastPlaying) {
      _lastPlaying = playing;
      if (mounted) setState(() {});
    }
  }

  void _startTypewriter(String text) {
    _typeTimer?.cancel();
    _visibleChars = text.length;
    if (widget.animation != 'typewriter') return;
    _visibleChars = 0;
    _typeTimer = Timer.periodic(const Duration(milliseconds: 28), (Timer timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_visibleChars >= text.length) {
        timer.cancel();
        return;
      }
      setState(() => _visibleChars++);
    });
  }

  void _restartHide() {
    _hideTimer?.cancel();
    if (!_controlsVisible && mounted) {
      setState(() => _controlsVisible = true);
    }
    _hideTimer = Timer(const Duration(seconds: 3), () {
      if (!mounted) return;
      if (widget.overlayInteractive) return;
      if (_controller?.value.isPlaying ?? false) {
        setState(() => _controlsVisible = false);
      }
    });
  }

  void _toggleControls() {
    if (_controlsVisible) {
      _hideTimer?.cancel();
      setState(() => _controlsVisible = false);
    } else {
      _restartHide();
    }
  }

  String get _displayText {
    if (_activeText.trim().isNotEmpty) return _activeText;
    if (widget.fallbackText.trim().isNotEmpty) return widget.fallbackText;
    final int position = _controller?.value.position.inMilliseconds ?? 0;
    for (final SrtCue cue in widget.cues) {
      if (position >= cue.startMs && position <= cue.endMs) return cue.text;
    }
    return widget.cues.isNotEmpty ? widget.cues.first.text : '';
  }

  double _effectiveX(String element) {
    if (element == 'logo' || element == 'template') {
      final OverlayItem? item = widget.overlayEditor?.selected;
      return item == null ? 0.5 : item.x + item.w / 2;
    }
    if (element == 'title') return widget.titleX >= 0 ? widget.titleX : 0.5;
    if (element == 'watermark') {
      return widget.watermarkX >= 0 ? widget.watermarkX : 0.88;
    }
    if (widget.subtitleX >= 0) return widget.subtitleX;
    return switch (widget.subtitleAlign) {
      'left' => 0.2,
      'right' => 0.8,
      _ => 0.5,
    };
  }

  double _effectiveY(String element) {
    if (element == 'logo' || element == 'template') {
      final OverlayItem? item = widget.overlayEditor?.selected;
      return item == null ? 0.5 : item.y + item.h / 2;
    }
    if (element == 'title') return widget.titleY >= 0 ? widget.titleY : 0.1;
    if (element == 'watermark') {
      return widget.watermarkY >= 0 ? widget.watermarkY : 0.07;
    }
    if (widget.subtitleY >= 0) return widget.subtitleY;
    return switch (widget.subtitlePosition) {
      'top' => 0.14,
      'middle' => 0.5,
      _ => 0.88,
    };
  }

  double _effectiveScale(String element) {
    if (element == 'logo' || element == 'template') return 1;
    if (element == 'title') return widget.titleScale;
    if (element == 'watermark') return widget.watermarkScale;
    return widget.subtitleScale;
  }

  void _onScaleStart(ScaleStartDetails details) {
    if (_isOverlayTarget) {
      final ImageEditorController? editor = widget.overlayEditor;
      if (editor != null) {
        final bool wantText = widget.layoutTarget == 'template';
        bool matchesTarget(OverlayItem item) => wantText
            ? (item.kind == OverlayKind.textBox || item.introMs > 0)
            : (item.kind != OverlayKind.textBox && item.introMs == 0);
        final OverlayItem? current = editor.selected;
        if (current == null || !matchesTarget(current)) {
          final List<OverlayItem> candidates =
              editor.overlays.where(matchesTarget).toList(growable: false);
          editor.select(candidates.isEmpty ? null : candidates.last.id);
        }
      }
    }
    _gestureStart = details.focalPoint;
    _startX = _effectiveX(widget.layoutTarget);
    _startY = _effectiveY(widget.layoutTarget);
    _startScale = _effectiveScale(widget.layoutTarget);
    final OverlayItem? item = widget.overlayEditor?.selected;
    _startOverlayW = item?.w ?? 0.2;
    _startOverlayH = item?.h ?? 0.2;
  }

  void _onScaleUpdate(ScaleUpdateDetails details, double width, double height) {
    if (width <= 0 || height <= 0) return;
    final double dx = details.focalPoint.dx - _gestureStart.dx;
    final double dy = details.focalPoint.dy - _gestureStart.dy;
    if (widget.motionTouch) {
      widget.onMotionGesture?.call(
        details.scale,
        dx / width,
        dy / height,
        details.rotation * 180 / math.pi,
      );
      return;
    }
    final double x = (_startX + dx / width).clamp(0.0, 1.0);
    final double y = (_startY + dy / height).clamp(0.0, 1.0);
    if (widget.layoutTarget == 'logo' || widget.layoutTarget == 'template') {
      final double w = (_startOverlayW * details.scale).clamp(0.05, 1.0);
      final double h = (_startOverlayH * details.scale).clamp(0.03, 1.0);
      widget.onOverlayLayout?.call(x, y, w, h);
      return;
    }
    final double scale = (_startScale * details.scale).clamp(0.5, 3.0);
    widget.onLayout(
      widget.layoutTarget,
      x,
      y,
      details.pointerCount >= 2 ? scale : null,
    );
  }

  /// Jumps to the first frame so intro cards can be seen and edited.
  void seekToStart() {
    final VideoPlayerController? video = _controller;
    if (video == null || !video.value.isInitialized) return;
    video.seekTo(Duration.zero);
    video.pause();
  }

  bool get _isOverlayTarget =>
      widget.layoutTarget == 'logo' || widget.layoutTarget == 'template';

  /// Direct item gestures are only used when the dropdown is not targeting an
  /// overlay; otherwise the whole video behaves like Title/Watermark.
  bool get _canvasTakesGestures => widget.overlayInteractive && !_isOverlayTarget;


  String _time(Duration value) {
    final int minutes = value.inMinutes;
    final int seconds = value.inSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Icon(Icons.live_tv_rounded, size: 18, color: p.gold),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                widget.headerTitle ?? l.liveEditing,
                style: TextStyle(
                  fontFamily: l.isMyanmar ? kMyanmarFont : null,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Text(
              l.previewAutoFit,
              style: TextStyle(fontSize: 10.5, color: p.muted),
            ),
            IconButton(
              onPressed: () {
                final VideoPlayerController? player = _controller;
                if (player == null || !player.value.isInitialized) return;
                if (player.value.isPlaying) {
                  player.pause();
                } else {
                  player.play();
                }
                _restartHide();
                setState(() {});
              },
              tooltip: 'Play / pause',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 30, height: 30),
              visualDensity: VisualDensity.compact,
              icon: Icon(
                (_controller?.value.isPlaying ?? false)
                    ? Icons.pause_rounded
                    : Icons.play_arrow_rounded,
                size: 20,
                color: p.teal,
              ),
            ),
            if (widget.onMotionTouchChanged != null) ...<Widget>[
              Text(
                'Touch',
                style: TextStyle(fontSize: 9.5, color: p.muted),
              ),
              Switch(
                value: widget.motionTouch,
                onChanged: widget.onMotionTouchChanged,
                activeTrackColor: p.teal,
              ),
            ],
            const SizedBox(width: 6),
            IconButton(
              onPressed: widget.onEditSubtitles,
              tooltip: l.subtitleEditor,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 32, height: 32),
              visualDensity: VisualDensity.compact,
              icon: Icon(Icons.tune_rounded, size: 18, color: p.teal),
            ),
          ],
        ),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final double maxHeight =
                MediaQuery.sizeOf(context).height * 0.42;
            double width = constraints.maxWidth;
            double height = width / _aspect;
            if (height > maxHeight) {
              height = maxHeight;
              width = height * _aspect;
            }
            return Center(
              child: SizedBox(
                width: width,
                height: height,
                child: _player(p, l, width, height),
              ),
            );
          },
        ),
        const SizedBox(height: 8),
        Row(
          children: <Widget>[
            Icon(Icons.open_with_rounded, size: 16, color: p.teal),
            const SizedBox(width: 6),
            Text(
              '${l.layoutTarget}:',
              style: TextStyle(fontSize: 11, color: p.muted),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: widget.layoutTarget,
                  isDense: true,
                  isExpanded: true,
                  items: <DropdownMenuItem<String>>[
                    DropdownMenuItem<String>(
                        value: 'subtitle', child: Text(l.layoutSubtitle)),
                    DropdownMenuItem<String>(
                        value: 'title', child: Text(l.layoutTitle)),
                    DropdownMenuItem<String>(
                        value: 'watermark', child: Text(l.layoutWatermark)),
                    DropdownMenuItem<String>(
                        value: 'template', child: Text('Text cover')),
                    DropdownMenuItem<String>(
                        value: 'logo', child: Text('Logo')),
                  ],
                  onChanged: (String? value) {
                    if (value != null) widget.onLayoutTarget(value);
                  },
                ),
              ),
            ),
            TextButton(
              onPressed: () {
                if (widget.layoutTarget == 'logo' ||
                    widget.layoutTarget == 'template') {
                  widget.onOverlayReset?.call();
                } else {
                  widget.onLayout(widget.layoutTarget, -1, -1, 1);
                }
              },
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: const Size(0, 30),
                textStyle: const TextStyle(fontSize: 11),
              ),
              child: Text(l.resetLayout),
            ),
          ],
        ),
        Text(
          l.touchHint,
          style: TextStyle(fontSize: 10.5, color: p.muted),
        ),
      ],
    );
  }

  Widget _player(NaraPalette p, L10n l, double width, double height) {
    final VideoPlayerController? c = _controller;
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: ColoredBox(
        color: Colors.black,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            if (_error != null)
              Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        _error!,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontFamily: l.isMyanmar ? kMyanmarFont : null,
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextButton.icon(
                        onPressed: widget.onOpenFull,
                        icon: const Icon(Icons.open_in_new_rounded, size: 16),
                        label: Text(l.watchVideo),
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white,
                          textStyle: const TextStyle(fontSize: 11.5),
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else if (c == null || !c.value.isInitialized)
              Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  if ((widget.videoPath?.isNotEmpty ?? false) ||
                      (widget.contentUri?.isNotEmpty ?? false))
                    const Center(child: CircularProgressIndicator())
                  else
                    Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          const Icon(
                            Icons.movie_outlined,
                            color: Colors.white54,
                            size: 28,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            l.livePreview,
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 11,
                              fontFamily:
                                  l.isMyanmar ? kMyanmarFont : null,
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (widget.overlayEditor != null)
                    AnimatedBuilder(
                      animation: widget.overlayEditor!,
                      builder: (BuildContext context, Widget? _) => OverlayCanvas(
                        controller: widget.overlayEditor!,
                        interactive: widget.overlayInteractive,
                        showHandles: widget.overlayInteractive,
                        positionMs: -1,
                        onEditRequested: widget.onOverlayEdit,
                        onLayerMenu: widget.onOverlayLayerMenu,
                      ),
                    ),
                ],
              )
            else
              Center(
                child: AspectRatio(
                  aspectRatio: c.value.aspectRatio,
                  child: LayoutBuilder(
                    builder: (BuildContext context, BoxConstraints box) {
                      final double w = box.maxWidth;
                      final double h = box.maxHeight;
                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _canvasTakesGestures ? null : _toggleControls,
                        onScaleStart:
                            _canvasTakesGestures ? null : _onScaleStart,
                        onScaleUpdate: _canvasTakesGestures
                            ? null
                            : (ScaleUpdateDetails details) =>
                                _onScaleUpdate(details, w, h),
                        child: Stack(
                          fit: StackFit.expand,
                          children: <Widget>[
                            AnimatedBuilder(
                              animation: _wave,
                              builder: (BuildContext context, Widget? child) {
                                final MotionKeyframe frame =
                                    _motionFrame(_wave.value);
                                final Matrix4 matrix = Matrix4.identity()
                                  ..translate(frame.dx * w, frame.dy * h)
                                  ..rotateZ(frame.rotation * math.pi / 180)
                                  ..scale(frame.scale);
                                return Transform(
                                  alignment: Alignment.center,
                                  transform: matrix,
                                  child: _grade(child!),
                                );
                              },
                              child: VideoPlayer(c),
                            ),
                            // Same frame, same order as the export: images and
                            // templates under the burned subtitles.
                            if (widget.overlayEditor != null)
                              AnimatedBuilder(
                                animation: widget.overlayEditor!,
                                builder: (BuildContext context, Widget? _) =>
                                    OverlayCanvas(
                                  controller: widget.overlayEditor!,
                                  interactive: _canvasTakesGestures,
                                  showHandles: _canvasTakesGestures,
                                  positionMs:
                                      (_canvasTakesGestures ||
                                              _isOverlayTarget ||
                                              widget.overlayEditMode)
                                          ? -1
                                          : c.value.position.inMilliseconds,
                                  onEditRequested: widget.onOverlayEdit,
                                  onLayerMenu: widget.onOverlayLayerMenu,
                                ),
                              ),
                            IgnorePointer(child: _overlay(p, l, w, h)),
                            _controls(p, l),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  MotionKeyframe _motionFrame(double t) {
    final List<MotionKeyframe> frames = widget.motionKeyframes;
    if (frames.length < 2) {
      return const MotionKeyframe(
        time: 0,
        scale: 1,
        dx: 0,
        dy: 0,
        rotation: 0,
      );
    }
    final List<MotionKeyframe> sorted = List<MotionKeyframe>.of(frames)
      ..sort((MotionKeyframe a, MotionKeyframe b) => a.time.compareTo(b.time));
    if (t <= sorted.first.time) return sorted.first;
    if (t >= sorted.last.time) return sorted.last;
    for (var index = 0; index < sorted.length - 1; index++) {
      final MotionKeyframe a = sorted[index];
      final MotionKeyframe b = sorted[index + 1];
      if (t >= a.time && t <= b.time) {
        final double span =
            (b.time - a.time).abs() < 1e-6 ? 1e-6 : b.time - a.time;
        final double f = (t - a.time) / span;
        return MotionKeyframe(
          time: t,
          scale: a.scale + (b.scale - a.scale) * f,
          dx: a.dx + (b.dx - a.dx) * f,
          dy: a.dy + (b.dy - a.dy) * f,
          rotation: a.rotation + (b.rotation - a.rotation) * f,
        );
      }
    }
    return sorted.last;
  }

  Widget _grade(Widget child) {
    final Set<String> selected = widget.effects.toSet();
    final double intensity = widget.effectIntensity.clamp(0.0, 1.0);
    List<double>? matrix;
    if (selected.contains('film_look')) {
      matrix = <double>[
        1.08, 0.03, 0.0, 0.0, 6 * intensity,
        0.02, 1.02, 0.0, 0.0, 3 * intensity,
        0.0, 0.0, 0.92, 0.0, -4 * intensity,
        0.0, 0.0, 0.0, 1.0, 0.0,
      ];
    } else if (selected.contains('cinematic_colours')) {
      matrix = <double>[
        1.05, 0.0, 0.0, 0.0, 5 * intensity,
        0.0, 1.0, 0.0, 0.0, 2 * intensity,
        0.0, 0.04, 0.96, 0.0, -5 * intensity,
        0.0, 0.0, 0.0, 1.0, 0.0,
      ];
    } else if (selected.contains('grade_slider')) {
      final double c = 1.0 + 0.18 * intensity;
      final double t = 128 * (1 - c);
      matrix = <double>[
        c, 0, 0, 0, t,
        0, c, 0, 0, t,
        0, 0, c, 0, t,
        0, 0, 0, 1, 0,
      ];
    } else if (selected.contains('day_dial')) {
      final double b = 1.0 + 0.12 * intensity;
      matrix = <double>[
        b, 0, 0, 0, 0,
        0, b, 0, 0, 0,
        0, 0, b, 0, 0,
        0, 0, 0, 1, 0,
      ];
    }
    if (matrix == null) return child;
    return ColorFiltered(
      colorFilter: ColorFilter.matrix(matrix),
      child: child,
    );
  }

  Widget _overlay(NaraPalette p, L10n l, double width, double height) {
    final String text = _displayText;
    final int visible = widget.animation == 'typewriter'
        ? _visibleChars.clamp(0, text.length)
        : text.length;
    final String shown = visible >= text.length
        ? text
        : text.substring(0, visible);
    final double fontSize = (width * widget.subtitleSize * widget.subtitleScale)
        .clamp(8.0, 96.0);
    final double titleSize = (width * 0.045 * widget.titleScale).clamp(9.0, 72.0);
    final Color titleColor = Color(widget.textColor);
    final Color titleBackground = Color(widget.backgroundColor);
    final Widget? titleWidget = widget.title.trim().isEmpty
        ? null
        : Container(
            padding: EdgeInsets.symmetric(
              horizontal: titleSize * 0.35,
              vertical: titleSize * 0.18,
            ),
            decoration: BoxDecoration(
              color: titleBackground.withValues(
                alpha: titleBackground.a * 0.35,
              ),
              borderRadius: BorderRadius.circular(titleSize * 0.22),
            ),
            child: Text(
              widget.title,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: widget.fontFamily,
                fontSize: titleSize,
                fontWeight: FontWeight.w800,
                color: titleColor,
                shadows: const <Shadow>[
                  Shadow(offset: Offset(1, 1), blurRadius: 3, color: Colors.black),
                ],
              ),
            ),
          );
    final Widget? watermarkWidget = widget.watermark.trim().isEmpty
        ? null
        : ConstrainedBox(
            constraints: BoxConstraints(maxWidth: width * 0.5),
            child: Text(
              widget.watermark,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: widget.fontFamily,
                fontSize:
                    (width * 0.026 * widget.watermarkScale).clamp(7.0, 40.0),
                fontWeight: FontWeight.w600,
                color: Colors.white.withValues(alpha: 0.9),
                shadows: const <Shadow>[
                  Shadow(offset: Offset(1, 1), blurRadius: 2, color: Colors.black),
                ],
              ),
            ),
          );
    return Stack(
      children: <Widget>[
        if (titleWidget != null)
          widget.titleX >= 0 && widget.titleY >= 0
              ? Positioned(
                  left: width * widget.titleX,
                  top: height * widget.titleY,
                  child: FractionalTranslation(
                    translation: const Offset(-0.5, -0.5),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: width * 0.9),
                      child: titleWidget,
                    ),
                  ),
                )
              : Positioned(
                  left: width * 0.06,
                  right: width * 0.06,
                  top: height * 0.06,
                  child: titleWidget,
                ),
        if (watermarkWidget != null)
          widget.watermarkX >= 0 && widget.watermarkY >= 0
              ? Positioned(
                  left: width * widget.watermarkX,
                  top: height * widget.watermarkY,
                  child: FractionalTranslation(
                    translation: const Offset(-0.5, -0.5),
                    child: watermarkWidget,
                  ),
                )
              : Positioned(
                  right: width * 0.06,
                  top: height * 0.06,
                  child: watermarkWidget,
                ),
        Positioned.fill(
          child: _animatedSubtitle(p, shown, fontSize, width, height),
        ),
      ],
    );
  }

  Widget _animatedSubtitle(
    NaraPalette p,
    String text,
    double fontSize,
    double width,
    double height,
  ) {
    final Widget content = _subtitleBox(p, text, fontSize);
    final Widget animated = AnimatedBuilder(
      animation: Listenable.merge(<Listenable>[_intro, _wave]),
      builder: (BuildContext context, Widget? child) {
        final double t = Curves.easeOut.transform(_intro.value);
        Widget value = child!;
        switch (widget.animation) {
          case 'none':
            break;
          case 'slide_up':
            value = Transform.translate(
              offset: Offset(0, (1 - t) * 26),
              child: Opacity(opacity: t, child: value),
            );
          case 'slide_left':
            value = Transform.translate(
              offset: Offset(-(1 - t) * 30, 0),
              child: Opacity(opacity: t, child: value),
            );
          case 'pop':
            value = Transform.scale(
              scale: 0.75 + 0.25 * Curves.elasticOut.transform(_intro.value),
              child: Opacity(opacity: t, child: value),
            );
          case 'blur_in':
            value = Transform.scale(
              scale: 0.98 + 0.02 * t,
              child: Opacity(opacity: t, child: value),
            );
          case 'bounce':
            final double bounce = Curves.elasticOut.transform(_intro.value);
            value = Transform.translate(
              offset: Offset(0, (1 - bounce) * -16),
              child: Opacity(opacity: t, child: value),
            );
          case 'rotate':
            value = Transform.rotate(
              angle: (1 - t) * -0.12,
              child: Opacity(opacity: t, child: value),
            );
          case 'zoom_out':
            value = Transform.scale(
              scale: 1.25 - 0.25 * t,
              child: Opacity(opacity: t, child: value),
            );
          case 'karaoke':
            value = Transform.scale(
              scale: 0.96 + 0.04 * t,
              child: Opacity(opacity: t, child: value),
            );
          case 'wave':
            final double dy = math.sin(_wave.value * 2 * math.pi) * 3.0;
            value = Transform.translate(
              offset: Offset(0, dy),
              child: value,
            );
          case 'typewriter':
            break;
          default:
            value = Opacity(opacity: t, child: value);
        }
        return value;
      },
      child: content,
    );
    if (widget.subtitleX >= 0 && widget.subtitleY >= 0) {
      return Stack(
        children: <Widget>[
          Positioned(
            left: width * widget.subtitleX,
            top: height * widget.subtitleY,
            child: FractionalTranslation(
              translation: const Offset(-0.5, -0.5),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: width * 0.92),
                child: animated,
              ),
            ),
          ),
        ],
      );
    }
    final Alignment alignment = switch (widget.subtitlePosition) {
      'top' => switch (widget.subtitleAlign) {
          'left' => Alignment.topLeft,
          'right' => Alignment.topRight,
          _ => Alignment.topCenter,
        },
      'middle' => switch (widget.subtitleAlign) {
          'left' => Alignment.centerLeft,
          'right' => Alignment.centerRight,
          _ => Alignment.center,
        },
      _ => switch (widget.subtitleAlign) {
          'left' => Alignment.bottomLeft,
          'right' => Alignment.bottomRight,
          _ => Alignment.bottomCenter,
        },
    };
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      child: Align(alignment: alignment, child: animated),
    );
  }


  Widget _subtitleBox(NaraPalette p, String text, double fontSize) {
    final Color foreground = Color(widget.textColor);
    final Color background = Color(widget.backgroundColor);
    final int alpha = (widget.backgroundColor >> 24) & 0xFF;
    final double opacity = widget.backgroundOpacity.clamp(0.0, 1.0);
    final bool hasBackground = alpha > 0 && opacity > 0;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: fontSize * 0.35,
        vertical: fontSize * 0.18,
      ),
      decoration: hasBackground
          ? BoxDecoration(
              color: background.withValues(alpha: (alpha / 255) * opacity),
              borderRadius: BorderRadius.circular(fontSize * 0.22),
            )
          : null,
      child: Text(
        text,
        textAlign: switch (widget.subtitleAlign) {
          'left' => TextAlign.left,
          'right' => TextAlign.right,
          _ => TextAlign.center,
        },
        maxLines: widget.subtitleMaxLines,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontFamily: widget.fontFamily,
          fontSize: fontSize,
          height: 1.22,
          fontWeight: FontWeight.w700,
          color: foreground,
          shadows: const <Shadow>[
            Shadow(offset: Offset(1.2, 1.2), blurRadius: 2, color: Colors.black),
          ],
        ),
      ),
    );
  }

  Widget _controls(NaraPalette p, L10n l) {
    final VideoPlayerController? c = _controller;
    if (c == null) return const SizedBox.shrink();
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: AnimatedOpacity(
        opacity: _controlsVisible ? 1 : 0,
        duration: const Duration(milliseconds: 180),
        child: IgnorePointer(
          ignoring: !_controlsVisible,
          child: Container(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[
                  Colors.transparent,
                  Colors.black.withValues(alpha: 0.62),
                ],
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                VideoProgressIndicator(
                  c,
                  allowScrubbing: true,
                  colors: VideoProgressColors(
                    playedColor: p.gold,
                    bufferedColor: Colors.white.withValues(alpha: 0.3),
                    backgroundColor: Colors.white.withValues(alpha: 0.12),
                  ),
                ),
                Row(
                  children: <Widget>[
                    _miniIcon(
                      c.value.isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      () {
                        if (c.value.isPlaying) {
                          c.pause();
                        } else {
                          c.play();
                        }
                        _restartHide();
                      },
                    ),
                    Text(
                      '${_time(c.value.position)} / ${_time(c.value.duration)}',
                      style: const TextStyle(color: Colors.white, fontSize: 10.5),
                    ),
                    const Spacer(),
                    _miniIcon(Icons.replay_rounded, () {
                      c.seekTo(Duration.zero);
                      c.play();
                      _restartHide();
                    }),
                    _miniIcon(Icons.subtitles_outlined, widget.onEditSubtitles),
                    _miniIcon(Icons.fullscreen_rounded, widget.onOpenFull),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _miniIcon(IconData icon, VoidCallback onTap) {
    return IconButton(
      onPressed: onTap,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 30, height: 30),
      visualDensity: VisualDensity.compact,
      icon: Icon(icon, size: 18, color: Colors.white),
    );
  }
}
