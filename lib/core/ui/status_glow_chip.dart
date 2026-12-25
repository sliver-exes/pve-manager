import 'package:flutter/material.dart';

import 'package:pve_manager/core/theme/app_tokens.dart';
import 'package:pve_manager/ui/b_theme_extensions.dart';
import 'package:pve_manager/ui/widgets/b_progress.dart';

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
