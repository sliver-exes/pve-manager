import 'package:flutter/material.dart';


import 'package:pve_manager/core/l10n/l10n_extensions.dart';
import 'package:pve_manager/data/models/pve_snapshot.dart';
import 'package:pve_manager/core/ui/app_section.dart';
import 'package:pve_manager/core/theme/app_tokens.dart';

class ClusterSummary extends StatelessWidget {
  const ClusterSummary({required this.snapshot, super.key});

  final PveSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final onlineNodes = snapshot.nodes
        .where((node) => node.status == 'online')
        .length;
    final l10n = context.l10n;

    return AppSection(
      color: Theme.of(context).colorScheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppSectionHeader(
              title: snapshot.clusterName,
              icon: Icons.hub_rounded,
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                _MetricTile(label: l10n.onlineNodes, value: '$onlineNodes'),
                _MetricTile(
                  label: l10n.runningGuests,
                  value: '${snapshot.runningGuests}/${snapshot.totalGuests}',
                ),
                _MetricTile(
                  label: l10n.totalResources,
                  value: '${snapshot.resources.length}',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 132),
      child: IntrinsicWidth(
        child: AppSection(
          padding: const EdgeInsets.all(AppSpace.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: Theme.of(context).textTheme.labelMedium),
              const SizedBox(height: AppSpace.sm),
              Text(
                value,
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
