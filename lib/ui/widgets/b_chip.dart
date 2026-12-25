import 'package:flutter/material.dart';

import 'package:pve_manager/ui/b_theme_extensions.dart';
import 'package:pve_manager/ui/tokens.dart';

/// Chip: 5 dp radius, mono 11, hairline border. [accent] fills it with the
/// soft accent for the active state; [color] tints a status chip instead.
class BChip extends StatelessWidget {
  const BChip({
    super.key,
    required this.label,
    this.icon,
    this.accent = false,
    this.color,
    this.onTap,
  });

  final String label;
  final IconData? icon;
  final bool accent;
  final Color? color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final b = context.b;
    final tone = color ?? (accent ? b.accent : null);
    final text = tone ?? b.fg2;
    final chip = DecoratedBox(
      decoration: BoxDecoration(
        color: tone?.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadius.chip),
        border: Border.all(
          color: tone == null ? b.line : tone.withValues(alpha: 0.5),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 13, color: text),
              const SizedBox(width: 4),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: kMonoFamily,
                  fontSize: 11,
                  height: 14 / 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.44,
                  color: text,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    if (onTap == null) {
      return chip;
    }
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.chip),
      splashFactory: NoSplash.splashFactory,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: kBMinHit),
        child: Center(widthFactor: 1, child: chip),
      ),
    );
  }
}
