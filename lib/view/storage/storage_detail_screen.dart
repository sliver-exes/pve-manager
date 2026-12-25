import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:pve_manager/core/l10n/l10n_extensions.dart';
import 'package:pve_manager/core/refresh/refresh_scheduler.dart';
import 'package:pve_manager/core/utils/formatters.dart';
import 'package:pve_manager/core/widgets/copyable_text.dart';
import 'package:pve_manager/core/widgets/empty_state.dart';
import 'package:pve_manager/core/widgets/error_state.dart';
import 'package:pve_manager/core/widgets/usage_line.dart';
import 'package:pve_manager/data/models/pve_resource.dart';
import 'package:pve_manager/data/models/pve_storage.dart';
import 'package:pve_manager/data/services/proxmox_client.dart';
import 'package:pve_manager/ui/b_theme_extensions.dart';
import 'package:pve_manager/ui/tokens.dart';
import 'package:pve_manager/ui/widgets/b_app_bar.dart';
import 'package:pve_manager/ui/widgets/b_chip.dart';
import 'package:pve_manager/ui/widgets/b_dialog.dart';
import 'package:pve_manager/ui/widgets/b_row.dart';
import 'package:pve_manager/ui/widgets/b_section.dart';

class StorageDetailScreen extends StatefulWidget {
  const StorageDetailScreen({
    required this.client,
    required this.storage,
    required this.autoRefreshIntervalListenable,
    this.embedded = false,
    super.key,
  });

  final ProxmoxClient client;
  final PveResource storage;
  final ValueListenable<Duration> autoRefreshIntervalListenable;
  final bool embedded;

  @override
  State<StorageDetailScreen> createState() => _StorageDetailScreenState();
}

class _StorageDetailScreenState extends State<StorageDetailScreen> {
  late Future<PveStorageDetail> _detailFuture;
  final Map<_StorageSection, Future<List<PveStorageContent>>> _contentFutures =
      {};
  final Map<_StorageSection, List<PveStorageContent>> _lastContent = {};
  RefreshScheduler? _scheduler;
  PveStorageDetail? _lastDetail;
  _StorageSection _section = _StorageSection.overview;

  /// True while a refresh runs. Only the AppBar button listens, so the tick
  /// does not rebuild the screen.
  final ValueNotifier<bool> _isRefreshing = ValueNotifier<bool>(false);

  /// What the overview last painted. The periodic tick rebuilds only when
  /// the fresh detail differs from it.
  String? _shownFingerprint;

  @override
  void initState() {
    super.initState();
    _detailFuture = _loadDetail().then((d) {
      _shownFingerprint = _fingerprint(d);
      return d;
    });
    widget.autoRefreshIntervalListenable.addListener(_startRefreshTimer);
    _startRefreshTimer();
  }

