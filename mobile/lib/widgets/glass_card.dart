import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_tokens.dart';

/// Existing callers share one surface API. Floating and summary surfaces
/// use larger corners and stay opaque, even over a scrolling list.
enum GlassVariant { panel, glass, hero }

class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.variant = GlassVariant.panel,
    this.tint,
    this.borderRadius,
    this.padding,
    this.margin,
    this.width,
    this.height,
  });

  final Widget child;
  final GlassVariant variant;

  /// The state colour of a [GlassVariant.hero] card.
  final Color? tint;

  /// Defaults to [AppRadius.md] for a panel and [AppRadius.lg] for glass and hero.
  final double? borderRadius;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double? width;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final radius = borderRadius ??
        (variant == GlassVariant.panel ? AppRadius.md : AppRadius.lg);
    final shape = BorderRadius.circular(radius);
    final surface = Container(
      width: width,
      height: height,
      padding: padding,
      decoration: BoxDecoration(
        color: t.panel,
        borderRadius: shape,
        border: context.isDark ? null : Border.all(color: t.hairline),
      ),
      child: child,
    );
    final body = variant == GlassVariant.panel
        ? surface
        : ClipRRect(borderRadius: shape, child: surface);
    return margin == null ? body : Padding(padding: margin!, child: body);
  }
}

class AmbientBackdrop extends StatelessWidget {
  const AmbientBackdrop({super.key, this.child});

  final Widget? child;

  @override
  Widget build(BuildContext context) =>
      ColoredBox(color: context.tokens.canvas, child: child);
}
