import 'package:flutter/material.dart';

import 'package:pve_manager/ui/b_theme_extensions.dart';
import 'package:pve_manager/ui/tokens.dart';

/// A hairline list row: no card, no fill. Leading icon box 30 dp, title 14.5
/// w600, subtitle in the small-text grey, trailing widget, 1 px line below.
/// Painted at least 48 dp high, which is also the hit area.
class BRow extends StatelessWidget {
  const BRow({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onTap,
    this.onLongPress,
    this.selected = false,
    this.divider = true,
    this.mono = false,
  });

  final Widget title;
  final Widget? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool selected;
  final bool divider;

  /// Set the title in mono (hosts, ids, paths).
  final bool mono;

  @override
  Widget build(BuildContext context) {
    final b = context.b;
    final text = Theme.of(context).textTheme;
    final titleStyle = text.titleMedium!.copyWith(
      color: b.fg,
      fontFamily: mono ? kMonoFamily : null,
      fontWeight: mono ? FontWeight.w500 : null,
    );
    final content = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: kBRowHeight),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: selected ? b.accentSoft : null,
          border: divider ? Border(bottom: BorderSide(color: b.line)) : null,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.lg,
            vertical: AppSpace.md,
          ),
          child: Row(
            children: [
              if (leading != null) ...[
                SizedBox(
                  width: 30,
                  height: 30,
                  child: IconTheme.merge(
                    data: IconThemeData(color: b.fg2, size: 20),
                    child: Center(child: leading),
                  ),
                ),
                const SizedBox(width: AppSpace.md),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DefaultTextStyle.merge(
                      style: titleStyle,
                      child: title,
                    ),
                    if (subtitle != null)
                      DefaultTextStyle.merge(
                        style: text.bodySmall!.copyWith(
                          color: b.fg3Text,
                          fontSize: 13,
                          height: 18 / 13,
                        ),
                        child: subtitle!,
                      ),
                  ],
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: AppSpace.md),
                DefaultTextStyle.merge(
                  style: text.labelMedium!.copyWith(color: b.fg2),
                  child: trailing!,
                ),
              ],
            ],
          ),
        ),
      ),
    );
    if (onTap == null && onLongPress == null) {
      return content;
    }
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      splashFactory: NoSplash.splashFactory,
      highlightColor: b.surf2,
      child: content,
    );
  }
}
