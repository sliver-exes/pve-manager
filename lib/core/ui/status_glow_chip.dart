import 'package:flutter/material.dart';

import 'package:pve_manager/core/theme/app_tokens.dart';
import 'package:pve_manager/core/ui/motion.dart';

/// Status chip with a coloured border and a soft glow (running, stopped,
/// warning, error). The glow is a static shadow, so it costs nothing per frame.
class StatusGlowChip extends StatelessWidget {
  const StatusGlowChip({
    super.key,
    required this.label,
    required this.color,
    this.icon,
    this.glow = true,
  });

  final String label;
  final Color color;
  final IconData? icon;
  final bool glow;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final fill = color.withValues(alpha: dark ? 0.14 : 0.16);
    // AA: label and icon reach 4.5:1 on the tinted chip.
    final text = ensureContrast(
      color,
      Color.alphaBlend(fill, theme.colorScheme.surface),
    );
    return AnimatedContainer(
      duration: motionDuration(context),
      curve: kEmphasized,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.sm,
        vertical: AppSpace.xs - 1,
      ),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.5)),
        boxShadow: glow
            ? [
                BoxShadow(
                  color: color.withValues(alpha: dark ? 0.38 : 0.25),
                  blurRadius: 12,
                ),
              ]
            : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: AppIconSize.chip, color: text),
            const SizedBox(width: AppSpace.xs),
          ],
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: text,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

/// Status colours used by chips, banners and charts.
class GlassStatusColors {
  const GlassStatusColors._();

  static const running = AppPalette.success;
  static const stopped = AppPalette.stopped;
  static const warning = AppPalette.warning;
  static const error = AppPalette.danger;
}

/// Thin rounded progress bar with a gradient fill, replacing the flat Material
/// linear indicator on usage lines.
class GlassProgressBar extends StatelessWidget {
  const GlassProgressBar({super.key, this.value, this.height = 6});

  /// 0..1, or null for an unfilled track.
  final double? value;
  final double height;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: (value ?? 0).clamp(0.0, 1.0)),
      duration: motionDuration(context, const Duration(milliseconds: 400)),
      curve: kEmphasized,
      builder: (context, v, _) => _bar(theme, v),
    );
  }

  Widget _bar(ThemeData theme, double v) {
    final accent = AppGauge.fill(theme.colorScheme.primary, v);
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: AppGauge.track(theme.brightness),
          ),
          child: FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: v,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(height),
                gradient: LinearGradient(
                  colors: [Color.lerp(accent, AppPalette.white, 0.25)!, accent],
                ),
                boxShadow: [
                  BoxShadow(
                    color: accent.withValues(alpha: 0.45),
                    blurRadius: 6,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
