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
    ink: Color(0xFF1B1230),
    teal: Color(0xFF5B21B6),
    tealDeep: Color(0xFF2E1065),
    gold: Color(0xFF7C3AED),
    goldSoft: Color(0xFFEDE9FE),
    cream: Color(0xFFF6F2FF),
    card: Color(0xFFFFFFFF),
    muted: Color(0xFF6B647F),
    onTeal: Color(0xFFFFFFFF),
  );

  static const NaraPalette dark = NaraPalette(
    ink: Color(0xFFEDE9FE),
    teal: Color(0xFFA78BFA),
    tealDeep: Color(0xFF12081F),
    gold: Color(0xFFC4B5FD),
    goldSoft: Color(0xFF2B1B4A),
    cream: Color(0xFF0E0A1A),
    card: Color(0xFF1A1230),
    muted: Color(0xFFA99FC4),
    onTeal: Color(0xFFFFFFFF),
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