  @override
  void didUpdateWidget(StorageDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.storage.id != widget.storage.id ||
        oldWidget.storage.node != widget.storage.node ||
        oldWidget.client != widget.client) {
      _contentFutures.clear();
      _lastContent.clear();
      _section = _StorageSection.overview;
      _lastDetail = null;
      _shownFingerprint = null;
      _isRefreshing.value = false;
      _detailFuture = _loadDetail().then((d) {
        _shownFingerprint = _fingerprint(d);
        return d;
      });
    }
    if (oldWidget.autoRefreshIntervalListenable !=
        widget.autoRefreshIntervalListenable) {
      oldWidget.autoRefreshIntervalListenable.removeListener(
        _startRefreshTimer,
      );
      widget.autoRefreshIntervalListenable.addListener(_startRefreshTimer);
      _startRefreshTimer();
    }
  }

  @override
  void dispose() {
    widget.autoRefreshIntervalListenable.removeListener(_startRefreshTimer);
    _scheduler?.stop();
    _isRefreshing.dispose();
    super.dispose();
  }

  void _startRefreshTimer() {
    final scheduler = _scheduler ??= RefreshScheduler(
      interval: () => widget.autoRefreshIntervalListenable.value,
      isVisible: () => mounted && (ModalRoute.of(context)?.isCurrent ?? true),
      onTick: _refresh,
    );
    scheduler.start();
  }

  Future<PveStorageDetail> _loadDetail() async {
    final node = widget.storage.node;
    final name = widget.storage.name;
    final client = widget.client;
    final detail = await client.getNodeStorageDetail(node, name);
    // A slow answer for a storage the user already left must not replace
    // the one now shown.
    if (mounted &&
        widget.storage.node == node &&
        widget.storage.name == name &&
        widget.client == client) {
      _lastDetail = detail;
    }
    return detail;
  }

  Future<List<PveStorageContent>> _loadContent(_StorageSection section) {
    final contentType = section.contentType;
    if (contentType == null) {
      return Future<List<PveStorageContent>>.value(const []);
    }

    final cached = _contentFutures[section];
    if (cached != null) {
      return cached;
    }

    final future = widget.client.getNodeStorageContent(
      widget.storage.node,
      widget.storage.name,
      content: contentType,
    );
    _contentFutures[section] = future;
    unawaited(
      future.then<void>(
        (items) => _lastContent[section] = items,
        onError: (Object _) {},
      ),
    );
    return future;
  }

  /// Returns false when the refresh failed (drives the retry backoff) and
  /// null when it was skipped because a load is already running.
  /// The periodic tick only refreshes the overview; listing a storage's
  /// volumes is heavy, so [content] is set by the user's own refresh.
  Future<bool?> _refresh({bool content = false}) async {
    if (_isRefreshing.value) {
      return null;
    }

    _isRefreshing.value = true;
    final storage = widget.storage;
    final client = widget.client;
    final detailFuture = _loadDetail();
    final section = _section;
    final reloadContent = content && section.contentType != null;
    if (reloadContent) {
      _contentFutures.remove(section);
    }
    // A manual refresh shows its progress at once; the periodic tick stays
    // silent until the answer differs from what is on screen.
    if (content && mounted) {
      setState(() {
        _detailFuture = detailFuture;
        if (reloadContent) {
          _loadContent(section);
        }
      });
    }

    try {
      final detail = await detailFuture;
      if (reloadContent) {
        await _loadContent(section);
      }
      final fingerprint = _fingerprint(detail);
      final current =
          mounted &&
          widget.storage.node == storage.node &&
          widget.storage.name == storage.name &&
          widget.client == client;
      if (current && (content || fingerprint != _shownFingerprint)) {
        setState(() {
          _detailFuture = detailFuture;
          _shownFingerprint = fingerprint;
        });
      }
      return true;
    } on Object catch (error) {
      // The FutureBuilder only shows an error when there is no detail yet, so
      // tell the user about a failed manual refresh here.
      if (content && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(localizedError(context.l10n, error))),
        );
      }
      return false;
    } finally {
      if (mounted) {
        _isRefreshing.value = false;
      }
    }
  }

  static String _fingerprint(PveStorageDetail d) {
    final s = d.status;
    return [
      s.used,
      s.total,
      s.available,
      s.active,
      s.enabled,
      s.shared,
      d.type,
      d.config?.path,
      d.config?.nodes.join(','),
      d.contentTypes.join(','),
    ].join('|');
  }

  void _selectSection(_StorageSection section) {
    if (_section == section) {
      return;
    }
    setState(() {
      _section = section;
      if (section.contentType != null) {
        _loadContent(section);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return Scaffold(
      appBar: BAppBar(
        automaticallyImplyLeading: !widget.embedded,
        compact: widget.embedded,
        title: Text(widget.storage.name),
        actions: [
          ValueListenableBuilder<bool>(
            valueListenable: _isRefreshing,
            builder: (context, refreshing, _) => IconButton(
              tooltip: l10n.refresh,
              onPressed: refreshing
                  ? null
                  : () => unawaited(_refresh(content: true)),
              icon: const Icon(Icons.refresh_rounded),
            ),
          ),
        ],
      ),
      body: FutureBuilder<PveStorageDetail>(
        future: _detailFuture,
        builder: (context, snapshot) {
          final detail = snapshot.data ?? _lastDetail;
          if (snapshot.connectionState == ConnectionState.waiting &&
              detail == null) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError && detail == null) {
            return ErrorState(
              message: localizedError(l10n, snapshot.error!),
              onRetry: () => unawaited(_refresh(content: true)),
            );
          }
          if (detail == null) {
            return ErrorState(
              message: l10n.noData,
              onRetry: () => unawaited(_refresh(content: true)),
            );
          }

          return LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 760;
              if (wide) {
                return Row(
                  children: [
                    SizedBox(
                      width: 196,
                      child: _buildSectionNavigation(context),
                    ),
                    VerticalDivider(width: 1, color: context.b.line),
                    Expanded(child: _buildSectionContent(context, detail)),
                  ],
                );
              }

              return Column(
                children: [
                  _buildMobileSectionPicker(context),
                  Expanded(child: _buildSectionContent(context, detail)),
                ],
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildSectionNavigation(BuildContext context) {
    final b = context.b;
    return ColoredBox(
      color: b.surf,
      child: ListView(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.md),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.lg,
              AppSpace.xs,
              AppSpace.md,
              AppSpace.md,
            ),
            child: Text(
              widget.storage.name,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontFamily: kMonoFamily,
              ),
            ),
          ),
          for (final section in _StorageSection.values)
            BRow(
              selected: section == _section,
              divider: false,
              leading: Icon(section.icon),
              title: Text(_sectionLabel(context, section)),
              onTap: () => _selectSection(section),
            ),
        ],
      ),
    );
  }

  Widget _buildMobileSectionPicker(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.lg,
        AppSpace.md,
        AppSpace.lg,
        AppSpace.xs,
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.md),
        onTap: () => unawaited(_showMobileSectionPicker(context)),
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: context.l10n.storageContent,
            filled: true,
            fillColor: colorScheme.surfaceContainer,
            suffixIcon: const Icon(Icons.expand_more_rounded),
          ),
          child: Text(_sectionLabel(context, _section)),
        ),
      ),
    );
  }

  Future<void> _showMobileSectionPicker(BuildContext context) async {
    final selected = await showBDialog<_StorageSection>(
      context: context,
      builder: (dialogContext) {
        return BDialog(
          title: Text(context.l10n.storageContent),
          content: RadioGroup<_StorageSection>(
            groupValue: _section,
            onChanged: (value) {
              if (value != null) {
                Navigator.of(dialogContext).pop(value);
              }
            },
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final section in _StorageSection.values)
                  RadioListTile<_StorageSection>(
                    value: section,
                    title: Text(_sectionLabel(context, section)),
                    contentPadding: EdgeInsets.zero,
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(context.l10n.cancel),
            ),
          ],
        );
      },
    );

    if (selected != null && mounted) {
      _selectSection(selected);
    }
  }

  Widget _buildSectionContent(BuildContext context, PveStorageDetail detail) {
    final section = _section;
    if (section == _StorageSection.overview) {
      return _buildOverview(context, detail);
    }
    if (section.contentType == null) {
      return EmptyState(
        text: context.l10n.storageSectionUnsupported,
        icon: Icons.block_rounded,
      );
    }

    return FutureBuilder<List<PveStorageContent>>(
      future: _loadContent(section),
      builder: (context, snapshot) {
        // A failed refresh keeps the rows that were already loaded.
        final content = snapshot.data ?? _lastContent[section];
        final waiting = snapshot.connectionState == ConnectionState.waiting;
        if (content == null) {
          if (snapshot.hasError && !waiting) {
            return ErrorState(
              message: localizedError(context.l10n, snapshot.error!),
              onRetry: () {
                setState(() {
                  _contentFutures.remove(section);
                });
              },
            );
          }
          return const Center(child: CircularProgressIndicator());
        }
        if (content.isEmpty) {
          return EmptyState(
            text: context.l10n.storageNoContent,
            icon: Icons.folder_open_rounded,
          );
        }
        return _buildContentList(
          context,
          content,
          error: waiting ? null : snapshot.error,
        );
      },
    );
  }

  Widget _buildOverview(BuildContext context, PveStorageDetail detail) {
    final l10n = context.l10n;
    final status = detail.status;
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(child: BSectionHeader(l10n.storageOverview)),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.lg,
            AppSpace.md,
            AppSpace.lg,
            AppSpace.md,
          ),
          sliver: SliverList.list(
            children: [
              UsageLine(
                label: l10n.storageCapacity,
                value: status.usedFraction,
                text: '${bytes(status.used)} / ${bytes(status.total)}',
              ),
              const SizedBox(height: AppSpace.md),
              _StorageInfoRow(
                label: l10n.storageAvailable,
                value: bytes(status.available),
              ),
              _StorageInfoRow(
                label: l10n.storageBackendType,
                value: detail.type,
              ),
              _StorageInfoRow(
                label: l10n.storageStatus,
                value: status.active ? l10n.online : l10n.disconnected,
              ),
              _StorageInfoRow(
                label: l10n.storageEnabled,
                value: status.enabled ? l10n.yes : l10n.no,
              ),
              _StorageInfoRow(
                label: l10n.storageShared,
                value: status.shared ? l10n.yes : l10n.no,
              ),
              if (detail.config?.path != null)
                _StorageInfoRow(
                  label: l10n.storagePath,
                  value: detail.config!.path!,
                  mono: true,
                ),
              if (detail.config?.nodes.isNotEmpty == true)
                _StorageInfoRow(
                  label: l10n.nodes,
                  value: detail.config!.nodes.join(', '),
                ),
            ],
          ),
        ),
        SliverToBoxAdapter(child: BSectionHeader(l10n.storageContent)),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            AppSpace.lg,
            AppSpace.md,
            AppSpace.lg,
            AppSpace.lg + MediaQuery.viewPaddingOf(context).bottom,
          ),
          sliver: SliverToBoxAdapter(
            child: detail.contentTypes.isEmpty
                ? Text(l10n.noData)
                : Wrap(
                    spacing: AppSpace.sm,
                    runSpacing: AppSpace.sm,
                    children: [
                      for (final type in detail.contentTypes)
                        BChip(label: _contentTypeLabel(context, type)),
                    ],
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildContentList(
    BuildContext context,
    List<PveStorageContent> content, {
    Object? error,
  }) {
    final l10n = context.l10n;
    final b = context.b;
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: BSectionHeader(_sectionLabel(context, _section)),
        ),
        if (error != null)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.lg),
              child: Text(
                localizedError(l10n, error),
                style: TextStyle(color: b.p.bad),
              ),
            ),
          ),
        SliverList.builder(
          itemCount: content.length,
          itemBuilder: (context, index) {
            final item = content[index];
            final details = <String>[
              if (item.format != '-') item.format,
              bytes(item.size),
              if (item.vmid != null) '${l10n.storageVmid}: ${item.vmid}',
              if (item.createdAt != null) timestamp(item.createdAt!),
            ];
            return BRow(
              mono: true,
              leading: Icon(_contentTypeIcon(item.contentType)),
              title: Text(
                item.volumeId,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: details.isEmpty ? null : Text(details.join(' · ')),
              trailing: item.used > 0 ? Text(bytes(item.used)) : null,
            );
          },
        ),
        SliverToBoxAdapter(
          child: SizedBox(height: MediaQuery.viewPaddingOf(context).bottom),
        ),
      ],
    );
  }

  String _sectionLabel(BuildContext context, _StorageSection section) {
    final l10n = context.l10n;
    return switch (section) {
      _StorageSection.overview => l10n.storageOverview,
      _StorageSection.backups => l10n.storageBackups,
      _StorageSection.vmDisks => l10n.storageVmDisks,
      _StorageSection.ctVolumes => l10n.storageCtVolumes,
      _StorageSection.isoImages => l10n.storageIsoImages,
      _StorageSection.ctTemplates => l10n.storageCtTemplates,
      _StorageSection.snippets => l10n.storageSnippets,
      _StorageSection.import => l10n.storageImport,
      _StorageSection.permissions => l10n.storagePermissions,
    };
  }

  String _contentTypeLabel(BuildContext context, String type) {
    return switch (type) {
      'backup' => context.l10n.storageBackups,
      'images' => context.l10n.storageVmDisks,
      'rootdir' => context.l10n.storageCtVolumes,
      'iso' => context.l10n.storageIsoImages,
      'vztmpl' => context.l10n.storageCtTemplates,
      'snippets' => context.l10n.storageSnippets,
      'import' => context.l10n.storageImport,
      _ => type,
    };
  }

  IconData _contentTypeIcon(String type) {
    return switch (type) {
      'backup' => Icons.backup_rounded,
      'images' => Icons.storage_rounded,
      'rootdir' => Icons.inventory_2_rounded,
      'iso' => Icons.album_rounded,
      'vztmpl' => Icons.description_rounded,
      'snippets' => Icons.code_rounded,
      _ => Icons.insert_drive_file_rounded,
    };
  }
}

enum _StorageSection {
  overview(null, Icons.dashboard_rounded),
  backups('backup', Icons.backup_rounded),
  vmDisks('images', Icons.storage_rounded),
  ctVolumes('rootdir', Icons.inventory_2_rounded),
  isoImages('iso', Icons.album_rounded),
  ctTemplates('vztmpl', Icons.description_rounded),
  snippets('snippets', Icons.code_rounded),
  import('import', Icons.file_download_rounded),
  permissions(null, Icons.lock_outline_rounded);

  const _StorageSection(this.contentType, this.icon);

  final String? contentType;
  final IconData icon;
}

class _StorageInfoRow extends StatelessWidget {
  const _StorageInfoRow({
    required this.label,
    required this.value,
    this.mono = false,
  });

  final String label;
  final String value;
  final bool mono;

  @override
  Widget build(BuildContext context) {
    final b = context.b;
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(label, style: text.bodyMedium?.copyWith(color: b.fg2)),
          ),
          const SizedBox(width: AppSpace.lg),
          Flexible(
            child: CopyableText(
              value,
              textAlign: TextAlign.right,
              style: text.bodyMedium?.copyWith(
                color: b.fg,
                fontWeight: FontWeight.w600,
                fontFamily: mono ? kMonoFamily : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
