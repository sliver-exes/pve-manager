import 'package:flutter/material.dart';

import 'package:pve_manager/core/theme/app_tokens.dart';

/// Label with a leading 18 dp icon, for [PopupMenuItem] children.
class MenuRow extends StatelessWidget {
  const MenuRow({
    required this.icon,
    required this.label,
    this.destructive = false,
    super.key,
  });

  final IconData icon;
  final String label;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = destructive ? scheme.error : scheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: AppIconSize.menu, color: color),
        const SizedBox(width: AppSpace.md),
        Flexible(
          child: Text(
            label,
            style: destructive ? TextStyle(color: scheme.error) : null,
          ),
        ),
      ],
    );
  }
}
