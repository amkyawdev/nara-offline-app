import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../core/settings/app_settings.dart';
import '../core/settings/app_strings.dart';
import 'palette.dart';
import 'pixel_ui.dart';
import 'theme.dart';

/// Large gradient banner used at the top of every main page.
class NaraHeroHeader extends StatelessWidget {
  const NaraHeroHeader({
    super.key,
    required this.title,
    required this.subtitle,
    this.icon,
    this.logoAsset,
    this.trailing = const <Widget>[],
    this.footer,
    this.gradient,
  });

  final String title;
  final String subtitle;
  final IconData? icon;
  final String? logoAsset;
  final List<Widget> trailing;
  final Widget? footer;
  final List<Color>? gradient;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    final List<Color> colors = gradient ?? <Color>[p.tealDeep, p.teal, p.gold];
    final List<double>? stops = colors.length == 3
        ? const <double>[0, 0.58, 1]
        : null;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
          stops: stops,
        ),
        borderRadius: BorderRadius.circular(28),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: p.tealDeep.withValues(alpha: 0.30),
            blurRadius: 30,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: Stack(
        children: <Widget>[
          Positioned(
            right: -46,
            top: -60,
            child: _Orb(color: p.onTeal, size: 168, opacity: 0.10),
          ),
          Positioned(
            left: -40,
            bottom: -70,
            child: _Orb(color: p.gold, size: 150, opacity: 0.22),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    _Mark(icon: icon, logoAsset: logoAsset),
                    const Spacer(),
                    ...trailing,
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: l.isMyanmar ? kMyanmarFont : null,
                    fontSize: 24,
                    height: 1.35,
                    fontWeight: FontWeight.w800,
                    color: p.onTeal,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: l.isMyanmar ? kMyanmarFont : null,
                    fontSize: 12,
                    height: 1.55,
                    color: p.onTeal.withValues(alpha: 0.76),
                  ),
                ),
                if (footer != null) ...<Widget>[
                  const SizedBox(height: 14),
                  footer!,
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Mark extends StatelessWidget {
  const _Mark({this.icon, this.logoAsset});

  final IconData? icon;
  final String? logoAsset;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    return Container(
      width: 48,
      height: 48,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: p.onTeal.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: p.onTeal.withValues(alpha: 0.22)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: logoAsset != null
            ? Image.asset(logoAsset!, fit: BoxFit.cover)
            : Icon(
                icon ?? Icons.auto_awesome_rounded,
                color: p.onTeal,
                size: 24,
              ),
      ),
    );
  }
}

class _Orb extends StatelessWidget {
  const _Orb({required this.color, required this.size, required this.opacity});

  final Color color;
  final double size;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color.withValues(alpha: opacity),
        ),
      ),
    );
  }
}

/// Rounded surface used for every section card.
class NaraCard extends StatelessWidget {
  const NaraCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(12),
    this.onTap,
    this.gradient,
    this.radius = 18,
  });

  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final Gradient? gradient;

  /// Corner radius; the design tokens will eventually own this default.
  final double radius;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final bool dark = Theme.of(context).brightness == Brightness.dark;
    final BorderRadius shape = BorderRadius.circular(radius);
    final BoxDecoration decoration = BoxDecoration(
      color: gradient == null ? p.card : null,
      gradient: gradient,
      borderRadius: shape,
      border: Border.all(color: p.ink.withValues(alpha: 0.06)),
      boxShadow: <BoxShadow>[
        BoxShadow(
          color: dark
              ? Colors.black.withValues(alpha: 0.45)
              : p.ink.withValues(alpha: 0.05),
          blurRadius: 12,
          offset: const Offset(0, 5),
        ),
      ],
    );
    final Widget body = Container(
      padding: padding,
      decoration: decoration,
      child: child,
    );
    if (onTap == null) return body;
    return Material(
      color: Colors.transparent,
      child: InkWell(onTap: onTap, borderRadius: shape, child: body),
    );
  }
}

