import 'package:flutter/material.dart';
import 'package:pve_manager/core/l10n/l10n_extensions.dart';
import 'package:pve_manager/core/utils/formatters.dart';
import 'package:pve_manager/core/widgets/empty_state.dart';
import 'package:pve_manager/core/widgets/usage_line.dart';
import 'package:pve_manager/data/models/pve_resource.dart';
import 'package:pve_manager/ui/b_theme_extensions.dart';
import 'package:pve_manager/ui/tokens.dart' as ui;

class StorageList extends StatelessWidget {
  const StorageList({
    required this.storages,
    required this.permissionDenied,
    this.onStorageTap,
    this.selectedStorageId,
    super.key,
  });

  final List<PveResource> storages;
  final bool permissionDenied;
  final ValueChanged<PveResource>? onStorageTap;
  final String? selectedStorageId;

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

    if (storages.isEmpty) {
      return SliverToBoxAdapter(
        child: EmptyState(
          text: context.l10n.noStorage,
          icon: Icons.storage_rounded,
        ),
      );
    }

    return SliverList.builder(
      itemCount: storages.length,
      itemBuilder: (context, index) {
        final storage = storages[index];
        return _StorageRow(
          storage: storage,
          selected: storage.id == selectedStorageId,
          onTap: onStorageTap == null ? null : () => onStorageTap!(storage),
        );
      },
    );
  }
}

/// One storage as a hairline row: name, node, capacity bar.
class _StorageRow extends StatelessWidget {
  const _StorageRow({
    required this.storage,
    required this.selected,
    required this.onTap,
  });

  final PveResource storage;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final b = context.b;
    final theme = Theme.of(context);
    return Semantics(
      selected: selected ? true : null,
      child: InkWell(
        onTap: onTap,
        splashFactory: NoSplash.splashFactory,
        highlightColor: b.surf2,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: selected ? b.accentSoft : null,
            border: Border(bottom: BorderSide(color: b.line)),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: ui.AppSpace.md,
              vertical: ui.AppSpace.md,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.storage_rounded, color: b.fg2),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        storage.name,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontFamily: ui.kMonoFamily,
                          fontWeight: FontWeight.w500,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(
                      storage.node,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: b.fg3Text,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(Icons.chevron_right_rounded, color: b.fg3Text),
                  ],
                ),
                const SizedBox(height: 8),
                UsageLine(
                  label: context.l10n.capacity,
                  value: storage.diskRatio,
                  text:
                      '${bytes(storage.diskUsed)} / ${bytes(storage.diskTotal)}',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
