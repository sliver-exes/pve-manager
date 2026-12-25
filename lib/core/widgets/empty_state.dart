import 'package:flutter/material.dart';
import 'package:pve_manager/core/theme/app_tokens.dart';
import 'package:pve_manager/ui/b_theme_extensions.dart';
import 'package:pve_manager/ui/widgets/b_section.dart';

/// Empty list placeholder: a flat panel with a 36 dp icon and a line of text.
class EmptyState extends StatelessWidget {
  const EmptyState({
    required this.text,
    this.icon = Icons.inbox_rounded,
    super.key,
  });

  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final b = context.b;
    return SizedBox(
      width: double.infinity,
      child: BPanel(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: AppIconSize.empty, color: b.fg3),
              const SizedBox(height: AppSpace.sm),
              Text(
                text,
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: b.fg2),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
