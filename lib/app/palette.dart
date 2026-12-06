/// Adaptive colour tokens shared by the light and dark themes.
library;

import 'package:material_ui/material_ui.dart';

@immutable
class NaraPalette extends ThemeExtension<NaraPalette> {
  const NaraPalette({
    required this.ink,
    required this.teal,
    required this.tealDeep,
    required this.gold,
    required this.goldSoft,
    required this.cream,
    required this.card,
    required this.muted,
    required this.onTeal,
  });

  final Color ink;
  final Color teal;
  final Color tealDeep;
  final Color gold;
  final Color goldSoft;
  final Color cream;
  final Color card;
  final Color muted;
  final Color onTeal;

  static const NaraPalette light = NaraPalette(
    ink: Color(0xFF14211F),
    teal: Color(0xFF0E3B36),
    tealDeep: Color(0xFF082A27),
    gold: Color(0xFFC8901F),
    goldSoft: Color(0xFFF0DFB4),
    cream: Color(0xFFFBF4E6),
    card: Color(0xFFFFFDF8),
    muted: Color(0xFF6E7B76),
    onTeal: Color(0xFFFFFDF8),
  );

  static const NaraPalette dark = NaraPalette(
    ink: Color(0xFFEDE7DA),
    teal: Color(0xFF3E9B8B),
    tealDeep: Color(0xFF061A18),
    gold: Color(0xFFE2B04A),
    goldSoft: Color(0xFF3A2F1D),
    cream: Color(0xFF0B1412),
    card: Color(0xFF15211E),
    muted: Color(0xFF98A6A1),
    onTeal: Color(0xFFF7F1E4),
  );

  @override
  NaraPalette copyWith({
    Color? ink,
    Color? teal,
    Color? tealDeep,
    Color? gold,
    Color? goldSoft,
    Color? cream,
    Color? card,
    Color? muted,
    Color? onTeal,
  }) {
    return NaraPalette(
      ink: ink ?? this.ink,
      teal: teal ?? this.teal,
      tealDeep: tealDeep ?? this.tealDeep,
      gold: gold ?? this.gold,
      goldSoft: goldSoft ?? this.goldSoft,
      cream: cream ?? this.cream,
      card: card ?? this.card,
      muted: muted ?? this.muted,
      onTeal: onTeal ?? this.onTeal,
    );
  }

  @override
  NaraPalette lerp(ThemeExtension<NaraPalette>? other, double t) {
    if (other is! NaraPalette) return this;
    return NaraPalette(
      ink: Color.lerp(ink, other.ink, t)!,
      teal: Color.lerp(teal, other.teal, t)!,
      tealDeep: Color.lerp(tealDeep, other.tealDeep, t)!,
      gold: Color.lerp(gold, other.gold, t)!,
      goldSoft: Color.lerp(goldSoft, other.goldSoft, t)!,
      cream: Color.lerp(cream, other.cream, t)!,
      card: Color.lerp(card, other.card, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      onTeal: Color.lerp(onTeal, other.onTeal, t)!,
    );
  }
}

extension NaraPaletteContext on BuildContext {
  NaraPalette get palette =>
      Theme.of(this).extension<NaraPalette>() ?? NaraPalette.light;
}