/// Small accent bar + title used inside cards.
class NaraSectionTitle extends StatelessWidget {
  const NaraSectionTitle({super.key, required this.title, this.action});

  final String title;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    return Row(
      children: <Widget>[
        Container(
          width: 4,
          height: 16,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: <Color>[p.gold, p.teal],
            ),
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: l.isMyanmar ? kMyanmarFont : null,
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: p.ink,
            ),
          ),
        ),
        if (action != null) action!,
      ],
    );
  }
}

/// Pill chip used for selectable labels.
class NaraPill extends StatelessWidget {
  const NaraPill({
    super.key,
    required this.label,
    this.selected = false,
    this.onTap,
    this.color,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final Color accent = color ?? p.gold;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? accent.withValues(alpha: 0.18) : p.cream,
          borderRadius: BorderRadius.circular(kPixelRadius),
          border: Border.all(
            color: selected ? accent : p.ink.withValues(alpha: 0.55),
            width: 1.6,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: selected ? accent : p.muted,
          ),
        ),
      ),
    );
  }
}

/// Inline SVG icon. Assets live in `assets/svg/<name>.svg` and are tinted.
class NaraSvg extends StatelessWidget {
  const NaraSvg(this.name, {super.key, this.size = 22, this.color});

  final String name;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return SvgPicture.asset(
      'assets/svg/$name.svg',
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(
        color ?? Theme.of(context).colorScheme.onSurface,
        BlendMode.srcIn,
      ),
    );
  }
}

/// Gradient square that holds an SVG glyph.
class NaraSvgBadge extends StatelessWidget {
  const NaraSvgBadge({
    super.key,
    required this.svg,
    this.size = 42,
    this.accent,
  });

  final String svg;
  final double size;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[accent ?? p.tealDeep, p.gold],
        ),
        borderRadius: BorderRadius.circular(size * 0.3),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: (accent ?? p.teal).withValues(alpha: 0.28),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: NaraSvg(svg, size: size * 0.52, color: p.onTeal),
    );
  }
}

/// Compact page header used by the editor screens.
class NaraPageHeader extends StatelessWidget {
  const NaraPageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.svg,
    this.trailing = const <Widget>[],
    this.onBack,
  });

  final String title;
  final String? subtitle;
  final String? svg;
  final List<Widget> trailing;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    return Row(
      children: <Widget>[
        if (onBack != null)
          IconButton(
            onPressed: onBack,
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
            icon: PixelIcon(Icons.arrow_back_rounded, size: 20, color: p.ink),
          ),
        if (svg != null) ...<Widget>[
          NaraSvgBadge(svg: svg!, size: 36),
          const SizedBox(width: 9),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: l.isMyanmar ? kMyanmarFont : null,
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                  color: p.ink,
                ),
              ),
              if (subtitle != null)
                Text(
                  subtitle!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: l.isMyanmar ? kMyanmarFont : null,
                    fontSize: 10,
                    color: p.muted,
                  ),
                ),
            ],
          ),
        ),
        ...trailing,
      ],
    );
  }
}

/// Compact SVG card used for tools, effects and app links.
class NaraSvgCard extends StatelessWidget {
  const NaraSvgCard({
    super.key,
    required this.svg,
    required this.title,
    this.subtitle,
    this.onTap,
    this.trailing,
    this.accent,
    this.badgeSize = 40,
    this.dense = false,
  });

  final String svg;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;
  final Color? accent;
  final double badgeSize;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    return NaraCard(
      onTap: onTap,
      padding: EdgeInsets.symmetric(horizontal: 10, vertical: dense ? 7 : 9),
      child: Row(
        children: <Widget>[
          NaraSvgBadge(svg: svg, size: badgeSize, accent: accent),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: l.isMyanmar ? kMyanmarFont : null,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: p.ink,
                  ),
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: l.isMyanmar ? kMyanmarFont : null,
                      fontSize: 10,
                      height: 1.35,
                      color: p.muted,
                    ),
                  ),
              ],
            ),
          ),
          trailing ??
              Icon(Icons.chevron_right_rounded, size: 18, color: p.muted),
        ],
      ),
    );
  }
}

