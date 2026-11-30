import 'package:flutter/material.dart';
import 'package:pve_manager/core/l10n/l10n_extensions.dart';
import 'package:pve_manager/core/ui/app_section.dart';
import 'package:pve_manager/core/utils/formatters.dart';
import 'package:pve_manager/core/widgets/menu_row.dart';
import 'package:pve_manager/data/models/pve_server_config.dart';

/// What the overflow menu (and the long-press sheet) of a server can do.
enum ServerCardAction { edit, duplicate, delete }

class ServerCard extends StatelessWidget {
  const ServerCard({
    required this.server,
    required this.isConnecting,
    required this.onTap,
    required this.onLongPress,
    this.onAction,
    super.key,
  });

  final PveServerConfig server;
  final bool isConnecting;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  /// Shows a trailing overflow menu when set; long press stays a shortcut.
  final ValueChanged<ServerCardAction>? onAction;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;
    final cardTextColor = colorScheme.onSurface.withValues(alpha: 0.86);
    final accentColor = colorScheme.primary.withValues(alpha: 0.88);

    return AppSection(
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: isConnecting ? null : onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          child: Stack(
            alignment: Alignment.centerRight,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.laptop_mac_rounded,
                        color: accentColor,
                        size: 30,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          server.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.headlineSmall?.copyWith(
                            color: accentColor,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      if (onAction != null)
                        PopupMenuButton<ServerCardAction>(
                          key: const Key('serverCardMenu'),
                          tooltip: l10n.moreActions,
                          padding: EdgeInsets.zero,
                          icon: Icon(
                            Icons.more_vert_rounded,
                            color: accentColor,
                          ),
                          onSelected: onAction,
                          itemBuilder: (context) => [
                            PopupMenuItem(
                              value: ServerCardAction.edit,
                              child: MenuRow(
                                icon: Icons.edit_rounded,
                                label: l10n.edit,
                              ),
                            ),
                            PopupMenuItem(
                              value: ServerCardAction.duplicate,
                              child: MenuRow(
                                icon: Icons.copy_rounded,
                                label: l10n.duplicate,
                              ),
                            ),
                            PopupMenuItem(
                              value: ServerCardAction.delete,
                              child: MenuRow(
                                icon: Icons.delete_outline_rounded,
                                label: l10n.delete,
                                destructive: true,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    server.origin,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleMedium?.copyWith(
                      color: cardTextColor,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Padding(
                    padding: EdgeInsets.only(right: isConnecting ? 36 : 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          server.accountLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          softWrap: false,
                          style: textTheme.titleSmall?.copyWith(
                            color: cardTextColor,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          l10n.lastLogin(
                            timestampFromMilliseconds(
                              l10n,
                              server.lastConnectedAt,
                            ),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          softWrap: false,
                          style: textTheme.titleSmall?.copyWith(
                            color: cardTextColor,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (isConnecting)
                const SizedBox.square(
                  dimension: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
