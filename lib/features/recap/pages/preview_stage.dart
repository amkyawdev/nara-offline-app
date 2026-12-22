import 'dart:math' as math;

import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import 'package:nara_tts/app/theme.dart';
import 'package:nara_tts/core/settings/app_settings.dart';
import 'package:nara_tts/core/settings/app_strings.dart';
import 'package:nara_tts/features/image_editor/controllers/image_editor_controller.dart';
import 'package:nara_tts/features/image_editor/models/overlay_item.dart';
import 'package:nara_tts/features/image_editor/widgets/overlay_canvas.dart';
import 'package:nara_tts/features/recap/models/recap_catalog.dart';
import 'package:nara_tts/app/pixel_ui.dart';

import 'preview_gestures.dart';

/// Video surface of the live preview with gestures and the text overlay.
class PreviewStage extends StatelessWidget {
  const PreviewStage({
    super.key,
    required this.controller,
    required this.error,
    required this.hasSource,
    required this.overlayEditor,
    required this.overlayInteractive,
    required this.overlayEditMode,
    required this.overlayTarget,
    required this.canvasTakesGestures,
    required this.motionKeyframes,
    required this.motionAnimation,
    required this.effects,
    required this.effectIntensity,
    required this.onToggleControls,
    required this.onScaleStart,
    required this.onScaleUpdate,
    required this.onOpenFull,
    required this.textOverlayBuilder,
    this.onOverlayEdit,
    this.onOverlayLayerMenu,
    this.controls,
  });

  final VideoPlayerController? controller;
  final String? error;
  final bool hasSource;
  final ImageEditorController? overlayEditor;
  final bool overlayInteractive;
  final bool overlayEditMode;
  final bool overlayTarget;
  final bool canvasTakesGestures;
  final List<MotionKeyframe> motionKeyframes;
  final Animation<double> motionAnimation;
  final List<String> effects;
  final double effectIntensity;
  final VoidCallback onToggleControls;
  final GestureScaleStartCallback? onScaleStart;
  final void Function(ScaleUpdateDetails details, double width, double height)
  onScaleUpdate;
  final VoidCallback onOpenFull;
  final Widget Function(double width, double height) textOverlayBuilder;
  final ValueChanged<OverlayItem>? onOverlayEdit;
  final ValueChanged<OverlayItem>? onOverlayLayerMenu;
  final Widget? controls;

  @override
  Widget build(BuildContext context) {
    final L10n l = context.l10n;
    final VideoPlayerController? c = controller;
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: ColoredBox(
        color: Colors.black,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            if (error != null)
              Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        error!,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontFamily: l.isMyanmar ? kMyanmarFont : null,
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextButton.icon(
                        onPressed: onOpenFull,
                        icon: const PixelIcon(Icons.open_in_new_rounded, size: 16),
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
              LayoutBuilder(
                builder: (BuildContext context, BoxConstraints box) => Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    _placeholder(l),
                    IgnorePointer(
                      child: textOverlayBuilder(box.maxWidth, box.maxHeight),
                    ),
                  ],
                ),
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
                        onTap: canvasTakesGestures ? null : onToggleControls,
                        onScaleStart: canvasTakesGestures ? null : onScaleStart,
                        onScaleUpdate: canvasTakesGestures
                            ? null
                            : (ScaleUpdateDetails details) =>
                                  onScaleUpdate(details, w, h),
                        child: Stack(
                          fit: StackFit.expand,
                          children: <Widget>[
                            AnimatedBuilder(
                              animation: motionAnimation,
                              builder: (BuildContext context, Widget? child) {
                                final MotionKeyframe frame = motionFrameAt(
                                  motionKeyframes,
                                  motionAnimation.value,
                                );
                                final Matrix4 matrix = Matrix4.identity()
                                  ..translateByDouble(
                                    frame.dx * w,
                                    frame.dy * h,
                                    0,
                                    1,
                                  )
                                  ..rotateZ(frame.rotation * math.pi / 180)
                                  ..scaleByDouble(
                                    frame.scale,
                                    frame.scale,
                                    1,
                                    1,
                                  );
                                return Transform(
                                  alignment: Alignment.center,
                                  transform: matrix,
                                  child: PreviewGrade(
                                    effects: effects,
                                    intensity: effectIntensity,
                                    child: child!,
                                  ),
                                );
                              },
                              child: VideoPlayer(c),
                            ),
                            // Same frame, same order as the export: images and
                            // templates under the burned subtitles.
                            if (overlayEditor != null)
                              AnimatedBuilder(
                                animation: overlayEditor!,
                                builder: (BuildContext context, Widget? _) =>
                                    OverlayCanvas(
                                      controller: overlayEditor!,
                                      interactive: canvasTakesGestures,
                                      showHandles: canvasTakesGestures,
                                      positionMs:
                                          (canvasTakesGestures ||
                                              overlayTarget ||
                                              overlayEditMode)
                                          ? -1
                                          : c.value.position.inMilliseconds,
                                      onEditRequested: onOverlayEdit,
                                      onLayerMenu: onOverlayLayerMenu,
                                    ),
                              ),
                            IgnorePointer(child: textOverlayBuilder(w, h)),
                            ?controls,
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

  Widget _placeholder(L10n l) {
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        if (hasSource)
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
                    fontFamily: l.isMyanmar ? kMyanmarFont : null,
                  ),
                ),
              ],
            ),
          ),
        if (overlayEditor != null)
          AnimatedBuilder(
            animation: overlayEditor!,
            builder: (BuildContext context, Widget? _) => OverlayCanvas(
              controller: overlayEditor!,
              interactive: overlayInteractive,
              showHandles: overlayInteractive,
              positionMs: -1,
            ),
          ),
      ],
    );
  }
}

