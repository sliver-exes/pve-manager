import 'package:flutter/material.dart';

import 'package:pve_manager/ui/b_theme_extensions.dart';

/// Button of direction B: primary = fg fill with bg ink, secondary = outlined.
/// Painted 38 dp high with a 48 dp hit area (from the theme). [destructive]
/// draws it in the bad colour.
class BButton extends StatelessWidget {
  const BButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.primary = true,
    this.destructive = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool primary;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final bad = destructive ? context.statusColors.bad : null;
    final Widget text = Text(label, maxLines: 1, overflow: TextOverflow.ellipsis);
    final iconWidget = icon == null ? null : Icon(icon);
    if (primary) {
      final style = bad == null
          ? null
          : FilledButton.styleFrom(
              backgroundColor: bad,
              foregroundColor: context.b.bg,
            );
      return iconWidget == null
          ? FilledButton(onPressed: onPressed, style: style, child: text)
          : FilledButton.icon(
              onPressed: onPressed,
              style: style,
              icon: iconWidget,
              label: text,
            );
    }
    final style = bad == null
        ? null
        : OutlinedButton.styleFrom(
            foregroundColor: bad,
            side: BorderSide(color: bad.withValues(alpha: 0.6)),
          );
    return iconWidget == null
        ? OutlinedButton(onPressed: onPressed, style: style, child: text)
        : OutlinedButton.icon(
            onPressed: onPressed,
            style: style,
            icon: iconWidget,
            label: text,
          );
  }
}
