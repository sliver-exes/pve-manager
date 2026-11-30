import 'package:flutter/material.dart';

import 'package:pve_manager/core/alerts/node_alert_store.dart';
import 'package:pve_manager/core/l10n/l10n_extensions.dart';
import 'package:pve_manager/data/models/pve_node.dart';
import 'package:pve_manager/core/utils/formatters.dart';
import 'package:pve_manager/core/widgets/empty_state.dart';
import 'package:pve_manager/core/widgets/status_pill.dart';
import 'package:pve_manager/core/widgets/usage_line.dart';
import 'package:pve_manager/core/ui/app_section.dart';
import 'package:pve_manager/core/theme/app_tokens.dart';

class NodeGrid extends StatelessWidget {
  const NodeGrid({
    required this.nodes,
    required this.permissionDenied,
    required this.onNodeTap,
    this.serverOrigin,
    this.selectedNodeName,
    super.key,
  });

  final List<PveNode> nodes;
  final bool permissionDenied;
  final ValueChanged<PveNode> onNodeTap;
  final String? selectedNodeName;

  /// Identifies the server for the hardware warning badge.
  final String? serverOrigin;

  @override
  Widget build(BuildContext context) {
    if (permissionDenied) {
      return EmptyState(
        text: context.l10n.noPermission,
        icon: Icons.lock_outline_rounded,
      );
    }

    if (nodes.isEmpty) {
      return EmptyState(text: context.l10n.noNodes, icon: Icons.dns_rounded);
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = nodes.length > 1 && constraints.maxWidth >= 760 ? 2 : 1;
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            mainAxisExtent: 132,
          ),
          itemCount: nodes.length,
          itemBuilder: (context, index) => _NodeCard(
            node: nodes[index],
            serverOrigin: serverOrigin,
            selected: nodes[index].name == selectedNodeName,
            onTap: () => onNodeTap(nodes[index]),
          ),
        );
      },
    );
  }
}

class _NodeCard extends StatelessWidget {
  const _NodeCard({
    required this.node,
    required this.selected,
    required this.onTap,
    this.serverOrigin,
  });

  final String? serverOrigin;
  final PveNode node;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final hasPermission = node.hasDetailPermission;
    final onSurfaceVariant = Theme.of(context).colorScheme.onSurfaceVariant;

    return AppSection(
      color: selected ? Theme.of(context).colorScheme.primary : null,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: hasPermission ? onTap : null,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      node.name,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (serverOrigin != null)
                    ListenableBuilder(
                      listenable: NodeAlertStore.instance,
                      builder: (context, _) {
                        final alerts = NodeAlertStore.instance.alertsFor(
                          serverOrigin!,
                          node.name,
                        );
                        if (alerts.isEmpty) {
                          return const SizedBox.shrink();
                        }
                        final critical = alerts.any((a) => a.isCritical);
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: Icon(
                            critical
                                ? Icons.warning_rounded
                                : Icons.warning_amber_rounded,
                            key: const Key('nodeAlertBadge'),
                            size: AppIconSize.list,
                            color: critical
                                ? Theme.of(context).colorScheme.error
                                : ensureContrast(
                                    AppPalette.warning,
                                    Theme.of(context).colorScheme.surface,
                                  ),
                            semanticLabel: l10n.alertBadgeTooltip,
                          ),
                        );
                      },
                    ),
                  if (hasPermission)
                    StatusPill(status: node.status)
                  else
                    StatusPill(status: 'permissionDenied'),
                  if (hasPermission) ...[
                    const SizedBox(width: 8),
                    Icon(Icons.chevron_right_rounded, color: onSurfaceVariant),
                  ],
                ],
              ),
              const Spacer(),
              UsageLine(
                label: 'CPU',
                value: node.cpu,
                text: hasPermission ? percent(node.cpu) : l10n.noPermission,
              ),
              const SizedBox(height: 8),
              UsageLine(
                label: l10n.memory,
                value: node.memoryRatio,
                text: hasPermission
                    ? '${bytes(node.memoryUsed)} / ${bytes(node.memoryTotal)}'
                    : l10n.noPermission,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
