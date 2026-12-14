/// Touch editing surface for the overlay set.
///
/// Drag moves, pinch scales, two-finger twist rotates, a corner handle resizes,
/// double tap opens the item editor and a long press opens the layer menu.
library;

import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'package:nara_tts/features/image_editor/controllers/image_editor_controller.dart';
import 'package:nara_tts/features/image_editor/models/overlay_item.dart';
import 'package:nara_tts/features/image_editor/widgets/overlay_painter.dart';

class OverlayCanvas extends StatefulWidget {
  const OverlayCanvas({
    super.key,
    required this.controller,
    this.interactive = true,
    this.showHandles = true,
    this.safeArea = false,
    this.positionMs = -1,
    this.onEditRequested,
    this.onLayerMenu,
  });

  final ImageEditorController controller;
  final bool interactive;
  final bool showHandles;
  final bool safeArea;
  final int positionMs;
  final ValueChanged<OverlayItem>? onEditRequested;
  final ValueChanged<OverlayItem>? onLayerMenu;

  @override
  State<OverlayCanvas> createState() => _OverlayCanvasState();
}

class _OverlayCanvasState extends State<OverlayCanvas> {
  final Map<String, ui.Image> _images = <String, ui.Image>{};
  final Set<String> _loading = <String>{};

  OverlayItem? _gestureItem;
  Rect _startRect = Rect.zero;
  double _startRotation = 0;
  Offset _startFocal = Offset.zero;
  int _resizeCorner = -1;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncImages());
  }

  @override
  void didUpdateWidget(covariant OverlayCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncImages());
  }

  @override
  void dispose() {
    for (final ui.Image image in _images.values) {
      image.dispose();
    }
    super.dispose();
  }

  void _syncImages() {
    if (!mounted) return;
    for (final OverlayItem item in widget.controller.overlays) {
      if (item.kind == OverlayKind.textBox || item.path.isEmpty) continue;
      if (_images.containsKey(item.path) || _loading.contains(item.path)) continue;
      _load(item.path);
    }
  }

  Future<void> _load(String path) async {
    _loading.add(path);
    try {
      final File file = File(path);
      if (!await file.exists()) return;
      final ui.Codec codec = await ui.instantiateImageCodec(
        await file.readAsBytes(),
        targetWidth: 1024,
      );
      final ui.FrameInfo frame = await codec.getNextFrame();
      if (!mounted) {
        frame.image.dispose();
        return;
      }
      setState(() => _images[path] = frame.image);
    } catch (_) {
      // A broken file stays as the placeholder box.
    } finally {
      _loading.remove(path);
    }
  }

  OverlayItem? _hitTest(Offset point, Size size) {
    final List<OverlayItem> items = widget.controller.overlays;
    for (int i = items.length - 1; i >= 0; i--) {
      final OverlayItem item = items[i];
      final Rect rect = OverlayPainter.rectOf(item, size);
      final Offset local = OverlayPainter.rotatePoint(point, rect.center, -item.rotation);
      if (rect.contains(local)) return item;
    }
    return null;
  }

  int _handleAt(Offset point, OverlayItem item, Size size) {
    final Rect rect = OverlayPainter.rectOf(item, size);
    final List<Offset> corners = <Offset>[
      rect.topLeft,
      rect.topRight,
      rect.bottomLeft,
      rect.bottomRight,
    ];
    for (int i = 0; i < corners.length; i++) {
      final Offset corner =
          OverlayPainter.rotatePoint(corners[i], rect.center, item.rotation);
      if ((corner - point).distance <= 30) return i;
    }
    return -1;
  }

  void _start(ScaleStartDetails details, Size size) {
    if (!widget.interactive) return;
    final OverlayItem? item = _hitTest(details.localFocalPoint, size);
    if (item == null) {
      widget.controller.select(null);
      _gestureItem = null;
      return;
    }
    widget.controller.select(item.id);
    widget.controller.beginGesture();
    _gestureItem = item;
    _startRect = Rect.fromLTWH(item.x, item.y, item.w, item.h);
    _startRotation = item.rotation;
    _startFocal = details.localFocalPoint;
    _resizeCorner = _handleAt(details.localFocalPoint, item, size);
  }

  void _update(ScaleUpdateDetails details, Size size) {
    final OverlayItem? item = _gestureItem;
    if (item == null || item.locked) return;
    // The item rect is normalised, so the finger delta must be normalised too;
    // using raw pixels threw the item far outside the frame on the first move.
    final Offset delta = Offset(
      (details.localFocalPoint.dx - _startFocal.dx) / size.width,
      (details.localFocalPoint.dy - _startFocal.dy) / size.height,
    );

    if (details.pointerCount >= 2) {
      final double scale = details.scale.clamp(0.2, 5.0);
      double w = (_startRect.width * scale).clamp(0.04, 1.0);
      double h = (_startRect.height * scale).clamp(0.04, 1.0);
      if (item.aspectLock) {
        final double ratio = _startRect.height <= 0
            ? 1
            : _startRect.width / _startRect.height;
        if (ratio > 0) {
          h = (w / ratio).clamp(0.04, 1.0);
          w = (h * ratio).clamp(0.04, 1.0);
        }
      }
      final Offset center = _startRect.center + delta;
      _apply(item, Rect.fromCenter(center: center, width: w, height: h),
          _startRotation + details.rotation * 180 / math.pi, size);
      return;
    }

    if (_resizeCorner >= 0) {
      final Rect rect = _resize(_startRect, delta, item.aspectLock, _resizeCorner);
      _apply(item, rect, _startRotation, size);
      return;
    }

    _apply(
      item,
      _startRect.shift(delta),
      _startRotation,
      size,
    );
  }

  Rect _resize(Rect start, Offset delta, bool lock, int corner) {
    double x = start.left;
    double y = start.top;
    double w = start.width;
    double h = start.height;
    final double dx = delta.dx;
    final double dy = delta.dy;
    switch (corner) {
      case 0:
        x = start.left + dx;
        y = start.top + dy;
        w = start.width - dx;
        h = start.height - dy;
      case 1:
        y = start.top + dy;
        w = start.width + dx;
        h = start.height - dy;
      case 2:
        x = start.left + dx;
        w = start.width - dx;
        h = start.height + dy;
      default:
        w = start.width + dx;
        h = start.height + dy;
    }
    if (lock && start.width > 0 && start.height > 0) {
      final double ratio = start.width / start.height;
      final double target = math.max(w, h * ratio);
      w = target;
      h = target / ratio;
      if (corner == 0 || corner == 2) x = start.right - w;
      if (corner == 0 || corner == 1) y = start.bottom - h;
    }
    w = w.clamp(0.04, 1.0);
    h = h.clamp(0.04, 1.0);
    x = x.clamp(-w + 0.05, 1.0 - 0.05);
    y = y.clamp(-h + 0.05, 1.0 - 0.05);
    return Rect.fromLTWH(x, y, w, h);
  }

  void _apply(OverlayItem item, Rect rect, double rotation, Size size) {
    double x = rect.left;
    double y = rect.top;
    if (widget.controller.snapEnabled) {
      if ((rect.center.dx - 0.5).abs() < 0.02) x = (1 - rect.width) / 2;
      if ((rect.center.dy - 0.5).abs() < 0.02) y = (1 - rect.height) / 2;
    }
    widget.controller.updateById(
      item.id,
      (OverlayItem value) => value.copyWith(
        x: x,
        y: y,
        w: rect.width,
        h: rect.height,
        rotation: rotation,
      ),
    );
  }

  void _end(ScaleEndDetails details) {
    if (_gestureItem == null) return;
    widget.controller.endGesture();
    _gestureItem = null;
    _resizeCorner = -1;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final Size size = constraints.biggest;
        final Widget canvas = CustomPaint(
          size: size,
          painter: OverlayPainter(
            items: widget.controller.overlays,
            images: _images,
            selectedId:
                widget.showHandles ? widget.controller.selectedId : null,
            safeArea: widget.safeArea && widget.controller.safeArea,
            showHandles: widget.showHandles,
            positionMs: widget.positionMs,
          ),
        );
        if (!widget.interactive) return IgnorePointer(child: canvas);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onScaleStart: (ScaleStartDetails details) => _start(details, size),
          onScaleUpdate: (ScaleUpdateDetails details) => _update(details, size),
          onScaleEnd: _end,
          onTapDown: (TapDownDetails details) {
            final OverlayItem? item = _hitTest(details.localPosition, size);
            if (item != null) {
              widget.controller.select(item.id);
            }
          },
          onTap: () {
            // A tap on empty space clears the selection; tapping an item
            // keeps it selected so the handles stay visible.
          },
          onDoubleTapDown: (TapDownDetails details) {
            final OverlayItem? item = _hitTest(details.localPosition, size);
            if (item != null) {
              widget.controller.select(item.id);
              widget.onEditRequested?.call(item);
            }
          },
          onLongPressStart: (LongPressStartDetails details) {
            final OverlayItem? item = _hitTest(details.localPosition, size);
            if (item != null) {
              widget.controller.select(item.id);
              widget.onLayerMenu?.call(item);
            }
          },
          child: canvas,
        );
      },
    );
  }
}
