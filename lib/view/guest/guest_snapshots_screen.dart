import 'dart:async';

import 'package:flutter/material.dart';
import 'package:pve_manager/core/l10n/l10n_extensions.dart';
import 'package:pve_manager/core/utils/formatters.dart';
import 'package:pve_manager/core/widgets/error_state.dart';
import 'package:pve_manager/core/widgets/menu_row.dart';
import 'package:pve_manager/data/models/guest_snapshot.dart';
import 'package:pve_manager/data/models/pve_resource.dart';
import 'package:pve_manager/data/services/proxmox_api_exception.dart';
import 'package:pve_manager/data/services/proxmox_client.dart';
import 'package:pve_manager/ui/b_theme_extensions.dart';
import 'package:pve_manager/ui/tokens.dart';
import 'package:pve_manager/ui/widgets/b_app_bar.dart';
import 'package:pve_manager/ui/widgets/b_button.dart';
import 'package:pve_manager/ui/widgets/b_dialog.dart';
import 'package:pve_manager/ui/widgets/b_progress.dart';
import 'package:pve_manager/ui/widgets/b_row.dart';
import 'package:pve_manager/ui/widgets/b_section.dart';

/// True when the server refused the request for lack of permission.
bool isPermissionError(Object error) =>
    error is ProxmoxApiException &&
    error.code == ProxmoxErrorCode.requestFailed &&
    (error.values['statusCode'] == 403 || error.values['statusCode'] == 401);

class GuestSnapshotsScreen extends StatefulWidget {
  const GuestSnapshotsScreen({
    super.key,
    required this.client,
    required this.guest,
    this.pollInterval = const Duration(seconds: 2),
  });

  final ProxmoxClient client;
  final PveResource guest;
  final Duration pollInterval;

  @override
  State<GuestSnapshotsScreen> createState() => _GuestSnapshotsScreenState();
}

class _GuestSnapshotsScreenState extends State<GuestSnapshotsScreen> {
  List<GuestSnapshotEntry>? _entries;
  Object? _loadError;
  var _loading = true;
  var _busy = false;
  // Memoised from _entries in _load, not computed per build.
  var _hasReal = false;
  String? _taskMessage;
  var _taskFailed = false;

  bool get _isQemu => widget.guest.type == 'qemu';

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  int _loadGeneration = 0;

