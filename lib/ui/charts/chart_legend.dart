import 'package:flutter/material.dart';

import 'package:pve_manager/ui/b_theme_extensions.dart';
import 'package:pve_manager/ui/tokens.dart';

/// Legend for 2+ series: a short line key, then the name in grey (the text
/// never wears the data colour). Omitted by the chart for a single series.
class ChartLegend extends StatelessWidget {
  const ChartLegend({required this.names, required this.colors, super.key});

  final List<String> names;
  final List<Color> colors;

  @override
  Widget build(BuildContext context) {
    final b = context.b;
    final style = Theme.of(context).textTheme.labelSmall?.copyWith(
      color: b.fg2,
    );
    return Wrap(
      spacing: AppSpace.md,
      runSpacing: AppSpace.xs,
      children: [
        for (var i = 0; i < names.length; i++)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 14,
                height: 2,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors[i % colors.length],
                    borderRadius: BorderRadius.circular(1),
                  ),
                ),
              ),
              const SizedBox(width: AppSpace.xs + 2),
              Text(names[i], style: style),
            ],
          ),
      ],
    );
  }
}
