import 'package:flutter/material.dart';

import 'package:pve_manager/core/ui/motion.dart';
import 'package:pve_manager/core/ui/status_glow_chip.dart';
import 'package:pve_manager/ui/b_theme_extensions.dart';
import 'package:pve_manager/ui/tokens.dart';
import 'package:pve_manager/ui/widgets/b_progress.dart';

class UsageLine extends StatelessWidget {
  const UsageLine({
    required this.label,
    required this.value,
    required this.text,
    this.isLoading = false,
    super.key,
  });

  final String label;
  final double value;
  final String text;
  final bool isLoading;

  static const double _edgeTextWidth = 128;
  static const double _rightAlignedBreakpoint = 520;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final alignRight = constraints.maxWidth < _rightAlignedBreakpoint;
        final b = context.b;
        final type = Theme.of(context).textTheme;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                SizedBox(
                  width: alignRight ? null : _edgeTextWidth,
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: type.bodyMedium?.copyWith(color: b.fg2),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: isLoading
                      ? _InlineUsageLoadingIndicator(alignRight: alignRight)
                      : SmoothSwitcher(
                          alignment: alignRight
                              ? Alignment.centerRight
                              : Alignment.center,
                          child: Text(
                            text,
                            key: ValueKey(text),
                            textAlign: alignRight
                                ? TextAlign.right
                                : TextAlign.center,
                            overflow: TextOverflow.ellipsis,
                            style: type.bodyMedium?.copyWith(
                              fontFamily: kMonoFamily,
                              color: b.fg,
                            ),
                          ),
                        ),
                ),
                if (!alignRight) const SizedBox(width: _edgeTextWidth),
              ],
            ),
            const SizedBox(height: 4),
            isLoading
                ? const BProgress()
                : GlassProgressBar(value: value.clamp(0, 1)),
          ],
        );
      },
    );
  }
}

/// Static placeholder while the value loads: a short empty track, no
/// repeating animation.
class _InlineUsageLoadingIndicator extends StatelessWidget {
  const _InlineUsageLoadingIndicator({required this.alignRight});

  final bool alignRight;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: alignRight ? Alignment.centerRight : Alignment.center,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 72),
        child: const BProgress(height: 3),
      ),
    );
  }
}
