import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import 'package:nara_tts/app/palette.dart';
import 'package:nara_tts/features/image_editor/controllers/image_editor_controller.dart';
import 'package:nara_tts/features/image_editor/models/overlay_item.dart';
import 'package:nara_tts/features/recap/models/recap_catalog.dart';
import 'package:nara_tts/features/tts/services/nara_frontend.dart';

import 'preview_body.dart';
import 'preview_controls.dart';
import 'preview_cues.dart';
import 'preview_gestures.dart';
import 'preview_stage.dart';
import 'preview_style.dart';
import 'preview_subtitles.dart';

/// Inline live editor: the source clip, the animated subtitle layer and the
/// touch controls, fitted to the available width.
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
    required this.style,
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
    this.showHeaderTools = true,
    this.heightFraction = 0.42,
    this.musicPath,
    this.musicVolume = 0.35,
    this.muteOriginal = false,
  });

  final String? videoPath;
  final String? contentUri;
  final int sourceWidth;
  final int sourceHeight;
  final int outputWidth;
  final int outputHeight;
  final List<SrtCue> cues;
  final String fallbackText;
  final PreviewTextStyle style;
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

  /// Hides the header tools icon (the live box keeps the header minimal).
  final bool showHeaderTools;

  /// Cap for the preview height as a fraction of the screen.
  final double heightFraction;

  /// Uploaded / recorded audio mixed into the live preview.
  final String? musicPath;
  final double musicVolume;
  final bool muteOriginal;

  /// Moves/scales the selected overlay (normalised centre + size).
  final void Function(double cx, double cy, double w, double h)?
  onOverlayLayout;
  final VoidCallback? onOverlayReset;

  @override
  State<RecapLivePreview> createState() => RecapLivePreviewState();
}

