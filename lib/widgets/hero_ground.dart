import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../core/theme/tokens.dart';

/// The deep Kariba-teal ground of the month card and season recaps (the app
/// icon's colour), with a faint msasa-amber glow in the top corner.
///
/// Inside it, `context.colors` is the palette re-pointed for the ground: text
/// inks are the hero inks, and the tree's wood, buds and haze are the ones
/// drawn for deep teal. So a [MonthTreeView] or a [Segmented] placed inside
/// needs no special case.
class HeroGround extends StatelessWidget {
  const HeroGround({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.radius = Radii.hero,
    this.shadow = true,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final h = c.hero;
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: h.gradient,
        boxShadow: shadow
            ? [BoxShadow(color: h.bottom.withValues(alpha: 0.45), blurRadius: 36, offset: const Offset(0, 18), spreadRadius: -18)]
            : null,
      ),
      clipBehavior: Clip.antiAlias,
      // The glow sits behind the content, so it never tints text.
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0.85, -1),
            radius: 0.9,
            colors: [h.glow, h.glow.withValues(alpha: 0)],
          ),
        ),
        child: Padding(
          padding: padding,
          child: Theme(
            data: theme.copyWith(extensions: [MariTheme(c.onHeroGround())]),
            child: DefaultTextStyle.merge(style: TextStyle(color: h.ink), child: child),
          ),
        ),
      ),
    );
  }
}
