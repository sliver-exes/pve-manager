import 'package:flutter/material.dart';

import 'package:pve_manager/ui/b_theme_extensions.dart';
import 'package:pve_manager/ui/tokens.dart';

/// Section title: mono 11 w600 +0.04em, optional trailing widget, hairline
/// below.
class BSectionHeader extends StatelessWidget {
  const BSectionHeader(this.title, {super.key, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final b = context.b;
    return Semantics(
      header: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: b.line)),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.lg,
            AppSpace.lg,
            AppSpace.lg,
            AppSpace.sm,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: b.fg3Text,
                  ),
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: AppSpace.sm),
                trailing!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// A panel: surface fill, 1 px hairline border, 8 dp radius, no shadow.
class BPanel extends StatelessWidget {
  const BPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpace.lg),
    this.margin,
    this.color,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;

  /// Status tint mixed over the fill.
  final Color? color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final b = context.b;
    final radius = BorderRadius.circular(AppRadius.card);
    final fill = color == null
        ? b.surf
        : Color.alphaBlend(color!.withValues(alpha: 0.12), b.surf);
    final border = color == null
        ? b.line
        : Color.alphaBlend(color!.withValues(alpha: 0.4), b.line);
    Widget body = Padding(padding: padding, child: child);
    if (onTap != null) {
      body = Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          splashFactory: NoSplash.splashFactory,
          highlightColor: b.surf2,
          child: body,
        ),
      );
    } else {
      // An ink surface between the panel fill and any ListTile or InkWell
      // inside, so their highlights are not painted under the fill.
      body = Material(type: MaterialType.transparency, child: body);
    }
    return Padding(
      padding: margin ?? EdgeInsets.zero,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: fill,
          borderRadius: radius,
          border: Border.all(color: border),
        ),
        child: body,
      ),
    );
  }
}
