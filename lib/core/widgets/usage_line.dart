import 'package:flutter/material.dart';

import 'package:pve_manager/core/theme/app_tokens.dart';
import 'package:pve_manager/core/ui/motion.dart';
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

        final clamped = value.clamp(0.0, 1.0).toDouble();
        final valueText = SmoothSwitcher(
          alignment: alignRight ? Alignment.centerRight : Alignment.center,
          child: Text(
            text,
            key: ValueKey(text),
            maxLines: 1,
            textAlign: alignRight ? TextAlign.right : TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: type.bodyMedium?.copyWith(
              fontFamily: kMonoFamily,
              color: b.fg,
            ),
          ),
        );
        final labelText = Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: type.bodyMedium?.copyWith(color: b.fg2),
        );

        // One node for the row: "label, value". The bar repeats the value.
        return Semantics(
          container: true,
          label: label,
          value: isLoading ? null : text,
          excludeSemantics: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  if (alignRight)
                    // The label shrinks first; the value keeps up to 60 %.
                    Flexible(child: labelText)
                  else
                    SizedBox(width: _edgeTextWidth, child: labelText),
                  const SizedBox(width: 12),
                  if (isLoading)
                    Expanded(
                      child: _InlineUsageLoadingIndicator(
                        alignRight: alignRight,
                      ),
                    )
                  else if (alignRight)
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: constraints.maxWidth * 0.6,
                      ),
                      child: valueText,
                    )
                  else
                    Expanded(child: valueText),
                  if (!alignRight) const SizedBox(width: _edgeTextWidth),
                ],
              ),
              const SizedBox(height: 4),
              isLoading
                  ? const BProgress()
                  : BProgress(
                      value: clamped,
                      color: AppGauge.fill(
                        Theme.of(context).colorScheme.primary,
                        clamped,
                        b.p,
                      ),
                    ),
            ],
          ),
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
