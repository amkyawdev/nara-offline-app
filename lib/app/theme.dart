/// Zero ONNX palette: the purple/lavender family from the app icon.
library;

import 'package:material_ui/material_ui.dart';

import 'palette.dart';

const Color kInk = Color(0xFF1B1230);
const Color kTeal = Color(0xFF5B21B6);
const Color kTealDeep = Color(0xFF2E1065);
const Color kGold = Color(0xFF7C3AED);
const Color kGoldSoft = Color(0xFFEDE9FE);
const Color kCream = Color(0xFFF6F2FF);
const Color kCard = Color(0xFFFFFFFF);
const Color kMuted = Color(0xFF6B647F);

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
    visualDensity: VisualDensity.compact,
    scaffoldBackgroundColor: kCream,
    extensions: const <ThemeExtension<dynamic>>[NaraPalette.light],
  );
  return _withComponents(
    base.copyWith(
      textTheme: base.textTheme.apply(fontFamilyFallback: kFontFallback),
      primaryTextTheme:
          base.primaryTextTheme.apply(fontFamilyFallback: kFontFallback),
      sliderTheme: base.sliderTheme.copyWith(
        activeTrackColor: kGold,
        thumbColor: kGold,
        inactiveTrackColor: kGoldSoft,
        overlayColor: kGold.withValues(alpha: 0.12),
      ),
    ),
    NaraPalette.light,
  );
}

ThemeData buildNaraDarkTheme() {
  const NaraPalette palette = NaraPalette.dark;
  final ColorScheme scheme = ColorScheme.fromSeed(
    seedColor: palette.teal,
    brightness: Brightness.dark,
  ).copyWith(
    primary: palette.gold,
    secondary: palette.teal,
    surface: palette.card,
    onSurface: palette.ink,
  );
  final ThemeData base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    visualDensity: VisualDensity.compact,
    scaffoldBackgroundColor: palette.cream,
    extensions: const <ThemeExtension<dynamic>>[NaraPalette.dark],
  );
  return _withComponents(
    base.copyWith(
      textTheme: base.textTheme.apply(fontFamilyFallback: kFontFallback),
      primaryTextTheme:
          base.primaryTextTheme.apply(fontFamilyFallback: kFontFallback),
      sliderTheme: base.sliderTheme.copyWith(
        activeTrackColor: palette.gold,
        thumbColor: palette.gold,
        inactiveTrackColor: palette.goldSoft,
        overlayColor: palette.gold.withValues(alpha: 0.16),
      ),
    ),
    palette,
  );
}

ThemeData _withComponents(ThemeData base, NaraPalette p) {
  final Color ink = p.ink;
  final Color card = p.card;
  final Color cream = p.cream;
  final Color gold = p.gold;
  final Color teal = p.teal;
  final Color muted = p.muted;
  final Color deep = p.tealDeep;

  InputDecorationTheme inputTheme() => InputDecorationTheme(
        filled: true,
        fillColor: card,
        isDense: true,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        hintStyle: TextStyle(
          color: muted.withValues(alpha: 0.85),
          fontFamilyFallback: kFontFallback,
        ),
        labelStyle: TextStyle(
          color: muted,
          fontFamilyFallback: kFontFallback,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: ink.withValues(alpha: 0.7), width: 1.6),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: ink.withValues(alpha: 0.55), width: 1.6),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: gold, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.redAccent.withValues(alpha: 0.8), width: 2),
        ),
      );

  return base.copyWith(
    appBarTheme: AppBarThemeData(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      foregroundColor: ink,
      titleTextStyle: TextStyle(
        fontFamilyFallback: kFontFallback,
        fontSize: 17,
        fontWeight: FontWeight.w700,
        color: ink,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: teal,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 38),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        side: BorderSide(color: ink, width: 2),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        textStyle: const TextStyle(
          fontWeight: FontWeight.w800,
          fontSize: 12.5,
          letterSpacing: 0.3,
          fontFamilyFallback: kFontFallback,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: teal,
        minimumSize: const Size(0, 36),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        side: BorderSide(color: ink.withValues(alpha: 0.7), width: 2),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        textStyle: const TextStyle(
          fontWeight: FontWeight.w800,
          fontSize: 12,
          letterSpacing: 0.2,
          fontFamilyFallback: kFontFallback,
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: teal,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        textStyle: const TextStyle(
          fontWeight: FontWeight.w700,
          fontSize: 11.5,
          fontFamilyFallback: kFontFallback,
        ),
      ),
    ),
    inputDecorationTheme: inputTheme(),
    chipTheme: ChipThemeData(
      backgroundColor: cream,
      selectedColor: p.goldSoft,
      side: BorderSide(color: ink.withValues(alpha: 0.55), width: 1.6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      labelStyle: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        color: ink,
        fontFamilyFallback: kFontFallback,
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      titleTextStyle: TextStyle(
        fontFamilyFallback: kFontFallback,
        fontSize: 16,
        fontWeight: FontWeight.w800,
        color: ink,
      ),
      contentTextStyle: TextStyle(
        fontFamilyFallback: kFontFallback,
        fontSize: 12.5,
        height: 1.65,
        color: muted,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 58,
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      indicatorColor: p.goldSoft,
      labelTextStyle: WidgetStatePropertyAll<TextStyle>(
        TextStyle(
          fontFamilyFallback: kFontFallback,
          fontSize: 9.5,
          fontWeight: FontWeight.w600,
          color: muted,
        ),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith<Color?>(
        (Set<WidgetState> states) =>
            states.contains(WidgetState.selected) ? gold : null,
      ),
      trackColor: WidgetStateProperty.resolveWith<Color?>(
        (Set<WidgetState> states) =>
            states.contains(WidgetState.selected) ? p.goldSoft : null,
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        shape: WidgetStatePropertyAll<OutlinedBorder>(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
        side: WidgetStatePropertyAll<BorderSide>(
          BorderSide(color: ink.withValues(alpha: 0.55), width: 1.6),
        ),
        textStyle: const WidgetStatePropertyAll<TextStyle>(
          TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 12,
            fontFamilyFallback: kFontFallback,
          ),
        ),
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: gold),
    dividerTheme: DividerThemeData(
      color: ink.withValues(alpha: 0.08),
      thickness: 1,
      space: 1,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: deep,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      contentTextStyle: const TextStyle(
        fontFamilyFallback: kFontFallback,
        fontSize: 13,
        color: Colors.white,
      ),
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