class RecapLivePreviewState extends State<RecapLivePreview>
    with TickerProviderStateMixin {
  VideoPlayerController? _controller;
  VideoPlayerController? _music;
  bool _muted = false;
  String? _error;
  late final ControlsAutoHide _controls;
  late final PreviewTypewriter _typewriter;
  late final AnimationController _intro;
  late final AnimationController _wave;
  String _activeText = '';
  final PreviewGestureTracker _gesture = PreviewGestureTracker();
  bool _lastPlaying = false;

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
    _controls = ControlsAutoHide(
      onChanged: () {
        if (mounted) setState(() {});
      },
      isPlaying: () => _controller?.value.isPlaying ?? false,
      keepVisible: () => widget.overlayInteractive,
    );
    _typewriter = PreviewTypewriter(
      onTick: () {
        if (mounted) setState(() {});
      },
    );
    _activeText = widget.fallbackText;
    _typewriter.reset(_activeText, animate: false);
    _open();
    _openMusic();
  }

  @override
  void didUpdateWidget(covariant RecapLivePreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.videoPath != widget.videoPath ||
        oldWidget.contentUri != widget.contentUri) {
      _open();
      return;
    }
    if (oldWidget.musicPath != widget.musicPath) {
      _openMusic();
    } else if (oldWidget.musicVolume != widget.musicVolume ||
        oldWidget.muteOriginal != widget.muteOriginal) {
      _applyVolumes();
    }
    if (oldWidget.style.animation != widget.style.animation) {
      _typewriter.reset(_activeText, animate: _isTypewriter);
      _intro.forward(from: 0);
    }
    if (oldWidget.cues != widget.cues ||
        oldWidget.fallbackText != widget.fallbackText) {
      // Show the first SRT line immediately, even while the player is paused
      // or still initialising.
      if (widget.fallbackText.trim().isNotEmpty) {
        _activeText = widget.fallbackText;
        _typewriter.reset(_activeText, animate: _isTypewriter);
        _intro.forward(from: 0);
      }
      _tick();
      if (mounted) setState(() {});
    }
  }

  @override
  void dispose() {
    _controls.dispose();
    _typewriter.dispose();
    _controller?.removeListener(_tick);
    _controller?.dispose();
    _music?.dispose();
    _intro.dispose();
    _wave.dispose();
    super.dispose();
  }

  bool get _isTypewriter => widget.style.animation == 'typewriter';

  Future<void> _open() async {
    final String? path = widget.videoPath;
    final String? uri = widget.contentUri;
    if ((path == null || path.isEmpty) && (uri == null || uri.isEmpty)) {
      final VideoPlayerController? old = _controller;
      old?.removeListener(_tick);
      old?.dispose();
      _controller = null;
      if (_error != null) _error = null;
      if (mounted) setState(() {});
      return;
    }
    try {
      final VideoPlayerController next = await openPreviewVideo(
        path: path,
        uri: uri,
      );
      next.addListener(_tick);
      if (!mounted) {
        next.dispose();
        return;
      }
      final VideoPlayerController? old = _controller;
      old?.removeListener(_tick);
      old?.dispose();
      await next.setVolume(0);
      setState(() {
        _controller = next;
        _error = null;
      });
      _controls.restart();
      _tick();
    } on Object catch (exception) {
      if (mounted) setState(() => _error = '$exception');
    }
  }

  /// Uploaded music and recorded voice both play here, looping, at the
  /// project's music volume. The clip's own audio is muted while it is loaded.
  Future<void> _openMusic() async {
    final String? path = widget.musicPath;
    final VideoPlayerController? old = _music;
    _music = null;
    old?.dispose();
    if (path == null || path.isEmpty) {
      if (mounted) setState(() {});
      return;
    }
    try {
      final VideoPlayerController music = VideoPlayerController.file(File(path));
      await music.initialize();
      await music.setLooping(true);
      await music.setVolume(widget.musicVolume.clamp(0.0, 1.0));
      if (!mounted) {
        music.dispose();
        return;
      }
      _music = music;
      await _applyVolumes();
      if (_controller?.value.isPlaying ?? false) {
        await music.play();
      }
      setState(() {});
    } catch (_) {
      // Audio-only previews are best effort; rendering still mixes the file.
    }
  }

  /// Mute button: silences both the clip and the uploaded audio.
  Future<void> _applyVolumes() async {
    await _controller?.setVolume(
      _muted || widget.muteOriginal ? 0 : 1,
    );
    await _music?.setVolume(
      _muted ? 0 : widget.musicVolume.clamp(0.0, 1.0),
    );
  }

  Future<void> _toggleMute() async {
    setState(() => _muted = !_muted);
    await _applyVolumes();
  }

  void _syncMusic() {
    final VideoPlayerController? music = _music;
    if (music == null || !music.value.isInitialized) return;
    final bool playing = _controller?.value.isPlaying ?? false;
    if (playing && !music.value.isPlaying) {
      music.play();
    } else if (!playing && music.value.isPlaying) {
      music.pause();
    }
  }

  double get _aspect {
    final bool hasVideo =
        (widget.videoPath?.isNotEmpty ?? false) ||
        (widget.contentUri?.isNotEmpty ?? false);
    if (!hasVideo) return 16 / 9;
    return previewAspectRatio(
      outputWidth: widget.outputWidth,
      outputHeight: widget.outputHeight,
      sourceWidth: widget.sourceWidth,
      sourceHeight: widget.sourceHeight,
      controller: _controller,
    );
  }

  void _tick() {
    final PreviewTickResult? tick = resolvePreviewTick(
      controller: _controller,
      cues: widget.cues,
      fallbackText: widget.fallbackText,
      activeText: _activeText,
      lastPlaying: _lastPlaying,
      onPosition: widget.onPosition,
    );
    if (tick == null) return;
    if (tick.text != _activeText) {
      _activeText = tick.text;
      _typewriter.reset(tick.text, animate: _isTypewriter);
      _intro.forward(from: 0);
      if (mounted) setState(() {});
    } else if (tick.playingChanged) {
      _lastPlaying = tick.playing;
      _syncMusic();
      if (mounted) setState(() {});
    }
  }

  String get _displayText => previewDisplayText(
    activeText: _activeText,
    fallbackText: widget.fallbackText,
    cues: widget.cues,
    positionMs: _controller?.value.position.inMilliseconds ?? 0,
  );

  PreviewLayoutValues get _layoutValues =>
      layoutValuesFor(widget.style, widget.overlayEditor?.selected);

  void _onScaleStart(ScaleStartDetails details) {
    _gesture.start(
      details,
      target: widget.layoutTarget,
      values: _layoutValues,
      overlay: widget.overlayEditor?.selected,
      overlayTarget: _isOverlayTarget,
      editor: widget.overlayEditor,
    );
  }

  void _onScaleUpdate(ScaleUpdateDetails details, double width, double height) {
    if (width <= 0 || height <= 0) return;
    final PreviewGestureUpdate update = _gesture.update(details);
    if (widget.motionTouch) {
      final PreviewGestureResult gesture = resolveMotionGesture(
        update: update,
        width: width,
        height: height,
      );
      widget.onMotionGesture?.call(
        gesture.scale ?? 1,
        gesture.x,
        gesture.y,
        gesture.rotationDegrees,
      );
      return;
    }
    final PreviewGestureResult result = resolveElementGesture(
      base: _gesture.base,
      update: update,
      width: width,
      height: height,
      overlayTarget: _isOverlayTarget,
    );
    if (result.isOverlay) {
      widget.onOverlayLayout?.call(
        result.x,
        result.y,
        result.overlayWidth!,
        result.overlayHeight!,
      );
      return;
    }
    widget.onLayout(widget.layoutTarget, result.x, result.y, result.scale);
  }

  /// Current playback position, or zero before the clip is ready.
  int get positionMs => _controller?.value.position.inMilliseconds ?? 0;

  /// Moves the preview to [positionMs] without starting playback.
  void seekTo(int positionMs) {
    final VideoPlayerController? video = _controller;
    if (video == null || !video.value.isInitialized) return;
    video.seekTo(Duration(milliseconds: positionMs.clamp(0, 1 << 31)));
    _controls.restart();
    setState(() {});
  }

  /// Jumps to the first frame so intro cards can be seen and edited.
  void seekToStart() {
    final VideoPlayerController? video = _controller;
    if (video == null || !video.value.isInitialized) return;
    video.seekTo(Duration.zero);
    video.pause();
    _music?.pause();
  }

  bool get _isOverlayTarget =>
      widget.layoutTarget == 'logo' || widget.layoutTarget == 'template';

  /// Direct item gestures are only used when the dropdown is not targeting an
  /// overlay; otherwise the whole video behaves like Title/Watermark.
  bool get _canvasTakesGestures =>
      widget.overlayInteractive && !_isOverlayTarget;

  void _togglePlay() {
    final VideoPlayerController? player = _controller;
    if (player == null || !player.value.isInitialized) return;
    if (player.value.isPlaying) {
      player.pause();
    } else {
      player.play();
    }
    _syncMusic();
    _controls.restart();
    setState(() {});
  }

  void _resetLayout() {
    if (_isOverlayTarget) {
      widget.onOverlayReset?.call();
    } else {
      widget.onLayout(widget.layoutTarget, -1, -1, 1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final VideoPlayerController? player = _controller;
    final bool ready = player != null && player.value.isInitialized;
    return PreviewBody(
      view: PreviewView(
        headerTitle: widget.headerTitle,
        isPlaying: ready && player.value.isPlaying,
        onTogglePlay: ready ? _togglePlay : null,
        muted: _muted,
        onToggleMute: _toggleMute,
        onEditSubtitles: widget.onEditSubtitles,
        showEditSubtitles: widget.showHeaderTools,
        motionTouch: widget.motionTouch,
        onMotionTouchChanged: widget.onMotionTouchChanged,
        aspect: _aspect,
        heightFraction: widget.heightFraction,
        controller: _controller,
        error: _error,
        hasSource:
            (widget.videoPath?.isNotEmpty ?? false) ||
            (widget.contentUri?.isNotEmpty ?? false),
        overlayEditor: widget.overlayEditor,
        overlayInteractive: widget.overlayInteractive,
        overlayEditMode: widget.overlayEditMode,
        overlayTarget: _isOverlayTarget,
        canvasTakesGestures: _canvasTakesGestures,
        motionKeyframes: widget.motionKeyframes,
        motionAnimation: _wave,
        effects: widget.effects,
        effectIntensity: widget.effectIntensity,
        onToggleControls: _controls.toggle,
        onScaleStart: _canvasTakesGestures ? null : _onScaleStart,
        onScaleUpdate: _onScaleUpdate,
        onOpenFull: widget.onOpenFull,
        onOverlayEdit: widget.onOverlayEdit,
        onOverlayLayerMenu: widget.onOverlayLayerMenu,
        textOverlayBuilder: (double w, double h) => PreviewTextOverlay(
          width: w,
          height: h,
          style: widget.style,
          text: _displayText,
          visibleChars: _typewriter.visibleChars,
          intro: _intro,
          wave: _wave,
        ),
        controls: ready
            ? PreviewControls(
                visible: _controls.visible,
                controller: player,
                isPlaying: player.value.isPlaying,
                position: player.value.position,
                duration: player.value.duration,
                playedColor: p.gold,
                onTogglePlay: _togglePlay,
                onRestart: () {
                  player.seekTo(Duration.zero);
                  player.play();
                  _controls.restart();
                },
                onEditSubtitles: widget.onEditSubtitles,
                onOpenFull: widget.onOpenFull,
              )
            : null,
        layoutTarget: widget.layoutTarget,
        onTargetChanged: widget.onLayoutTarget,
        onReset: _resetLayout,
      ),
    );
  }
}