/// Card with a tappable header that expands its body. Used so subtitle and
/// effect tools can be collapsed when the screen gets crowded.
class NaraCollapsibleCard extends StatefulWidget {
  const NaraCollapsibleCard({
    super.key,
    required this.title,
    required this.child,
    this.svg,
    this.trailing,
    this.initiallyOpen = false,
    this.onToggle,
  });

  final String title;
  final Widget child;
  final String? svg;
  final Widget? trailing;
  final bool initiallyOpen;
  final ValueChanged<bool>? onToggle;

  @override
  State<NaraCollapsibleCard> createState() => _NaraCollapsibleCardState();
}

class _NaraCollapsibleCardState extends State<NaraCollapsibleCard> {
  late bool _open = widget.initiallyOpen;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    return NaraCard(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () {
              setState(() => _open = !_open);
              widget.onToggle?.call(_open);
            },
            child: Row(
              children: <Widget>[
                if (widget.svg != null) ...<Widget>[
                  NaraSvg(widget.svg!, size: 17, color: p.teal),
                  const SizedBox(width: 7),
                ],
                Expanded(
                  child: Text(
                    widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: l.isMyanmar ? kMyanmarFont : null,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: p.ink,
                    ),
                  ),
                ),
                if (widget.trailing != null) widget.trailing!,
                Icon(
                  _open ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                  size: 20,
                  color: p.muted,
                ),
              ],
            ),
          ),
          if (_open) ...<Widget>[const SizedBox(height: 6), widget.child],
        ],
      ),
    );
  }
}

/// Bottom sheet with the app-wide 70% scrim and compact padding.
Future<T?> showNaraSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool tall = false,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.70),
    builder: (BuildContext sheetContext) {
      final NaraPalette p = sheetContext.palette;
      return Container(
        constraints: BoxConstraints(
          maxHeight:
              MediaQuery.of(sheetContext).size.height * (tall ? 0.92 : 0.76),
        ),
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(sheetContext).viewInsets.bottom,
        ),
        decoration: BoxDecoration(
          // Translucent sheet so the editor stays visible behind the tools.
          color: p.card.withValues(alpha: 0.70),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          border: Border.all(color: p.ink.withValues(alpha: 0.08)),
        ),
        child: SafeArea(top: false, child: builder(sheetContext)),
      );
    },
  );
}

/// Sheet title row with a compact close button.
class NaraSheetHeader extends StatelessWidget {
  const NaraSheetHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.svg,
    this.onClose,
  });

  final String title;
  final String? subtitle;
  final String? svg;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 6),
      child: Column(
        children: <Widget>[
          Center(
            child: Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: p.muted.withValues(alpha: 0.30),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              if (svg != null) ...<Widget>[
                NaraSvg(svg!, size: 18, color: p.teal),
                const SizedBox(width: 7),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      style: TextStyle(
                        fontFamily: l.isMyanmar ? kMyanmarFont : null,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: p.ink,
                      ),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: l.isMyanmar ? kMyanmarFont : null,
                          fontSize: 13,
                          color: p.muted,
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                onPressed: onClose ?? () => Navigator.of(context).pop(),
                visualDensity: VisualDensity.compact,
                icon: const PixelIcon(Icons.close_rounded, size: 20),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Compact inline message with an optional action.
class NaraInlineNotice extends StatelessWidget {
  const NaraInlineNotice({
    super.key,
    required this.message,
    this.icon = Icons.info_outline_rounded,
    this.actionLabel,
    this.onAction,
  });

  final String message;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: p.gold.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: p.gold.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 18, color: p.gold),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontFamily: l.isMyanmar ? kMyanmarFont : null,
                fontSize: 13,
                height: 1.5,
                color: p.ink,
              ),
            ),
          ),
          if (actionLabel != null && onAction != null)
            TextButton(onPressed: onAction, child: Text(actionLabel!)),
        ],
      ),
    );
  }
}
