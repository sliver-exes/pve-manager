import 'package:flutter/material.dart';
import 'package:pve_manager/ui/b_theme_extensions.dart';
import 'package:pve_manager/ui/tokens.dart';

/// Dashboard section title: mono 11 w600 label, count on the right, hairline
/// below. [icon] is kept for source compatibility; the mono label replaces it.
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    required this.title,
    required this.trailing,
    this.icon,
    super.key,
  });

  final IconData? icon;
  final String title;
  final String trailing;

  @override
  Widget build(BuildContext context) {
    final b = context.b;
    final label = Theme.of(context).textTheme.labelSmall?.copyWith(
      color: b.fg3Text,
    );
    return Semantics(
      header: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: b.line)),
        ),
        child: Padding(
          padding: const EdgeInsets.only(bottom: AppSpace.sm),
          child: Row(
            children: [
              Expanded(
                child: Text(title.toUpperCase(), style: label),
              ),
              Text(trailing, style: label),
            ],
          ),
        ),
      ),
    );
  }
}
