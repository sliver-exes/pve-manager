import 'package:flutter/material.dart';

import 'package:pve_manager/core/l10n/l10n_extensions.dart';
import 'package:pve_manager/core/utils/formatters.dart';
import 'package:pve_manager/data/repositories/snapshot_cache.dart';
import 'package:pve_manager/ui/widgets/b_row.dart';

/// Shows how much offline data is kept and clears it.
class CacheSettingsSection extends StatefulWidget {
  const CacheSettingsSection({super.key});

  @override
  State<CacheSettingsSection> createState() => _CacheSettingsSectionState();
}

class _CacheSettingsSectionState extends State<CacheSettingsSection> {
  int? _size;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    try {
      final size = await SnapshotCache.instance.sizeBytes();
      if (mounted) {
        setState(() => _size = size);
      }
    } on Object {
      // Size stays unknown.
    }
  }

  Future<void> _clear() async {
    String message;
    try {
      await SnapshotCache.instance.clearAll();
      await _refresh();
      if (!mounted) {
        return;
      }
      message = context.l10n.cacheCleared;
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      message = localizedError(context.l10n, error);
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final size = _size;
    return BRow(
      key: const Key('cacheRow'),
      leading: const Icon(Icons.cloud_download_rounded),
      title: Text(l10n.offlineCache),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(size == null ? '-' : bytes(size)),
          TextButton.icon(
            key: const Key('clearCache'),
            onPressed: size == null || size == 0 ? null : _clear,
            icon: const Icon(Icons.delete_sweep_rounded),
            label: Text(l10n.clearCache),
          ),
        ],
      ),
    );
  }
}
