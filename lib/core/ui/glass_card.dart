import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pve_manager/core/theme/app_tokens.dart';
import 'package:pve_manager/core/ui/glass_tokens.dart';

/// Light haptic tick for taps on actions.
void lightHaptic() {
  try {
    HapticFeedback.selectionClick();
  } on Object {
    // No haptics on this platform.
  }
}

/// A flat panel: surface fill, 1 px hairline border, 8 dp radius, no shadow,
/// no highlight. A tap flashes the pressed-row colour (no ripple).
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.margin,
    this.padding,
    this.color,
    this.onTap,
    this.onLongPress,
    this.radius = AppRadius.card,
    this.clipBehavior = Clip.antiAlias,
  });

  final Widget child;
  final EdgeInsetsGeometry? margin;
  final EdgeInsetsGeometry? padding;

  /// Optional tint (for example a status colour), mixed over the fill.
  final Color? color;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double radius;
  final Clip clipBehavior;

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.circular(radius);
    Widget content = child;
    if (padding != null) {
      content = Padding(padding: padding!, child: content);
    }
    if (onTap != null || onLongPress != null) {
      content = InkWell(
        borderRadius: borderRadius,
        splashFactory: NoSplash.splashFactory,
        onTap: onTap == null
            ? null
            : () {
                lightHaptic();
                onTap!();
              },
        onLongPress: onLongPress,
        child: content,
      );
    }
    return Container(
      margin: margin,
      decoration: glassCardDecoration(context, color: color, radius: radius),
      child: Material(
        type: MaterialType.transparency,
        clipBehavior: clipBehavior,
        borderRadius: borderRadius,
        child: content,
      ),
    );
  }
}

/// Fill and border of a [GlassCard]. [color] tints both (status panels).
BoxDecoration glassCardDecoration(
  BuildContext context, {
  Color? color,
  double radius = AppRadius.card,
}) {
  final glass = context.glass;
  var fill = glass.cardFill;
  if (color != null) {
    fill = Color.alphaBlend(color.withValues(alpha: 0.12), fill);
  }
  return BoxDecoration(
    color: fill,
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(
      color: color == null
          ? glass.cardBorder
          : Color.alphaBlend(color.withValues(alpha: 0.4), glass.cardBorder),
    ),
  );
}

/// Kept for callers; B paints no highlight.
BoxDecoration glassCardHighlight(
  BuildContext context, {
  double radius = AppRadius.card,
}) => BoxDecoration(borderRadius: BorderRadius.circular(radius));

/// A [GlassCard] look around a sliver, so a long list inside it builds its
/// rows lazily.
class SliverGlassCard extends StatelessWidget {
  const SliverGlassCard({required this.sliver, this.color, super.key});

  final Widget sliver;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return DecoratedSliver(
      decoration: glassCardDecoration(context, color: color),
      sliver: sliver,
    );
  }
}
