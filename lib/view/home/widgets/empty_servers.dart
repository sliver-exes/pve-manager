import 'package:flutter/material.dart';

import 'package:pve_manager/core/l10n/l10n_extensions.dart';
import 'package:pve_manager/ui/b_theme_extensions.dart';
import 'package:pve_manager/ui/tokens.dart';
import 'package:pve_manager/ui/widgets/b_button.dart';

class EmptyServers extends StatelessWidget {
  const EmptyServers({required this.onAdd, super.key});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final b = context.b;
    final text = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.all(AppSpace.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.dns_rounded, size: 36, color: b.accent),
          const SizedBox(height: AppSpace.md),
          Text(
            l10n.noServers,
            style: text.titleMedium?.copyWith(color: b.fg),
          ),
          const SizedBox(height: AppSpace.sm),
          Text(
            l10n.emptyServersHint,
            textAlign: TextAlign.center,
            style: text.bodyMedium?.copyWith(color: b.fg2),
          ),
          const SizedBox(height: AppSpace.lg),
          BButton(
            onPressed: onAdd,
            icon: Icons.add_rounded,
            label: l10n.addServer,
          ),
        ],
      ),
    );
  }
}
