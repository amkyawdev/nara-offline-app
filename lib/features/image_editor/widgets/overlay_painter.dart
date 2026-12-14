/// Paints the overlay set. The export draws the same shapes with Android
/// Canvas, so every measurement here is a fraction of the frame.
library;

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'package:nara_tts/features/image_editor/models/overlay_item.dart';

class OverlayPainter extends CustomPainter {
  OverlayPainter({
    required this.items,
    required this.images,
    this.selectedId,
    this.safeArea = false,
    this.showHandles = true,
    this.positionMs = -1,
    this.fontFamily = 'NotoSansMyanmar',
  });

  final List<OverlayItem> items;
  final Map<String, ui.Image> images;
  final String? selectedId;
  final bool safeArea;
  final bool showHandles;

  /// Playhead in the source video; intro cards hide after their window.
  /// A negative value shows every item (editor preview).
  final int positionMs;
  final String fontFamily;

  /// The item frame in canvas pixels (rotated items still report the axis box).
  static Rect rectOf(OverlayItem item, Size size) => Rect.fromLTWH(
        item.x * size.width,
        item.y * size.height,
        item.w * size.width,
        item.h * size.height,
      );

  static Offset rotatePoint(Offset point, Offset center, double degrees) {
    final double radians = degrees * math.pi / 180;
    final double cos = math.cos(radians);
    final double sin = math.sin(radians);
    final double dx = point.dx - center.dx;
    final double dy = point.dy - center.dy;
    return Offset(
      center.dx + dx * cos - dy * sin,
      center.dy + dx * sin + dy * cos,
    );
  }

  static Path maskPath(OverlayItem item, Rect rect) {
    switch (item.mask) {
      case OverlayMask.circle:
        return Path()..addOval(rect);
      case OverlayMask.heart:
        return heartPath(rect);
      case OverlayMask.rounded:
        return Path()
          ..addRRect(RRect.fromRectAndRadius(
            rect,
            Radius.circular(item.corner * rect.shortestSide),
          ));
      case OverlayMask.square:
        return Path()..addRect(rect);
      case OverlayMask.hexagon:
        final Path path = Path();
        final double cx = rect.center.dx;
        final double cy = rect.center.dy;
        final double rx = rect.width / 2;
        final double ry = rect.height / 2;
        for (int i = 0; i < 6; i++) {
          final double angle = -math.pi / 2 + i * math.pi / 3;
          final double x = cx + rx * math.cos(angle);
          final double y = cy + ry * math.sin(angle);
          if (i == 0) {
            path.moveTo(x, y);
          } else {
            path.lineTo(x, y);
          }
        }
        path.close();
        return path;
    }
  }

  static Path heartPath(Rect r) {
    final double w = r.width;
    final double h = r.height;
    final Path path = Path()
      ..moveTo(r.center.dx, r.bottom)
      ..cubicTo(
        r.left - w * 0.12,
        r.top + h * 0.38,
        r.left + w * 0.22,
        r.top - h * 0.18,
        r.center.dx,
        r.top + h * 0.28,
      )
      ..cubicTo(
        r.right - w * 0.22,
        r.top - h * 0.18,
        r.right + w * 0.12,
        r.top + h * 0.38,
        r.center.dx,
        r.bottom,
      )
      ..close();
    return path;
  }

  static Path boxPath(OverlayItem item, Rect rect) {
    if (item.template == OverlayTemplate.pill) {
      return Path()
        ..addRRect(RRect.fromRectAndRadius(
          rect,
          Radius.circular(rect.shortestSide / 2),
        ));
    }
    return Path()
      ..addRRect(RRect.fromRectAndRadius(
        rect,
        Radius.circular(item.corner * rect.shortestSide),
      ));
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    if (safeArea) _paintSafeArea(canvas, size);
    for (final OverlayItem item in items) {
      if (item.introMs > 0 && positionMs >= item.introMs) continue;
      _paintItem(canvas, size, item);
    }
    final OverlayItem? selected = _selected();
    if (showHandles && selected != null) {
      _paintSelection(canvas, size, selected);
    }
  }

  OverlayItem? _selected() {
    for (final OverlayItem item in items) {
      if (item.id == selectedId) return item;
    }
    return null;
  }

  void _paintSafeArea(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final Rect safe = Rect.fromLTWH(
      size.width * 0.08,
      size.height * 0.08,
      size.width * 0.84,
      size.height * 0.84,
    );
    canvas.drawRect(safe, paint);
  }

  void _paintItem(Canvas canvas, Size size, OverlayItem item) {
    final Rect rect = rectOf(item, size);
    if (rect.width <= 0 || rect.height <= 0) return;
    canvas.save();
    final Offset center = rect.center;
    canvas.translate(center.dx, center.dy);
    canvas.rotate(item.rotation * math.pi / 180);
    canvas.translate(-center.dx, -center.dy);

    final bool translucent = item.opacity < 0.999;
    if (translucent) {
      canvas.saveLayer(
        rect.inflate(size.width * 0.05),
        Paint()..color = Colors.black.withValues(alpha: item.opacity),
      );
    }

    if (item.kind == OverlayKind.textBox) {
      _paintTextBox(canvas, size, item, rect);
    } else {
      _paintImage(canvas, size, item, rect);
    }
    if (translucent) canvas.restore();
    canvas.restore();
  }

