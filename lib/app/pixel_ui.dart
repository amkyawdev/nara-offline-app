/// 8-bit / retro pixel UI primitives.
///
/// The whole app draws icons through [PixelIcon]: the Material glyph is
/// rasterised once at a small grid, cached, and upscaled with nearest-neighbour
/// sampling so every icon reads as pixel art without hand-drawing 200 sprites.
library;

import 'dart:ui' as ui;

import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

/// Chunky corner radius used by pixel surfaces.
const double kPixelRadius = 4;

/// Thickness of the pixel frame drawn around buttons, cards and inputs.
const double kPixelBorder = 2;

/// Hard, blur-free drop shadow used by pixel surfaces.
List<BoxShadow> pixelShadow(Color ink, {double depth = 3, double opacity = 1}) {
  return <BoxShadow>[
    BoxShadow(
      color: ink.withValues(alpha: opacity),
      offset: Offset(depth, depth),
      blurRadius: 0,
    ),
  ];
}

/// A square pixel frame.
RoundedRectangleBorder pixelShape({
  Color? border,
  double radius = kPixelRadius,
  double width = kPixelBorder,
}) {
  return RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(radius),
    side: BorderSide(color: border ?? Colors.transparent, width: width),
  );
}

/// Renders a Material icon as pixel art.
///
/// The glyph is painted at [grid] logical pixels and then displayed at [size]
/// with [FilterQuality.none], so the result is crisp blocks rather than a
/// smooth vector. Results are cached by glyph, colour and grid.
class PixelIcon extends StatefulWidget {
  const PixelIcon(
    this.icon, {
    super.key,
    this.size = 24,
    this.color,
    this.grid,
    this.semanticLabel,
  });

  final IconData icon;
  final double size;
  final Color? color;

  /// Rasterisation grid. Defaults to ~62% of [size] (a 1.6x upscale).
  final int? grid;
  final String? semanticLabel;

  @override
  State<PixelIcon> createState() => _PixelIconState();
}

class _PixelIconState extends State<PixelIcon> {
  static final Map<String, ui.Image> _cache = <String, ui.Image>{};

  ui.Image? _image;
  Color? _resolvedColor;
  int _token = 0;

  int get _grid =>
      widget.grid ?? (widget.size * 0.85).round().clamp(12, 32);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final Color color =
        widget.color ??
        IconTheme.of(context).color ??
        Theme.of(context).colorScheme.onSurface;
    if (color != _resolvedColor) {
      _resolvedColor = color;
      _load(color);
    }
  }

  @override
  void didUpdateWidget(covariant PixelIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.icon != widget.icon ||
        oldWidget.grid != widget.grid ||
        oldWidget.color != widget.color) {
      final Color color = widget.color ?? _resolvedColor ?? Colors.white;
      _resolvedColor = color;
      _load(color);
    }
  }

  Future<void> _load(Color color) async {
    final int token = ++_token;
    final String key =
        '${widget.icon.codePoint}|${widget.icon.fontFamily}|'
        '${color.toARGB32()}|$_grid';
    final ui.Image? cached = _cache[key];
    if (cached != null) {
      if (mounted) setState(() => _image = cached);
      return;
    }
    final ui.Image image = await _rasterise(widget.icon, color, _grid);
    _cache[key] = image;
    if (!mounted || token != _token) return;
    setState(() => _image = image);
  }

  static Future<ui.Image> _rasterise(
    IconData icon,
    Color color,
    int grid,
  ) async {
    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(recorder);
    final TextPainter painter = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontSize: grid.toDouble(),
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          color: color,
          height: 1,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(
      canvas,
      Offset((grid - painter.width) / 2, (grid - painter.height) / 2),
    );
    final ui.Picture picture = recorder.endRecording();
    return picture.toImage(grid, grid);
  }

  @override
  Widget build(BuildContext context) {
    final Color color =
        _resolvedColor ??
        widget.color ??
        Theme.of(context).colorScheme.onSurface;
    final Widget glyph = _image == null
        // First frame only: draw the vector glyph so the button never blanks.
        ? Icon(widget.icon, size: widget.size, color: color)
        : RawImage(
            image: _image,
            width: widget.size,
            height: widget.size,
            fit: BoxFit.fill,
            filterQuality: FilterQuality.none,
          );
    return Semantics(
      label: widget.semanticLabel,
      child: SizedBox(width: widget.size, height: widget.size, child: glyph),
    );
  }
}

/// 16x16 retro pixel line icon drawn from inline SVG.
///
/// These are the nav / button glyphs: thin, crisp strokes on a 16-pixel grid,
/// the style used by the studio dock and the app navigation bar.
class PixelSvgIcon extends StatelessWidget {
  const PixelSvgIcon(this.name, {super.key, this.size = 22, this.color});

  final String name;
  final double size;
  final Color? color;

  static const Map<String, String> _paths = <String, String>{
    'wave': '<path d="M2 8h1M5 5v6M8 3v10M11 5v6M14 8h1"/>',
    'film':
        '<rect x="2" y="3" width="12" height="10"/>'
        '<path d="M5 3v10M11 3v10M2 6h3M2 10h3M11 6h3M11 10h3"/>',
    'text': '<path d="M2 3h12M8 3v10"/>',
    'smile':
        '<circle cx="8" cy="8" r="6"/>'
        '<path d="M5.5 9.5c.8 1.2 1.8 1.8 2.5 1.8s1.7-.6 2.5-1.8"/>'
        '<path d="M6 6h.01M10 6h.01"/>',
    'pen': '<path d="M3 13l1-3 7-7 2 2-7 7z"/><path d="M10 4l2 2"/>',
    'music':
        '<path d="M6 12V4l7-1v8"/>'
        '<circle cx="4.5" cy="12" r="1.5"/><circle cx="11.5" cy="11" r="1.5"/>',
    'frame': '<path d="M2 5V2h3M11 2h3v3M14 11v3h-3M5 14H2v-3"/>',
    'gear':
        '<circle cx="8" cy="8" r="2"/>'
        '<path d="M8 1.5v2M8 12.5v2M1.5 8h2M12.5 8h2M3.4 3.4l1.4 1.4'
        'M11.2 11.2l1.4 1.4M12.6 3.4l-1.4 1.4M4.8 11.2l-1.4 1.4"/>',
    'info': '<circle cx="8" cy="8" r="6"/><path d="M8 7v4M8 5h.01"/>',
  };

  @override
  Widget build(BuildContext context) {
    final Color tint =
        color ??
        IconTheme.of(context).color ??
        Theme.of(context).colorScheme.onSurface;
    final String hex =
        '#${tint.toARGB32().toRadixString(16).padLeft(8, '0').substring(2)}';
    final String body = _paths[name] ?? _paths['frame']!;
    return SvgPicture.string(
      '<svg xmlns="http://www.w3.org/2000/svg" width="$size" height="$size" '
      'viewBox="0 0 16 16" fill="none" stroke="$hex" stroke-width="1.4" '
      'stroke-linecap="square" stroke-linejoin="miter" '
      'shape-rendering="crispEdges">$body</svg>',
      width: size,
      height: size,
    );
  }
}
