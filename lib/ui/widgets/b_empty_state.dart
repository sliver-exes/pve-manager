import 'package:flutter/material.dart';

import 'package:pve_manager/ui/b_theme_extensions.dart';
import 'package:pve_manager/ui/tokens.dart';

/// Centred empty or error placeholder: 36 dp icon, text, optional action.
class BEmptyState extends StatelessWidget {
  const BEmptyState({
    super.key,
    required this.text,
    this.icon = Icons.inbox_rounded,
    this.action,
    this.iconColor,
  });

  final String text;
  final IconData icon;
  final Widget? action;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final b = context.b;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 36, color: iconColor ?? b.fg3),
            const SizedBox(height: AppSpace.md),
            Text(
              text,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: b.fg2,
              ),
            ),
            if (action != null) ...[
              const SizedBox(height: AppSpace.lg),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}