  Future<void> _load() async {
    final generation = ++_loadGeneration;
    setState(() => _loading = true);
    try {
      final entries = await widget.client.getGuestSnapshots(widget.guest);
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _entries = entries;
        _hasReal = entries.any((e) => !e.isCurrent);
        _loadError = null;
        _loading = false;
      });
    } on Object catch (error) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _loadError = error;
        _loading = false;
      });
      if (_entries != null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(_errorText(error))));
      }
    }
  }

  String _errorText(Object error) => isPermissionError(error)
      ? context.l10n.snapshotNoPermission
      : localizedError(context.l10n, error);

  /// Starts a snapshot task, follows it to the end, shows the result and
  /// refreshes the list.
  Future<void> _runTask(Future<String> Function() start) async {
    final l10n = context.l10n;
    setState(() {
      _busy = true;
      _taskFailed = false;
      _taskMessage = l10n.snapshotTaskRunning;
    });
    try {
      final upid = await start();
      final status = await widget.client.waitForTask(
        widget.guest.node,
        upid,
        interval: widget.pollInterval,
        isCancelled: () => !mounted,
      );
      if (!mounted) return;
      setState(() {
        if (status.isRunning) {
          _taskMessage = l10n.snapshotTaskTimeout;
        } else if (status.isOk) {
          _taskMessage = l10n.snapshotTaskDone;
        } else {
          _taskFailed = true;
          _taskMessage = l10n.snapshotTaskFailed(status.exitStatus ?? '-');
        }
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _taskFailed = true;
        _taskMessage = _errorText(error);
      });
    }
    if (!mounted) return;
    setState(() => _busy = false);
    await _load();
  }

  Future<void> _create() async {
    final result = await showBDialog<_NewSnapshot>(
      context: context,
      builder: (_) => _CreateDialog(isQemu: _isQemu),
    );
    if (result == null || !mounted) return;
    await _runTask(
      () => widget.client.createGuestSnapshot(
        widget.guest,
        name: result.name,
        description: result.description,
        includeRam: result.includeRam,
      ),
    );
  }

  Future<void> _rollback(GuestSnapshotEntry entry) async {
    final ok = await showBDialog<bool>(
      context: context,
      builder: (_) => _RollbackDialog(name: entry.name),
    );
    if (ok != true || !mounted) return;
    await _runTask(
      () => widget.client.rollbackGuestSnapshot(widget.guest, entry.name),
    );
  }

  Future<void> _editDescription(GuestSnapshotEntry entry) async {
    final l10n = context.l10n;
    final result = await showBDialog<String>(
      context: context,
      builder: (_) => _DescriptionDialog(initial: entry.description),
    );
    if (result == null || result == entry.description || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.client.updateSnapshotDescription(
        widget.guest,
        entry.name,
        result,
      );
      if (!mounted) return;
      setState(() {
        _taskFailed = false;
        _taskMessage = l10n.snapshotDescriptionSaved;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _taskFailed = true;
        _taskMessage = _errorText(error);
      });
    }
    if (!mounted) return;
    setState(() => _busy = false);
    await _load();
  }

  Future<void> _delete(GuestSnapshotEntry entry) async {
    final l10n = context.l10n;
    final ok = await showBDialog<bool>(
      context: context,
      builder: (context) => BDialog(
        title: Text(l10n.snapshotDeleteTitle(entry.name)),
        content: Text(l10n.snapshotDeleteWarning),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          BButton(
            destructive: true,
            onPressed: () => Navigator.of(context).pop(true),
            label: l10n.delete,
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _runTask(
      () => widget.client.deleteGuestSnapshot(widget.guest, entry.name),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: BAppBar(
        title: Text('${l10n.snapshots} - ${widget.guest.name}'),
        actions: [
          IconButton(
            tooltip: l10n.refresh,
            onPressed: _busy || _loading ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          if (_busy) const BProgress.indeterminate(height: 2),
          if (_taskMessage != null)
            // Announced when it appears or changes: running, done, failed.
            Semantics(
              liveRegion: true,
              container: true,
              child: BPanel(
                margin: const EdgeInsets.fromLTRB(
                  AppSpace.lg,
                  AppSpace.md,
                  AppSpace.lg,
                  0,
                ),
                padding: const EdgeInsets.all(AppSpace.md),
                color: _taskFailed ? context.statusColors.bad : null,
                child: Row(
                  children: [
                    Icon(
                      _taskFailed
                          ? Icons.error_outline_rounded
                          : Icons.info_outline_rounded,
                    ),
                    const SizedBox(width: AppSpace.md),
                    Expanded(
                      child: Text(
                        _taskMessage!,
                        key: const Key('snapshotTaskMessage'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Expanded(child: _buildBody(context)),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.lg),
              child: SizedBox(
                width: double.infinity,
                child: BButton(
                  key: const Key('snapshotCreateButton'),
                  onPressed: _busy ? null : _create,
                  icon: Icons.add_a_photo_rounded,
                  label: l10n.createSnapshot,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    final l10n = context.l10n;
    if (_loading && _entries == null) {
      return const Center(
        child: SizedBox(width: 160, child: BProgress.indeterminate()),
      );
    }
    if (_loadError != null && _entries == null) {
      return ErrorState(message: _errorText(_loadError!), onRetry: _load);
    }
    final entries = _entries ?? const <GuestSnapshotEntry>[];
    return RefreshIndicator(
      onRefresh: () async {
        if (!_busy) await _load();
      },
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          if (!_hasReal)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpace.lg),
                child: Center(child: Text(l10n.snapshotsEmpty)),
              ),
            ),
          SliverList.builder(
            itemCount: entries.length,
            itemBuilder: (context, i) => _SnapshotTile(
              entry: entries[i],
              busy: _busy,
              onRollback: () => _rollback(entries[i]),
              onEdit: () => _editDescription(entries[i]),
              onDelete: () => _delete(entries[i]),
            ),
          ),
        ],
      ),
    );
  }
}

class _SnapshotTile extends StatelessWidget {
  const _SnapshotTile({
    required this.entry,
    required this.busy,
    required this.onRollback,
    required this.onEdit,
    required this.onDelete,
  });

  final GuestSnapshotEntry entry;
  final bool busy;
  final VoidCallback onRollback;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (entry.isCurrent) {
      return BRow(
        selected: true,
        leading: const Icon(Icons.my_location_rounded),
        title: Text(l10n.snapshotYouAreHere),
        subtitle: entry.parent == null
            ? null
            : Text(l10n.snapshotParent(entry.parent!)),
      );
    }
    final lines = <String>[
      if (entry.snapTime != null) timestamp(entry.snapTime!),
      if (entry.description.isNotEmpty) entry.description,
      if (entry.parent != null) l10n.snapshotParent(entry.parent!),
      if (entry.hasRam) l10n.snapshotIncludesRam,
    ];
    return BRow(
      leading: const Icon(Icons.photo_camera_back_rounded),
      title: Text(entry.name),
      mono: true,
      subtitle: lines.isEmpty ? null : Text(lines.join('\n')),
      trailing: PopupMenuButton<String>(
        tooltip: '${l10n.moreActions}: ${entry.name}',
        enabled: !busy,
        onSelected: (value) => switch (value) {
          'rollback' => onRollback(),
          'edit' => onEdit(),
          _ => onDelete(),
        },
        itemBuilder: (_) => [
          PopupMenuItem(
            value: 'rollback',
            child: MenuRow(
              icon: Icons.history_rounded,
              label: l10n.snapshotRollback,
            ),
          ),
          PopupMenuItem(
            value: 'edit',
            child: MenuRow(
              icon: Icons.edit_rounded,
              label: l10n.snapshotEditDescription,
            ),
          ),
          PopupMenuItem(
            value: 'delete',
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

class _NewSnapshot {
  const _NewSnapshot(this.name, this.description, this.includeRam);

  final String name;
  final String description;
  final bool includeRam;
}

class _CreateDialog extends StatefulWidget {
  const _CreateDialog({required this.isQemu});

  final bool isQemu;

  @override
  State<_CreateDialog> createState() => _CreateDialogState();
}

class _CreateDialogState extends State<_CreateDialog> {
  final _name = TextEditingController();
  final _description = TextEditingController();
  var _includeRam = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _name.text.trim();
    if (!isValidSnapshotName(name)) {
      setState(() => _error = context.l10n.snapshotNameInvalid);
      return;
    }
    Navigator.of(
      context,
    ).pop(_NewSnapshot(name, _description.text.trim(), _includeRam));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return BDialog(
      title: Text(l10n.createSnapshot),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const Key('snapshotNameField'),
              controller: _name,
              autofocus: true,
              decoration: InputDecoration(
                labelText: l10n.snapshotName,
                errorText: _error,
                errorMaxLines: 3,
              ),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('snapshotDescriptionField'),
              controller: _description,
              decoration: InputDecoration(labelText: l10n.snapshotDescription),
            ),
            if (widget.isQemu)
              SwitchListTile(
                key: const Key('snapshotRamSwitch'),
                secondary: const Icon(Icons.memory_rounded),
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.snapshotIncludeRam),
                value: _includeRam,
                onChanged: (v) => setState(() => _includeRam = v),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        BButton(onPressed: _submit, label: l10n.confirm),
      ],
    );
  }
}

class _RollbackDialog extends StatefulWidget {
  const _RollbackDialog({required this.name});

  final String name;

  @override
  State<_RollbackDialog> createState() => _RollbackDialogState();
}

class _RollbackDialogState extends State<_RollbackDialog> {
  final _typed = TextEditingController();

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return BDialog(
      title: Text(l10n.snapshotRollbackTitle(widget.name)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.snapshotRollbackWarning),
          const SizedBox(height: 12),
          TextField(
            key: const Key('rollbackConfirmField'),
            controller: _typed,
            autofocus: true,
            decoration: InputDecoration(
              labelText: l10n.snapshotTypeToConfirm(widget.name),
            ),
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.cancel),
        ),
        BButton(
          key: const Key('rollbackConfirmButton'),
          destructive: true,
          onPressed: _typed.text == widget.name
              ? () => Navigator.of(context).pop(true)
              : null,
          label: l10n.snapshotRollback,
        ),
      ],
    );
  }
}

class _DescriptionDialog extends StatefulWidget {
  const _DescriptionDialog({required this.initial});

  final String initial;

  @override
  State<_DescriptionDialog> createState() => _DescriptionDialogState();
}

class _DescriptionDialogState extends State<_DescriptionDialog> {
  late final _text = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return BDialog(
      title: Text(l10n.snapshotEditDescription),
      content: TextField(
        key: const Key('snapshotEditDescriptionField'),
        controller: _text,
        autofocus: true,
        maxLines: 3,
        decoration: InputDecoration(labelText: l10n.snapshotDescription),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        BButton(
          key: const Key('snapshotEditDescriptionSave'),
          onPressed: () => Navigator.of(context).pop(_text.text.trim()),
          label: l10n.confirm,
        ),
      ],
    );
  }
}
