import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import 'package:nara_tts/features/image_editor/controllers/image_editor_controller.dart';
import 'package:nara_tts/features/image_editor/models/overlay_item.dart';
import 'package:nara_tts/features/recap/models/recap_catalog.dart';

import 'preview_controls.dart';
import 'preview_stage.dart';

/// Everything the live preview surface needs to render one frame.
///
/// Keeping it in a value object lets the widget tree stay free of controller
/// lookups and keeps [RecapLivePreviewState] focused on lifecycle.
class PreviewView {
  const PreviewView({
    required this.headerTitle,
    required this.isPlaying,
    required this.onTogglePlay,
    required this.onEditSubtitles,
    required this.showEditSubtitles,
    required this.muted,
    required this.onToggleMute,
    required this.motionTouch,
    required this.onMotionTouchChanged,
    required this.aspect,
    required this.heightFraction,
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
    required this.onOverlayEdit,
    required this.onOverlayLayerMenu,
    required this.textOverlayBuilder,
    required this.controls,
    required this.layoutTarget,
    required this.onTargetChanged,
    required this.onReset,
  });

  final String? headerTitle;
  final bool isPlaying;
  final VoidCallback? onTogglePlay;
  final VoidCallback onEditSubtitles;
  final bool showEditSubtitles;
  final bool muted;
  final VoidCallback? onToggleMute;
  final bool motionTouch;
  final ValueChanged<bool>? onMotionTouchChanged;
  final double aspect;
  final double heightFraction;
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
  final ValueChanged<OverlayItem>? onOverlayEdit;
  final ValueChanged<OverlayItem>? onOverlayLayerMenu;
  final Widget Function(double width, double height) textOverlayBuilder;
  final Widget? controls;
  final String layoutTarget;
  final ValueChanged<String> onTargetChanged;
  final VoidCallback onReset;
}

/// Renders [PreviewView] with the header, video stage and layout bar.
class PreviewBody extends StatelessWidget {
  const PreviewBody({super.key, required this.view});

  final PreviewView view;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        PreviewHeader(
          title: view.headerTitle,
          isPlaying: view.isPlaying,
          onTogglePlay: view.onTogglePlay,
          onEditSubtitles: view.onEditSubtitles,
          showEditSubtitles: view.showEditSubtitles,
          muted: view.muted,
          onToggleMute: view.onToggleMute,
          motionTouch: view.motionTouch,
          onMotionTouchChanged: view.onMotionTouchChanged,
        ),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final double maxHeight =
                MediaQuery.sizeOf(context).height * view.heightFraction;
            double width = constraints.maxWidth;
            double height = width / view.aspect;
            if (height > maxHeight) {
              height = maxHeight;
              width = height * view.aspect;
            }
            return Center(
              child: SizedBox(
                width: width,
                height: height,
                child: PreviewStage(
                  controller: view.controller,
                  error: view.error,
                  hasSource: view.hasSource,
                  overlayEditor: view.overlayEditor,
                  overlayInteractive: view.overlayInteractive,
                  overlayEditMode: view.overlayEditMode,
                  overlayTarget: view.overlayTarget,
                  canvasTakesGestures: view.canvasTakesGestures,
                  motionKeyframes: view.motionKeyframes,
                  motionAnimation: view.motionAnimation,
                  effects: view.effects,
                  effectIntensity: view.effectIntensity,
                  onToggleControls: view.onToggleControls,
                  onScaleStart: view.onScaleStart,
                  onScaleUpdate: view.onScaleUpdate,
                  onOpenFull: view.onOpenFull,
                  onOverlayEdit: view.onOverlayEdit,
                  onOverlayLayerMenu: view.onOverlayLayerMenu,
                  textOverlayBuilder: view.textOverlayBuilder,
                  controls: view.controls,
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}