  void _shadow(Canvas canvas, Size size, Path path, OverlayItem item) {
    final double blur = item.shadowBlur * size.width;
    if (blur <= 0 || item.shadowOpacity <= 0) return;
    final Paint paint = Paint()
      ..color = Color(item.shadowColor).withValues(alpha: item.shadowOpacity)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur);
    canvas.drawPath(
      path.shift(Offset(
        item.shadowDx * size.width,
        item.shadowDy * size.height,
      )),
      paint,
    );
  }

  void _paintTextBox(Canvas canvas, Size size, OverlayItem item, Rect rect) {
    final Path path = boxPath(item, rect);
    _shadow(canvas, size, path, item);

    final bool outline = item.template == OverlayTemplate.outline;
    final bool neon = item.template == OverlayTemplate.neon;
    final Paint fill = Paint()..style = PaintingStyle.fill;
    if (outline) {
      // Outline cards keep the video visible inside the frame.
    } else if (item.template == OverlayTemplate.gradient) {
      fill.shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: <Color>[
          Color(item.gradientStart),
          Color(item.gradientEnd),
        ],
      ).createShader(rect);
    } else if (item.template == OverlayTemplate.glass) {
      fill.shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: <Color>[
          Colors.white.withValues(alpha: 0.42),
          Colors.white.withValues(alpha: 0.10),
        ],
      ).createShader(rect);
    } else {
      fill.color = Color(item.fillColor);
    }
    if (!outline) canvas.drawPath(path, fill);

    if (neon) {
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = size.width * 0.014
          ..color = Color(item.borderColor).withValues(alpha: 0.85)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, size.width * 0.012),
      );
    }
    final double border =
        (outline || neon) ? math.max(item.borderWidth, 0.007) : item.borderWidth;
    if (border > 0) {
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = border * size.width
          ..color = Color(item.borderColor),
      );
    }
  }

  void _paintImage(Canvas canvas, Size size, OverlayItem item, Rect rect) {
    final ui.Image? image = images[item.path];
    final Path path = maskPath(item, rect);
    _shadow(canvas, size, path, item);
    if (image == null) {
      canvas.drawPath(
        path,
        Paint()..color = Colors.black.withValues(alpha: 0.25),
      );
      return;
    }
    canvas.save();
    canvas.clipPath(path);

    final double imageAspect = image.width / image.height;
    final double boxAspect = rect.width / rect.height;
    final bool cover = item.fit == 'cover';
    final bool useWidth = cover ? boxAspect > imageAspect : boxAspect < imageAspect;
    double srcW = image.width.toDouble();
    double srcH = image.height.toDouble();
    if (useWidth) {
      srcH = srcW / boxAspect;
    } else {
      srcW = srcH * boxAspect;
    }
    srcW /= item.zoom <= 0 ? 1 : item.zoom;
    srcH /= item.zoom <= 0 ? 1 : item.zoom;
    srcW = math.min(srcW, image.width.toDouble());
    srcH = math.min(srcH, image.height.toDouble());
    final Rect src = Rect.fromCenter(
      center: Offset(image.width / 2, image.height / 2),
      width: srcW,
      height: srcH,
    );

    if (item.flipH || item.flipV) {
      canvas.translate(rect.center.dx, rect.center.dy);
      canvas.scale(item.flipH ? -1 : 1, item.flipV ? -1 : 1);
      canvas.translate(-rect.center.dx, -rect.center.dy);
    }
    canvas.drawImageRect(
      image,
      src,
      rect,
      Paint()..filterQuality = FilterQuality.medium,
    );
    canvas.restore();

    if (item.borderWidth > 0) {
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = item.borderWidth * size.width
          ..color = Color(item.borderColor),
      );
    }
  }

  void _paintSelection(Canvas canvas, Size size, OverlayItem item) {
    final Rect rect = rectOf(item, size);
    final Paint outline = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = const Color(0xFF00BFA5);
    canvas.save();
    canvas.translate(rect.center.dx, rect.center.dy);
    canvas.rotate(item.rotation * math.pi / 180);
    canvas.translate(-rect.center.dx, -rect.center.dy);
    canvas.drawRect(rect.inflate(2), outline);
    final Paint handle = Paint()..color = const Color(0xFF00BFA5);
    for (final Offset corner in <Offset>[
      rect.topLeft,
      rect.topRight,
      rect.bottomLeft,
      rect.bottomRight,
    ]) {
      canvas.drawCircle(corner, 9, handle);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant OverlayPainter old) =>
      old.items != items ||
      old.images.length != images.length ||
      old.selectedId != selectedId ||
      old.safeArea != safeArea ||
      old.showHandles != showHandles ||
      old.positionMs != positionMs;
}
