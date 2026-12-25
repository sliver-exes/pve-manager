import 'package:flutter/material.dart';
import 'package:pve_manager/core/l10n/l10n_extensions.dart';
import 'package:pve_manager/core/utils/formatters.dart';
import 'package:pve_manager/core/widgets/menu_row.dart';
import 'package:pve_manager/data/models/pve_server_config.dart';
import 'package:pve_manager/ui/b_theme_extensions.dart';
import 'package:pve_manager/ui/tokens.dart';
import 'package:pve_manager/ui/widgets/b_row.dart';

/// What the overflow menu (and the long-press sheet) of a server can do.
enum ServerCardAction { edit, duplicate, delete }

/// One server as a hairline row: name, mono address, account and last login.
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
    final b = context.b;
    final l10n = context.l10n;
    final mono = TextStyle(fontFamily: kMonoFamily, color: b.fg2, fontSize: 12);

    return BRow(
      onTap: isConnecting ? null : onTap,
      onLongPress: onLongPress,
      leading: Icon(Icons.laptop_mac_rounded, color: b.accent),
      title: Text(server.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            server.origin,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: mono,
          ),
          Text(
            server.accountLabel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            softWrap: false,
          ),
          Text(
            l10n.lastLogin(
              timestampFromMilliseconds(l10n, server.lastConnectedAt),
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            softWrap: false,
          ),
        ],
      ),
      trailing: isConnecting
          ? const SizedBox.square(
              dimension: 22,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : onAction == null
          ? null
          : PopupMenuButton<ServerCardAction>(
              key: const Key('serverCardMenu'),
              tooltip: l10n.moreActions,
              padding: EdgeInsets.zero,
              icon: Icon(Icons.more_vert_rounded, color: b.fg2),
              onSelected: onAction,
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: ServerCardAction.edit,
                  child: MenuRow(icon: Icons.edit_rounded, label: l10n.edit),
                ),
                PopupMenuItem(
                  value: ServerCardAction.duplicate,
                  child: MenuRow(icon: Icons.copy_rounded, label: l10n.duplicate),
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
    );
  }
}
