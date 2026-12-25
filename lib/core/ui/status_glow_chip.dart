import 'package:flutter/material.dart';

import 'package:pve_manager/core/theme/app_tokens.dart';
import 'package:pve_manager/ui/b_theme_extensions.dart';
import 'package:pve_manager/ui/widgets/b_progress.dart';
import 'package:pve_manager/ui/widgets/b_status_dot.dart';

/// Status chip (running, stopped, warning, error): a 6 px dot, with a static
/// radial glow when [glow] is set, and the state as text, in a 1 px bordered
/// 5 dp box. Nothing animates and nothing blurs. [icon] is kept for source
/// compatibility; the dot replaces it.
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
    final b = context.b;
    final fill = color.withValues(alpha: 0.12);
    // AA: the label reaches 4.5:1 on the tinted chip.
    final text = ensureContrast(color, Color.alphaBlend(fill, b.bg));
    return DecoratedBox(
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(AppRadius.chip),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 2, AppSpace.sm, 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            BStatusDot(color: color, glow: glow),
            const SizedBox(width: 2),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: text,
                ),
              ),
            ),
          ],
        ),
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

/// Thin progress bar: accent normally, warning from 75 %, danger from 90 %.
/// Painted by `BProgress` (track and fill in one painter, no clip).
class GlassProgressBar extends StatelessWidget {
  const GlassProgressBar({super.key, this.value, this.height = 6});

  /// 0..1, or null for an unfilled track.
  final double? value;
  final double height;

  @override
  Widget build(BuildContext context) {
    final v = (value ?? 0).clamp(0.0, 1.0);
    return BProgress(
      value: value == null ? null : v,
      height: height,
      color: AppGauge.fill(Theme.of(context).colorScheme.primary, v, context.b.p),
    );
  }
}
