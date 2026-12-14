/// One overlay drawn on the recap frame.
///
/// The live preview and the native export both read this model, so an item
/// never moves between preview and render: positions are normalised to the
/// frame (0..1), sizes are fractions of the frame and rotation is in degrees.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';

enum OverlayKind { textBox, image, logo }

enum OverlayTemplate { rounded, square, pill, gradient, glass, outline, neon }

enum OverlayMask { circle, heart, rounded, square, hexagon }

/// The five text-cover designs from the spec.
extension OverlayTemplateInfo on OverlayTemplate {
  String get id => name;

  String get label {
    switch (this) {
      case OverlayTemplate.rounded:
        return 'Rounded';
      case OverlayTemplate.square:
        return 'Square';
      case OverlayTemplate.pill:
        return 'Pill';
      case OverlayTemplate.gradient:
        return 'Gradient';
      case OverlayTemplate.glass:
        return 'Glass';
      case OverlayTemplate.outline:
        return 'Outline';
      case OverlayTemplate.neon:
        return 'Neon';
    }
  }

  static OverlayTemplate parse(String? value) {
    for (final OverlayTemplate template in OverlayTemplate.values) {
      if (template.name == value) return template;
    }
    return OverlayTemplate.rounded;
  }
}

extension OverlayMaskInfo on OverlayMask {
  String get label {
    switch (this) {
      case OverlayMask.circle:
        return 'Circle';
      case OverlayMask.heart:
        return 'Heart';
      case OverlayMask.rounded:
        return 'Rounded';
      case OverlayMask.square:
        return 'Square';
      case OverlayMask.hexagon:
        return 'Hexagon';
    }
  }

  static OverlayMask parse(String? value) {
    for (final OverlayMask mask in OverlayMask.values) {
      if (mask.name == value) return mask;
    }
    return OverlayMask.rounded;
  }
}

@immutable
class OverlayItem {
  const OverlayItem({
    required this.id,
    required this.kind,
    this.path = '',
    this.text = '',
    this.template = OverlayTemplate.rounded,
    this.mask = OverlayMask.rounded,
    this.x = 0.30,
    this.y = 0.40,
    this.w = 0.40,
    this.h = 0.16,
    this.rotation = 0,
    this.opacity = 1,
    this.corner = 0.18,
    this.fillColor = 0xF21B1B1B,
    this.borderColor = 0xFFFFFFFF,
    this.borderWidth = 0,
    this.shadowColor = 0xFF000000,
    this.shadowBlur = 0,
    this.shadowDx = 0,
    this.shadowDy = 0.004,
    this.shadowOpacity = 0.45,
    this.locked = false,
    this.aspectLock = true,
    this.align = 'center',
    this.textSize = 0.045,
    this.textColor = 0xFFFFFFFF,
    this.bold = true,
    this.fit = 'cover',
    this.zoom = 1,
    this.flipH = false,
    this.flipV = false,
    this.gradientStart = 0xFF7C4DFF,
    this.gradientEnd = 0xFF00BFA5,
    this.introMs = 0,
  });

  final String id;
  final OverlayKind kind;

  /// Local file for [OverlayKind.image] and [OverlayKind.logo].
  final String path;
  final String text;
  final OverlayTemplate template;
  final OverlayMask mask;

  /// Top-left corner and size, all normalised to the frame.
  final double x;
  final double y;
  final double w;
  final double h;

  final double rotation;
  final double opacity;

  /// Corner radius as a fraction of the shorter side.
  final double corner;

  final int fillColor;
  final int borderColor;

  /// Fraction of the frame width.
  final double borderWidth;

  final int shadowColor;

  /// Blur and offsets are fractions of the frame width/height.
  final double shadowBlur;
  final double shadowDx;
  final double shadowDy;
  final double shadowOpacity;

  final bool locked;
  final bool aspectLock;
  final String align;

  /// Text height as a fraction of the frame height.
  final double textSize;
  final int textColor;
  final bool bold;

  /// `contain` or `cover`.
  final String fit;

  /// Zoom inside the box (1 = fit).
  final double zoom;
  final bool flipH;
  final bool flipV;

  final int gradientStart;
  final int gradientEnd;

  /// When > 0 the item is an intro card shown only for this many milliseconds
  /// at the start of the video.
  final int introMs;

  OverlayItem copyWith({
    String? id,
    OverlayKind? kind,
    String? path,
    String? text,
    OverlayTemplate? template,
    OverlayMask? mask,
    double? x,
    double? y,
    double? w,
    double? h,
    double? rotation,
    double? opacity,
    double? corner,
    int? fillColor,
    int? borderColor,
    double? borderWidth,
    int? shadowColor,
    double? shadowBlur,
    double? shadowDx,
    double? shadowDy,
    double? shadowOpacity,
    bool? locked,
    bool? aspectLock,
    String? align,
    double? textSize,
    int? textColor,
    bool? bold,
    String? fit,
    double? zoom,
    bool? flipH,
    bool? flipV,
    int? gradientStart,
    int? gradientEnd,
    int? introMs,
  }) {
    return OverlayItem(
      id: id ?? this.id,
      kind: kind ?? this.kind,
      path: path ?? this.path,
      text: text ?? this.text,
      template: template ?? this.template,
      mask: mask ?? this.mask,
      x: x ?? this.x,
      y: y ?? this.y,
      w: w ?? this.w,
      h: h ?? this.h,
      rotation: rotation ?? this.rotation,
      opacity: opacity ?? this.opacity,
      corner: corner ?? this.corner,
      fillColor: fillColor ?? this.fillColor,
      borderColor: borderColor ?? this.borderColor,
      borderWidth: borderWidth ?? this.borderWidth,
      shadowColor: shadowColor ?? this.shadowColor,
      shadowBlur: shadowBlur ?? this.shadowBlur,
      shadowDx: shadowDx ?? this.shadowDx,
      shadowDy: shadowDy ?? this.shadowDy,
      shadowOpacity: shadowOpacity ?? this.shadowOpacity,
      locked: locked ?? this.locked,
      aspectLock: aspectLock ?? this.aspectLock,
      align: align ?? this.align,
      textSize: textSize ?? this.textSize,
      textColor: textColor ?? this.textColor,
      bold: bold ?? this.bold,
      fit: fit ?? this.fit,
      zoom: zoom ?? this.zoom,
      flipH: flipH ?? this.flipH,
      flipV: flipV ?? this.flipV,
      gradientStart: gradientStart ?? this.gradientStart,
      gradientEnd: gradientEnd ?? this.gradientEnd,
      introMs: introMs ?? this.introMs,
    );
  }

