import 'dart:math' as math;
import 'dart:ui' show Offset;

import 'package:flutter/gestures.dart'
    show ScaleStartDetails, ScaleUpdateDetails;
import 'package:material_ui/material_ui.dart' show Offset;

import 'package:nara_tts/features/image_editor/controllers/image_editor_controller.dart';
import 'package:nara_tts/features/image_editor/models/overlay_item.dart';
import 'package:nara_tts/features/recap/models/recap_catalog.dart';

/// Layout values the live preview reads from the controller.
///
/// Negative positions mean "not placed yet"; the preview then falls back to
/// the alignment presets.
class PreviewLayoutValues {
  const PreviewLayoutValues({
    this.titleX = -1,
    this.titleY = -1,
    this.titleScale = 1,
    this.watermarkX = -1,
    this.watermarkY = -1,
    this.watermarkScale = 1,
    this.subtitleX = -1,
    this.subtitleY = -1,
    this.subtitleScale = 1,
    this.subtitlePosition = 'bottom',
    this.subtitleAlign = 'center',
    this.overlayCenterX = 0.5,
    this.overlayCenterY = 0.5,
  });

  final double titleX;
  final double titleY;
  final double titleScale;
  final double watermarkX;
  final double watermarkY;
  final double watermarkScale;
  final double subtitleX;
  final double subtitleY;
  final double subtitleScale;
  final String subtitlePosition;
  final String subtitleAlign;
  final double overlayCenterX;
  final double overlayCenterY;
}

/// Normalised element position and scale a drag/pinch starts from.
class PreviewElementBase {
  const PreviewElementBase({
    required this.x,
    required this.y,
    required this.scale,
    this.overlayWidth = 0.2,
    this.overlayHeight = 0.2,
  });

  final double x;
  final double y;
  final double scale;
  final double overlayWidth;
  final double overlayHeight;
}

/// Pointer update relative to the gesture start.
class PreviewGestureUpdate {
  const PreviewGestureUpdate({
    required this.focalDelta,
    required this.scale,
    this.rotationRadians = 0,
    this.pointerCount = 1,
  });

  final Offset focalDelta;
  final double scale;
  final double rotationRadians;
  final int pointerCount;
}

/// Result of a gesture in normalised coordinates.
///
/// [scale] is null when a single pointer moved the element, which keeps the
/// current size. [overlayWidth]/[overlayHeight] are only set for overlays.
class PreviewGestureResult {
  const PreviewGestureResult({
    required this.x,
    required this.y,
    this.scale,
    this.overlayWidth,
    this.overlayHeight,
    this.rotationDegrees = 0,
  });

  final double x;
  final double y;
  final double? scale;
  final double? overlayWidth;
  final double? overlayHeight;
  final double rotationDegrees;

  bool get isOverlay => overlayWidth != null && overlayHeight != null;
}

double previewElementX(String element, PreviewLayoutValues values) {
  if (element == 'logo' || element == 'template') {
    return values.overlayCenterX;
  }
  if (element == 'title') return values.titleX >= 0 ? values.titleX : 0.5;
  if (element == 'watermark') {
    return values.watermarkX >= 0 ? values.watermarkX : 0.88;
  }
  if (values.subtitleX >= 0) return values.subtitleX;
  return switch (values.subtitleAlign) {
    'left' => 0.2,
    'right' => 0.8,
    _ => 0.5,
  };
}

double previewElementY(String element, PreviewLayoutValues values) {
  if (element == 'logo' || element == 'template') {
    return values.overlayCenterY;
  }
  if (element == 'title') return values.titleY >= 0 ? values.titleY : 0.1;
  if (element == 'watermark') {
    return values.watermarkY >= 0 ? values.watermarkY : 0.07;
  }
  if (values.subtitleY >= 0) return values.subtitleY;
  return switch (values.subtitlePosition) {
    'top' => 0.14,
    'middle' => 0.5,
    _ => 0.88,
  };
}

double previewElementScale(String element, PreviewLayoutValues values) {
  if (element == 'logo' || element == 'template') return 1;
  if (element == 'title') return values.titleScale;
  if (element == 'watermark') return values.watermarkScale;
  return values.subtitleScale;
}

