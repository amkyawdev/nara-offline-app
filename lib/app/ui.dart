import 'package:material_ui/material_ui.dart';

import '../core/settings/app_settings.dart';
import '../core/settings/app_strings.dart';
import 'palette.dart';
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
    final List<double>? stops =
        colors.length == 3 ? const <double>[0, 0.58, 1] : null;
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
            : Icon(icon ?? Icons.auto_awesome_rounded, color: p.onTeal, size: 24),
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
    this.padding = const EdgeInsets.all(18),
    this.onTap,
    this.gradient,
  });

  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final Gradient? gradient;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final bool dark = Theme.of(context).brightness == Brightness.dark;
    final BorderRadius radius = BorderRadius.circular(22);
    final BoxDecoration decoration = BoxDecoration(
      color: gradient == null ? p.card : null,
      gradient: gradient,
      borderRadius: radius,
      border: Border.all(color: p.ink.withValues(alpha: 0.06)),
      boxShadow: <BoxShadow>[
        BoxShadow(
          color: dark
              ? Colors.black.withValues(alpha: 0.45)
              : p.ink.withValues(alpha: 0.05),
          blurRadius: 24,
          offset: const Offset(0, 10),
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
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: body,
      ),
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
              fontSize: 14,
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
          borderRadius: BorderRadius.circular(30),
          border: Border.all(
            color: selected ? accent : p.ink.withValues(alpha: 0.10),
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
