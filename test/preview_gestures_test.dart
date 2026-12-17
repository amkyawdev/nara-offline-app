import 'package:flutter_test/flutter_test.dart';

import 'package:nara_tts/features/recap/models/recap_catalog.dart';
import 'package:nara_tts/features/recap/pages/preview_gestures.dart';

void main() {
  group('element positions', () {
    const PreviewLayoutValues values = PreviewLayoutValues();

    test('falls back to the alignment presets', () {
      expect(previewElementX('title', values), 0.5);
      expect(previewElementY('title', values), 0.1);
      expect(previewElementX('watermark', values), 0.88);
      expect(previewElementY('watermark', values), 0.07);
      expect(previewElementX('subtitle', values), 0.5);
      expect(previewElementY('subtitle', values), 0.88);
      expect(previewElementScale('subtitle', values), 1);
    });

    test('honours explicit positions and alignment', () {
      const PreviewLayoutValues placed = PreviewLayoutValues(
        subtitleX: 0.3,
        subtitleY: 0.4,
        subtitleScale: 1.6,
        subtitleAlign: 'left',
        subtitlePosition: 'top',
      );
      expect(previewElementX('subtitle', placed), 0.3);
      expect(previewElementY('subtitle', placed), 0.4);
      expect(previewElementScale('subtitle', placed), 1.6);

      const PreviewLayoutValues left = PreviewLayoutValues(
        subtitleAlign: 'left',
        subtitlePosition: 'top',
      );
      expect(previewElementX('subtitle', left), 0.2);
      expect(previewElementY('subtitle', left), 0.14);
    });
  });

  group('resolveElementGesture', () {
    const PreviewElementBase base = PreviewElementBase(
      x: 0.5,
      y: 0.5,
      scale: 1,
    );

    test('moves and clamps to the frame', () {
      final PreviewGestureResult moved = resolveElementGesture(
        base: base,
        update: const PreviewGestureUpdate(
          focalDelta: Offset(100, 50),
          scale: 1,
        ),
        width: 400,
        height: 200,
        overlayTarget: false,
      );
      expect(moved.x, closeTo(0.75, 1e-9));
      expect(moved.y, closeTo(0.75, 1e-9));
      expect(moved.scale, isNull);

      final PreviewGestureResult clamped = resolveElementGesture(
        base: base,
        update: const PreviewGestureUpdate(
          focalDelta: Offset(-1000, 1000),
          scale: 1,
        ),
        width: 400,
        height: 200,
        overlayTarget: false,
      );
      expect(clamped.x, 0.0);
      expect(clamped.y, 1.0);
    });

    test('scales only with two pointers', () {
      final PreviewGestureResult two = resolveElementGesture(
        base: base,
        update: const PreviewGestureUpdate(
          focalDelta: Offset.zero,
          scale: 1.5,
          pointerCount: 2,
        ),
        width: 400,
        height: 200,
        overlayTarget: false,
      );
      expect(two.scale, closeTo(1.5, 1e-9));

      final PreviewGestureResult one = resolveElementGesture(
        base: base,
        update: const PreviewGestureUpdate(focalDelta: Offset.zero, scale: 1.5),
        width: 400,
        height: 200,
        overlayTarget: false,
      );
      expect(one.scale, isNull);
    });

    test('scales overlays inside the allowed range', () {
      const PreviewElementBase overlay = PreviewElementBase(
        x: 0.5,
        y: 0.5,
        scale: 1,
        overlayWidth: 0.4,
        overlayHeight: 0.4,
      );
      final PreviewGestureResult result = resolveElementGesture(
        base: overlay,
        update: const PreviewGestureUpdate(focalDelta: Offset.zero, scale: 3),
        width: 400,
        height: 200,
        overlayTarget: true,
      );
      expect(result.isOverlay, isTrue);
      expect(result.overlayWidth, 1.0);
      expect(result.overlayHeight, 1.0);
      expect(result.scale, isNull);
    });
  });

  test('motion gestures convert radians to degrees', () {
    final PreviewGestureResult result = resolveMotionGesture(
      update: const PreviewGestureUpdate(
        focalDelta: Offset(40, -20),
        scale: 1.25,
        rotationRadians: 0.5,
      ),
      width: 400,
      height: 200,
    );
    expect(result.x, closeTo(0.1, 1e-9));
    expect(result.y, closeTo(-0.1, 1e-9));
    expect(result.scale, 1.25);
    expect(
      result.rotationDegrees,
      closeTo(0.5 * 180 / 3.141592653589793, 1e-6),
    );
  });

  group('motionFrameAt', () {
    test('returns the neutral frame without keyframes', () {
      final MotionKeyframe frame = motionFrameAt(const <MotionKeyframe>[], 2);
      expect(frame.scale, 1);
      expect(frame.dx, 0);
      expect(frame.rotation, 0);
    });

    test('interpolates between keyframes', () {
      const List<MotionKeyframe> frames = <MotionKeyframe>[
        MotionKeyframe(time: 0, scale: 1, dx: 0, dy: 0, rotation: 0),
        MotionKeyframe(time: 2, scale: 2, dx: 0.4, dy: 0, rotation: 90),
      ];
      final MotionKeyframe middle = motionFrameAt(frames, 1);
      expect(middle.scale, closeTo(1.5, 1e-9));
      expect(middle.dx, closeTo(0.2, 1e-9));
      expect(middle.rotation, closeTo(45, 1e-9));
      expect(motionFrameAt(frames, -1).scale, 1);
      expect(motionFrameAt(frames, 5).scale, 2);
    });
  });
}
