import 'package:nara_tts/features/image_editor/models/overlay_item.dart';

import 'preview_gestures.dart';

/// Text styling shared by the title, watermark and subtitle layers.
class PreviewTextStyle {
  const PreviewTextStyle({
    required this.title,
    required this.titleX,
    required this.titleY,
    required this.titleScale,
    required this.watermark,
    required this.watermarkX,
    required this.watermarkY,
    required this.watermarkScale,
    required this.subtitlePosition,
    required this.subtitleAlign,
    required this.subtitleX,
    required this.subtitleY,
    required this.subtitleSize,
    required this.subtitleScale,
    required this.subtitleMaxLines,
    required this.textColor,
    this.titleColor = 0xFFFFFFFF,
    this.titleSize = 0.045,
    required this.backgroundColor,
    required this.backgroundOpacity,
    required this.fontFamily,
    required this.animation,
  });

  final String title;
  final double titleX;
  final double titleY;
  final double titleScale;
  final String watermark;
  final double watermarkX;
  final double watermarkY;
  final double watermarkScale;
  final String subtitlePosition;
  final String subtitleAlign;
  final double subtitleX;
  final double subtitleY;
  final double subtitleSize;
  final double subtitleScale;
  final int subtitleMaxLines;
  final int textColor;
  final int titleColor;
  final double titleSize;
  final int backgroundColor;
  final double backgroundOpacity;
  final String fontFamily;
  final String animation;
}

/// Layout values for the selected element, including the overlay centre.
PreviewLayoutValues layoutValuesFor(PreviewTextStyle style, OverlayItem? item) {
  return PreviewLayoutValues(
    titleX: style.titleX,
    titleY: style.titleY,
    titleScale: style.titleScale,
    watermarkX: style.watermarkX,
    watermarkY: style.watermarkY,
    watermarkScale: style.watermarkScale,
    subtitleX: style.subtitleX,
    subtitleY: style.subtitleY,
    subtitleScale: style.subtitleScale,
    subtitlePosition: style.subtitlePosition,
    subtitleAlign: style.subtitleAlign,
    overlayCenterX: item == null ? 0.5 : item.x + item.w / 2,
    overlayCenterY: item == null ? 0.5 : item.y + item.h / 2,
  );
}
