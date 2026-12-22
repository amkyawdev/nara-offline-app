import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'preview_style.dart';

/// Title, watermark and animated subtitle drawn over the video frame.
class PreviewTextOverlay extends StatelessWidget {
  const PreviewTextOverlay({
    super.key,
    required this.width,
    required this.height,
    required this.style,
    required this.text,
    required this.visibleChars,
    required this.intro,
    required this.wave,
  });

  final double width;
  final double height;
  final PreviewTextStyle style;
  final String text;
  final int visibleChars;
  final Animation<double> intro;
  final Animation<double> wave;

  @override
  Widget build(BuildContext context) {
    final double titleSize = (width * style.titleSize * style.titleScale).clamp(
      9.0,
      72.0,
    );
    final Color titleColour = Color(style.titleColor);
    final Color titleBackground = Color(style.backgroundColor);
    final Widget? titleWidget = style.title.trim().isEmpty
        ? null
        : Container(
            padding: EdgeInsets.symmetric(
              horizontal: titleSize * 0.35,
              vertical: titleSize * 0.18,
            ),
            decoration: BoxDecoration(
              color: titleBackground.withValues(
                alpha: titleBackground.a * 0.35,
              ),
              borderRadius: BorderRadius.circular(titleSize * 0.22),
            ),
            child: Text(
              style.title,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: style.fontFamily,
                fontSize: titleSize,
                fontWeight: FontWeight.w800,
                color: titleColour,
                shadows: const <Shadow>[
                  Shadow(
                    offset: Offset(1, 1),
                    blurRadius: 3,
                    color: Colors.black,
                  ),
                ],
              ),
            ),
          );
    final Widget? watermarkWidget = style.watermark.trim().isEmpty
        ? null
        : ConstrainedBox(
            constraints: BoxConstraints(maxWidth: width * 0.5),
            child: Text(
              style.watermark,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: style.fontFamily,
                fontSize: (width * 0.026 * style.watermarkScale).clamp(
                  7.0,
                  40.0,
                ),
                fontWeight: FontWeight.w600,
                color: Colors.white.withValues(alpha: 0.9),
                shadows: const <Shadow>[
                  Shadow(
                    offset: Offset(1, 1),
                    blurRadius: 2,
                    color: Colors.black,
                  ),
                ],
              ),
            ),
          );
    return Stack(
      children: <Widget>[
        if (titleWidget != null)
          style.titleX >= 0 && style.titleY >= 0
              ? Positioned(
                  left: width * style.titleX,
                  top: height * style.titleY,
                  child: FractionalTranslation(
                    translation: const Offset(-0.5, -0.5),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: width * 0.9),
                      child: titleWidget,
                    ),
                  ),
                )
              : Positioned(
                  left: width * 0.06,
                  right: width * 0.06,
                  top: height * 0.06,
                  child: titleWidget,
                ),
        if (watermarkWidget != null)
          style.watermarkX >= 0 && style.watermarkY >= 0
              ? Positioned(
                  left: width * style.watermarkX,
                  top: height * style.watermarkY,
                  child: FractionalTranslation(
                    translation: const Offset(-0.5, -0.5),
                    child: watermarkWidget,
                  ),
                )
              : Positioned(
                  right: width * 0.06,
                  top: height * 0.06,
                  child: watermarkWidget,
                ),
        Positioned.fill(child: _subtitle()),
      ],
    );
  }

  Widget _subtitle() {
    final int visible = style.animation == 'typewriter'
        ? visibleChars.clamp(0, text.length)
        : text.length;
    final String shown = visible >= text.length
        ? text
        : text.substring(0, visible);
    final double fontSize = (width * style.subtitleSize * style.subtitleScale)
        .clamp(8.0, 96.0);
    final Widget animated = AnimatedBuilder(
      animation: Listenable.merge(<Listenable>[intro, wave]),
      builder: (BuildContext context, Widget? child) {
        final double t = Curves.easeOut.transform(intro.value);
        Widget value = child!;
        switch (style.animation) {
          case 'none':
            break;
          case 'slide_up':
            value = Transform.translate(
              offset: Offset(0, (1 - t) * 26),
              child: Opacity(opacity: t, child: value),
            );
          case 'slide_left':
            value = Transform.translate(
              offset: Offset(-(1 - t) * 30, 0),
              child: Opacity(opacity: t, child: value),
            );
          case 'pop':
            value = Transform.scale(
              scale: 0.75 + 0.25 * Curves.elasticOut.transform(intro.value),
              child: Opacity(opacity: t, child: value),
            );
          case 'blur_in':
            value = Transform.scale(
              scale: 0.98 + 0.02 * t,
              child: Opacity(opacity: t, child: value),
            );
          case 'bounce':
            final double bounce = Curves.elasticOut.transform(intro.value);
            value = Transform.translate(
              offset: Offset(0, (1 - bounce) * -16),
              child: Opacity(opacity: t, child: value),
            );
          case 'rotate':
            value = Transform.rotate(
              angle: (1 - t) * -0.12,
              child: Opacity(opacity: t, child: value),
            );
          case 'zoom_out':
            value = Transform.scale(
              scale: 1.25 - 0.25 * t,
              child: Opacity(opacity: t, child: value),
            );
          case 'karaoke':
            value = Transform.scale(
              scale: 0.96 + 0.04 * t,
              child: Opacity(opacity: t, child: value),
            );
          case 'wave':
            final double dy = math.sin(wave.value * 2 * math.pi) * 3.0;
            value = Transform.translate(offset: Offset(0, dy), child: value);
          case 'typewriter':
            break;
          default:
            value = Opacity(opacity: t, child: value);
        }
        return value;
      },
      child: _subtitleBox(shown, fontSize),
    );
    if (style.subtitleX >= 0 && style.subtitleY >= 0) {
      return Stack(
        children: <Widget>[
          Positioned(
            left: width * style.subtitleX,
            top: height * style.subtitleY,
            child: FractionalTranslation(
              translation: const Offset(-0.5, -0.5),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: width * 0.92),
                child: animated,
              ),
            ),
          ),
        ],
      );
    }
    final Alignment alignment = switch (style.subtitlePosition) {
      'top' => switch (style.subtitleAlign) {
        'left' => Alignment.topLeft,
        'right' => Alignment.topRight,
        _ => Alignment.topCenter,
      },
      'middle' => switch (style.subtitleAlign) {
        'left' => Alignment.centerLeft,
        'right' => Alignment.centerRight,
        _ => Alignment.center,
      },
      _ => switch (style.subtitleAlign) {
        'left' => Alignment.bottomLeft,
        'right' => Alignment.bottomRight,
        _ => Alignment.bottomCenter,
      },
    };
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      child: Align(alignment: alignment, child: animated),
    );
  }

  Widget _subtitleBox(String value, double fontSize) {
    final Color foreground = Color(style.textColor);
    final Color background = Color(style.backgroundColor);
    final int alpha = (style.backgroundColor >> 24) & 0xFF;
    final double opacity = style.backgroundOpacity.clamp(0.0, 1.0);
    final bool hasBackground = alpha > 0 && opacity > 0;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: fontSize * 0.35,
        vertical: fontSize * 0.18,
      ),
      decoration: hasBackground
          ? BoxDecoration(
              color: background.withValues(alpha: (alpha / 255) * opacity),
              borderRadius: BorderRadius.circular(fontSize * 0.22),
            )
          : null,
      child: Text(
        value,
        textAlign: switch (style.subtitleAlign) {
          'left' => TextAlign.left,
          'right' => TextAlign.right,
          _ => TextAlign.center,
        },
        maxLines: style.subtitleMaxLines,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontFamily: style.fontFamily,
          fontSize: fontSize,
          height: 1.22,
          fontWeight: FontWeight.w700,
          color: foreground,
          shadows: const <Shadow>[
            Shadow(
              offset: Offset(1.2, 1.2),
              blurRadius: 2,
              color: Colors.black,
            ),
          ],
        ),
      ),
    );
  }
}
