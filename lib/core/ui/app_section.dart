import 'package:flutter/material.dart';

import 'package:pve_manager/core/theme/app_tokens.dart';
import 'package:pve_manager/core/ui/glass_card.dart';

export 'package:pve_manager/core/ui/glass_card.dart' show lightHaptic;

/// Header of a section: leading icon, title, optional trailing widget.
/// The one title style used by every box in the app.
class AppSectionHeader extends StatelessWidget {
  const AppSectionHeader({
    required this.title,
    this.icon,
    this.trailing,
    super.key,
  });

  final String title;
  final IconData? icon;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        if (icon != null) ...[
          Icon(icon, size: AppIconSize.list, color: theme.colorScheme.primary),
          const SizedBox(width: AppSpace.sm),
        ],
        Expanded(
          child: Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: AppSpace.sm),
          trailing!,
        ],
      ],
    );
  }
}

/// The single box used on every screen: same fill, border, radius and
/// padding, always as wide as its parent.
///
/// With a [title] it lays out header, 12 dp gap and [child], padded 16 dp.
/// Without one it is a bare card (for rows that bring their own padding);
/// pass [padding] to add some.
class AppSection extends StatelessWidget {
  const AppSection({
    required this.child,
    this.title,
    this.icon,
    this.trailing,
    this.padding,
    this.margin,
    this.color,
    this.onTap,
    this.onLongPress,
    this.clipBehavior = Clip.antiAlias,
    super.key,
  });

  final Clip clipBehavior;
  final Widget child;
  final String? title;
  final IconData? icon;
  final Widget? trailing;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;

  /// Status tint (for example for an alert box).
  final Color? color;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final body = title == null
        ? child
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              AppSectionHeader(title: title!, icon: icon, trailing: trailing),
              const SizedBox(height: AppSpace.md),
              child,
            ],
          );
    return SizedBox(
      width: double.infinity,
      child: GlassCard(
        margin: margin,
        color: color,
        onTap: onTap,
        onLongPress: onLongPress,
        clipBehavior: clipBehavior,
        padding:
            padding ??
            (title == null ? null : const EdgeInsets.all(AppSpace.lg)),
        child: body,
      ),
    );
  }
}