  Map<String, Object?> toMap() => <String, Object?>{
        'id': id,
        'kind': kind.name,
        'path': path,
        'text': text,
        'template': template.name,
        'mask': mask.name,
        'x': x,
        'y': y,
        'w': w,
        'h': h,
        'rotation': rotation,
        'opacity': opacity,
        'corner': corner,
        'fillColor': fillColor,
        'borderColor': borderColor,
        'borderWidth': borderWidth,
        'shadowColor': shadowColor,
        'shadowBlur': shadowBlur,
        'shadowDx': shadowDx,
        'shadowDy': shadowDy,
        'shadowOpacity': shadowOpacity,
        'locked': locked,
        'aspectLock': aspectLock,
        'align': align,
        'textSize': textSize,
        'textColor': textColor,
        'bold': bold,
        'fit': fit,
        'zoom': zoom,
        'flipH': flipH,
        'flipV': flipV,
        'gradientStart': gradientStart,
        'gradientEnd': gradientEnd,
        'introMs': introMs,
      };

  String toJson() => jsonEncode(toMap());

  static OverlayItem fromMap(Map<Object?, Object?> map) {
    double number(String key, double fallback) =>
        (map[key] as num?)?.toDouble() ?? fallback;
    int colour(String key, int fallback) =>
        (map[key] as num?)?.toInt() ?? fallback;
    bool flag(String key, bool fallback) =>
        map[key] is bool ? map[key]! as bool : fallback;
    OverlayKind kind = OverlayKind.textBox;
    for (final OverlayKind value in OverlayKind.values) {
      if (value.name == map['kind']) kind = value;
    }
    return OverlayItem(
      id: '${map['id'] ?? DateTime.now().microsecondsSinceEpoch}',
      kind: kind,
      path: '${map['path'] ?? ''}',
      text: '${map['text'] ?? ''}',
      template: OverlayTemplateInfo.parse(map['template'] as String?),
      mask: OverlayMaskInfo.parse(map['mask'] as String?),
      x: number('x', 0.3),
      y: number('y', 0.4),
      w: number('w', 0.4),
      h: number('h', 0.16),
      rotation: number('rotation', 0),
      opacity: number('opacity', 1),
      corner: number('corner', 0.18),
      fillColor: colour('fillColor', 0xF21B1B1B),
      borderColor: colour('borderColor', 0xFFFFFFFF),
      borderWidth: number('borderWidth', 0),
      shadowColor: colour('shadowColor', 0xFF000000),
      shadowBlur: number('shadowBlur', 0),
      shadowDx: number('shadowDx', 0),
      shadowDy: number('shadowDy', 0.004),
      shadowOpacity: number('shadowOpacity', 0.45),
      locked: flag('locked', false),
      aspectLock: flag('aspectLock', true),
      align: '${map['align'] ?? 'center'}',
      textSize: number('textSize', 0.045),
      textColor: colour('textColor', 0xFFFFFFFF),
      bold: flag('bold', true),
      fit: '${map['fit'] ?? 'cover'}',
      zoom: number('zoom', 1),
      flipH: flag('flipH', false),
      flipV: flag('flipV', false),
      gradientStart: colour('gradientStart', 0xFF7C4DFF),
      gradientEnd: colour('gradientEnd', 0xFF00BFA5),
      introMs: (map['introMs'] as num?)?.toInt() ?? 0,
    );
  }
}

/// One uploaded image, logo or template in the library.
@immutable
class OverlayAsset {
  const OverlayAsset({
    required this.id,
    required this.name,
    required this.path,
    required this.kind,
    required this.addedAt,
  });

  final String id;
  final String name;
  final String path;
  final OverlayKind kind;
  final int addedAt;

  Map<String, Object?> toMap() => <String, Object?>{
        'id': id,
        'name': name,
        'path': path,
        'kind': kind.name,
        'addedAt': addedAt,
      };

  static OverlayAsset fromMap(Map<Object?, Object?> map) {
    OverlayKind kind = OverlayKind.image;
    for (final OverlayKind value in OverlayKind.values) {
      if (value.name == map['kind']) kind = value;
    }
    return OverlayAsset(
      id: '${map['id'] ?? ''}',
      name: '${map['name'] ?? 'image'}',
      path: '${map['path'] ?? ''}',
      kind: kind,
      addedAt: (map['addedAt'] as num?)?.toInt() ?? 0,
    );
  }
}