/// Applies the selected colour-grade effect to the video frame.
class PreviewGrade extends StatelessWidget {
  const PreviewGrade({
    super.key,
    required this.effects,
    required this.intensity,
    required this.child,
  });

  final List<String> effects;
  final double intensity;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final List<double>? matrix = previewGradeMatrix(effects, intensity);
    if (matrix == null) return child;
    return ColorFiltered(colorFilter: ColorFilter.matrix(matrix), child: child);
  }
}

/// Colour matrix for the first selected grade effect, or null for none.
List<double>? previewGradeMatrix(List<String> effects, double intensity) {
  final Set<String> selected = effects.toSet();
  final double level = intensity.clamp(0.0, 1.0);
  if (selected.contains('film_look')) {
    return <double>[
      1.08,
      0.03,
      0.0,
      0.0,
      6 * level,
      0.02,
      1.02,
      0.0,
      0.0,
      3 * level,
      0.0,
      0.0,
      0.92,
      0.0,
      -4 * level,
      0.0,
      0.0,
      0.0,
      1.0,
      0.0,
    ];
  }
  if (selected.contains('cinematic_colours')) {
    return <double>[
      1.05,
      0.0,
      0.0,
      0.0,
      5 * level,
      0.0,
      1.0,
      0.0,
      0.0,
      2 * level,
      0.0,
      0.04,
      0.96,
      0.0,
      -5 * level,
      0.0,
      0.0,
      0.0,
      1.0,
      0.0,
    ];
  }
  if (selected.contains('grade_slider')) {
    final double c = 1.0 + 0.18 * level;
    final double t = 128 * (1 - c);
    return <double>[c, 0, 0, 0, t, 0, c, 0, 0, t, 0, 0, c, 0, t, 0, 0, 0, 1, 0];
  }
  if (selected.contains('day_dial')) {
    final double b = 1.0 + 0.12 * level;
    return <double>[b, 0, 0, 0, 0, 0, b, 0, 0, 0, 0, 0, b, 0, 0, 0, 0, 0, 1, 0];
  }
  return null;
}

/// Opens the first source that initialises and returns it ready to play.
Future<VideoPlayerController> openPreviewVideo({
  required String? path,
  required String? uri,
}) async {
  final List<VideoPlayerController> candidates = <VideoPlayerController>[];
  if (path != null && path.isNotEmpty) {
    candidates.add(VideoPlayerController.file(File(path)));
  }
  if (uri != null && uri.isNotEmpty) {
    final Uri parsed = Uri.parse(uri);
    // A file:// URI is already covered by the local file controller.
    if (candidates.isEmpty || parsed.scheme != 'file') {
      candidates.add(VideoPlayerController.contentUri(parsed));
    }
  }
  Object? last;
  for (final VideoPlayerController next in candidates) {
    try {
      await next.initialize();
      next.setLooping(true);
      return next;
    } on Object catch (exception) {
      last = exception;
      next.dispose();
    }
  }
  throw last ?? StateError('video error');
}

/// Output aspect ratio with the same fallback order the editor uses.
double previewAspectRatio({
  required int outputWidth,
  required int outputHeight,
  required int sourceWidth,
  required int sourceHeight,
  VideoPlayerController? controller,
}) {
  if (outputWidth > 0 && outputHeight > 0) {
    return outputWidth / outputHeight;
  }
  if (controller != null &&
      controller.value.isInitialized &&
      controller.value.aspectRatio > 0) {
    return controller.value.aspectRatio;
  }
  if (sourceWidth > 0 && sourceHeight > 0) {
    return sourceWidth / sourceHeight;
  }
  return 16 / 9;
}
