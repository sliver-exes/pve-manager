import 'package:flutter/material.dart';
import 'package:pve_manager/core/alerts/node_alert_store.dart';
import 'package:pve_manager/core/l10n/l10n_extensions.dart';
import 'package:pve_manager/core/theme/app_tokens.dart';
import 'package:pve_manager/core/utils/formatters.dart';
import 'package:pve_manager/core/widgets/empty_state.dart';
import 'package:pve_manager/core/widgets/status_pill.dart';
import 'package:pve_manager/core/widgets/usage_line.dart';
import 'package:pve_manager/data/models/pve_node.dart';
import 'package:pve_manager/ui/b_theme_extensions.dart';
import 'package:pve_manager/ui/tokens.dart' as ui;
import 'package:pve_manager/ui/widgets/b_section.dart';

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

  /// Rows of the sliver grid: two columns from 760 dp, one below.
  static const double _wideBreakpoint = 760;
  static const double _cardExtent = 132;

  @override
  Widget build(BuildContext context) {
    if (permissionDenied) {
      return SliverToBoxAdapter(
        child: EmptyState(
          text: context.l10n.noPermission,
          icon: Icons.lock_outline_rounded,
        ),
      );
    }

    if (nodes.isEmpty) {
      return SliverToBoxAdapter(
        child: EmptyState(text: context.l10n.noNodes, icon: Icons.dns_rounded),
      );
    }

    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final columns =
            nodes.length > 1 && constraints.crossAxisExtent >= _wideBreakpoint
            ? 2
            : 1;
        // Larger text needs a taller card; the scale is read once per build.
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        return SliverGrid.builder(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            mainAxisExtent: _cardExtent * (scale < 1 ? 1 : scale),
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
    final b = context.b;
    final theme = Theme.of(context);

    return Semantics(
      selected: selected ? true : null,
      child: BPanel(
        color: selected ? b.accent : null,
        padding: const EdgeInsets.all(AppSpace.md),
        onTap: hasPermission ? onTap : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    node.name,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontFamily: ui.kMonoFamily,
                      fontWeight: FontWeight.w600,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (serverOrigin != null)
                  _AlertBadge(serverOrigin: serverOrigin!, node: node.name),
                StatusPill(
                  status: hasPermission ? node.status : 'permissionDenied',
                ),
                if (hasPermission) ...[
                  const SizedBox(width: 8),
                  Icon(Icons.chevron_right_rounded, color: b.fg3Text),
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
    );
  }
}

/// Hardware warning icon; listens to the alert store on its own so an alert
/// change repaints the badge, not the card.
class _AlertBadge extends StatelessWidget {
  const _AlertBadge({required this.serverOrigin, required this.node});

  final String serverOrigin;
  final String node;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: NodeAlertStore.instance,
      builder: (context, _) {
        final alerts = NodeAlertStore.instance.alertsFor(serverOrigin, node);
        if (alerts.isEmpty) {
          return const SizedBox.shrink();
        }
        final scheme = Theme.of(context).colorScheme;
        final critical = alerts.any((a) => a.isCritical);
        return Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Icon(
            critical ? Icons.warning_rounded : Icons.warning_amber_rounded,
            key: const Key('nodeAlertBadge'),
            size: AppIconSize.list,
            color: critical
                ? scheme.error
                : ensureContrast(AppPalette.warning, scheme.surface),
            semanticLabel: context.l10n.alertBadgeTooltip,
          ),
        );
      },
    );
  }
}
