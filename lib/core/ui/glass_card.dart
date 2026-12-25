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

/// "Fake glass": a translucent fill with a 1 px border, an inner highlight
/// and a soft shadow, drawn over the static background. It never blurs, so
/// long lists scroll smoothly at high refresh rates.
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

  /// Optional tint (for example a status colour), mixed over the glass fill.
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
      foregroundDecoration: glassCardHighlight(context, radius: radius),
      child: Material(
        type: MaterialType.transparency,
        clipBehavior: clipBehavior,
        borderRadius: borderRadius,
        child: content,
      ),
    );
  }
}

/// Fill, border and shadow of a [GlassCard].
BoxDecoration glassCardDecoration(
  BuildContext context, {
  Color? color,
  double radius = AppRadius.card,
}) {
  final glass = context.glass;
  var fill = glass.cardFill;
  if (color != null) {
    fill = Color.alphaBlend(color.withValues(alpha: 0.16), fill);
  }
  return BoxDecoration(
    color: fill,
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(
      color: color == null
          ? glass.cardBorder
          : Color.alphaBlend(color.withValues(alpha: 0.35), glass.cardBorder),
    ),
    boxShadow: [
      BoxShadow(
        color: glass.shadow,
        blurRadius: 18,
        offset: const Offset(0, 6),
      ),
    ],
  );
}

/// The soft highlight a [GlassCard] paints over its content.
BoxDecoration glassCardHighlight(
  BuildContext context, {
  double radius = AppRadius.card,
}) {
  return BoxDecoration(
    borderRadius: BorderRadius.circular(radius),
    gradient: LinearGradient(
      begin: Alignment.topCenter,
      end: const Alignment(0, -0.4),
      colors: [context.glass.cardHighlight, Colors.transparent],
    ),
  );
}

/// A [GlassCard] look around a sliver, so a long list inside it builds its
/// rows lazily. Rows touching the card edge round their own corners.
class SliverGlassCard extends StatelessWidget {
  const SliverGlassCard({required this.sliver, this.color, super.key});

  final Widget sliver;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return DecoratedSliver(
      decoration: glassCardDecoration(context, color: color),
      sliver: DecoratedSliver(
        decoration: glassCardHighlight(context),
        position: DecorationPosition.foreground,
        sliver: sliver,
      ),
    );
  }
}