/// Maps a drag/pinch to the selected element.
PreviewGestureResult resolveElementGesture({
  required PreviewElementBase base,
  required PreviewGestureUpdate update,
  required double width,
  required double height,
  required bool overlayTarget,
}) {
  final double x = (base.x + update.focalDelta.dx / width).clamp(0.0, 1.0);
  final double y = (base.y + update.focalDelta.dy / height).clamp(0.0, 1.0);
  if (overlayTarget) {
    return PreviewGestureResult(
      x: x,
      y: y,
      overlayWidth: (base.overlayWidth * update.scale).clamp(0.05, 1.0),
      overlayHeight: (base.overlayHeight * update.scale).clamp(0.03, 1.0),
    );
  }
  final double scale = (base.scale * update.scale).clamp(0.5, 3.0);
  return PreviewGestureResult(
    x: x,
    y: y,
    scale: update.pointerCount >= 2 ? scale : null,
  );
}

/// Maps the same gesture to the whole-frame motion transform.
PreviewGestureResult resolveMotionGesture({
  required PreviewGestureUpdate update,
  required double width,
  required double height,
}) {
  return PreviewGestureResult(
    x: update.focalDelta.dx / width,
    y: update.focalDelta.dy / height,
    scale: update.scale,
    rotationDegrees: update.rotationRadians * 180 / math.pi,
  );
}

/// Interpolates the motion keyframes at [t] seconds.
MotionKeyframe motionFrameAt(List<MotionKeyframe> frames, double t) {
  if (frames.length < 2) {
    return const MotionKeyframe(time: 0, scale: 1, dx: 0, dy: 0, rotation: 0);
  }
  final List<MotionKeyframe> sorted = List<MotionKeyframe>.of(frames)
    ..sort((MotionKeyframe a, MotionKeyframe b) => a.time.compareTo(b.time));
  if (t <= sorted.first.time) return sorted.first;
  if (t >= sorted.last.time) return sorted.last;
  for (var index = 0; index < sorted.length - 1; index++) {
    final MotionKeyframe a = sorted[index];
    final MotionKeyframe b = sorted[index + 1];
    if (t >= a.time && t <= b.time) {
      final double span = (b.time - a.time).abs() < 1e-6
          ? 1e-6
          : b.time - a.time;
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

/// Picks the overlay the current layout target should move.
void selectPreviewOverlay(ImageEditorController? editor, String target) {
  if (editor == null) return;
  final bool wantText = target == 'template';
  bool matches(OverlayItem item) => wantText
      ? (item.kind == OverlayKind.textBox || item.introMs > 0)
      : (item.kind != OverlayKind.textBox && item.introMs == 0);
  final OverlayItem? current = editor.selected;
  if (current != null && matches(current)) return;
  final List<OverlayItem> candidates = editor.overlays
      .where(matches)
      .toList(growable: false);
  editor.select(candidates.isEmpty ? null : candidates.last.id);
}

/// Remembers the gesture start so every pointer update can be resolved as a
/// pure delta.
class PreviewGestureTracker {
  Offset _focalStart = Offset.zero;
  PreviewElementBase _base = const PreviewElementBase(x: 0.5, y: 0.5, scale: 1);

  void start(
    ScaleStartDetails details, {
    required String target,
    required PreviewLayoutValues values,
    required OverlayItem? overlay,
    required bool overlayTarget,
    ImageEditorController? editor,
  }) {
    if (overlayTarget) selectPreviewOverlay(editor, target);
    _focalStart = details.focalPoint;
    _base = PreviewElementBase(
      x: previewElementX(target, values),
      y: previewElementY(target, values),
      scale: previewElementScale(target, values),
      overlayWidth: overlay?.w ?? 0.2,
      overlayHeight: overlay?.h ?? 0.2,
    );
  }

  PreviewGestureUpdate update(ScaleUpdateDetails details) {
    return PreviewGestureUpdate(
      focalDelta: details.focalPoint - _focalStart,
      scale: details.scale,
      rotationRadians: details.rotation,
      pointerCount: details.pointerCount,
    );
  }

  PreviewElementBase get base => _base;
}
