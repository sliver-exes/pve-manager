import 'package:flutter/material.dart';

import 'package:pve_manager/core/theme/app_tokens.dart';
import 'package:pve_manager/ui/widgets/b_section.dart';

class InlineMessage extends StatelessWidget {
  const InlineMessage({
    required this.icon,
    required this.text,
    required this.color,
    super.key,
  });

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: BPanel(
        color: color,
        padding: const EdgeInsets.all(AppSpace.md),
        child: Row(
          children: [
            Icon(
              icon,
              color: ensureContrast(
                color,
                Theme.of(context).colorScheme.surface,
              ),
            ),
            const SizedBox(width: AppSpace.sm),
            Expanded(child: Text(text)),
          ],
        ),
      ),
    );
  }
}
