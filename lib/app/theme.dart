/// Warm, paper-like palette inspired by Myanmar lacquerware and gold leaf.
library;

import 'package:material_ui/material_ui.dart';

const Color kInk = Color(0xFF14211F);
const Color kTeal = Color(0xFF0E3B36);
const Color kTealDeep = Color(0xFF082A27);
const Color kGold = Color(0xFFC8901F);
const Color kGoldSoft = Color(0xFFF0DFB4);
const Color kCream = Color(0xFFFBF4E6);
const Color kCard = Color(0xFFFFFDF8);
const Color kMuted = Color(0xFF6E7B76);

/// Flutter's default font has no Myanmar glyphs; everything falls back to the
/// bundled Noto Sans Myanmar.
const String kMyanmarFont = 'NotoSansMyanmar';
const List<String> kFontFallback = <String>[kMyanmarFont];

ThemeData buildNaraTheme() {
  final ColorScheme scheme = ColorScheme.fromSeed(
    seedColor: kTeal,
    brightness: Brightness.light,
  ).copyWith(primary: kTeal, secondary: kGold, surface: kCard);
  final ThemeData base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: kCream,
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(fontFamilyFallback: kFontFallback),
    primaryTextTheme:
        base.primaryTextTheme.apply(fontFamilyFallback: kFontFallback),
    dividerColor: kInk.withValues(alpha: 0.08),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: kTealDeep,
    ),
    sliderTheme: base.sliderTheme.copyWith(
      activeTrackColor: kGold,
      thumbColor: kGold,
      inactiveTrackColor: kGoldSoft,
      overlayColor: kGold.withValues(alpha: 0.12),
    ),
  );
}

/// Headline style used for the Myanmar app title.
const TextStyle kBurmeseTitle = TextStyle(
  fontFamily: kMyanmarFont,
  fontSize: 26,
  height: 1.5,
  fontWeight: FontWeight.w600,
  color: Colors.white,
);

const TextStyle kBurmeseBody = TextStyle(
  fontFamily: kMyanmarFont,
  fontSize: 17,
  height: 1.85,
  color: kInk,
);

const TextStyle kLabelSmall = TextStyle(
  fontSize: 11,
  letterSpacing: 1.4,
  fontWeight: FontWeight.w600,
  color: kMuted,
);
