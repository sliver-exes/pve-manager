import 'dart:async';

import 'package:flutter/material.dart';

import 'package:pve_manager/core/l10n/l10n_extensions.dart';
import 'package:pve_manager/core/utils/formatters.dart';
import 'package:pve_manager/core/widgets/hold_to_confirm_button.dart';
import 'package:pve_manager/data/models/pve_admin.dart';
import 'package:pve_manager/data/models/pve_resource.dart';
import 'package:pve_manager/data/models/pve_storage.dart';
import 'package:pve_manager/data/services/proxmox_client.dart';
import 'package:pve_manager/ui/widgets/b_dialog.dart';

/// Starts a server task with [start], follows it to the end and reports the
/// result in a snack bar. Returns true when the task finished successfully.
Future<bool> runTaskWithFeedback(
  BuildContext context,
  ProxmoxClient client,
  String node,
  Future<String> Function() start, {
  Duration pollInterval = const Duration(seconds: 2),
}) async {
  final l10n = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  void say(String text) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  say(l10n.snapshotTaskRunning);
  try {
    final upid = await start();
    final status = await client.waitForTask(
      node,
      upid,
      interval: pollInterval,
      isCancelled: () => !context.mounted,
    );
    if (status.isRunning) {
      if (!context.mounted) {
        // Polling stopped because the screen is gone; the task keeps running
        // on the server, so a timeout message would be wrong.
        return false;
      }
      say(l10n.snapshotTaskTimeout);
      return false;
    }
    if (status.isOk) {
      say(l10n.snapshotTaskDone);
      return true;
    }
    say(l10n.snapshotTaskFailed(status.exitStatus ?? '-'));
    return false;
  } on Object catch (error) {
    say(localizedError(l10n, error));
    return false;
  }
}

/// Asks for a confirmation for a power action that cuts the guest off.
Future<bool> confirmGuestAction(
  BuildContext context, {
  required String actionLabel,
  required String guestName,
}) async {
  final l10n = context.l10n;
  final ok = await showBDialog<bool>(
    context: context,
    builder: (context) => BDialog(
      scrollable: false,
      title: Text(l10n.guestActionConfirmTitle(actionLabel, guestName)),
      content: Text(
        '${l10n.guestActionConfirmBody}\n\n${l10n.holdToConfirmHint}',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.cancel),
        ),
        HoldToConfirmButton(
          key: const Key('confirmActionButton'),
          label: l10n.holdToConfirm(actionLabel),
          onConfirmed: () => Navigator.of(context).pop(true),
        ),
      ],
    ),
  );
  return ok == true;
}

/// Dialog that enables its action only once [expected] is typed in.
class TypeToConfirmDialog extends StatefulWidget {
  const TypeToConfirmDialog({
    required this.title,
    required this.warning,
    required this.expected,
    required this.actionLabel,
    this.child,
    super.key,
  });

  final String title;
  final String warning;
  final String expected;
  final String actionLabel;

  /// Extra content shown between the warning and the text field.
  final Widget? child;

  @override
  State<TypeToConfirmDialog> createState() => _TypeToConfirmDialogState();
}

class _TypeToConfirmDialogState extends State<TypeToConfirmDialog> {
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
      scrollable: false,
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.warning),
            if (widget.child != null) ...[
              const SizedBox(height: 12),
              widget.child!,
            ],
            const SizedBox(height: 12),
            TextField(
              key: const Key('typeToConfirmField'),
              controller: _typed,
              autofocus: true,
              decoration: InputDecoration(
                labelText: l10n.typeVmidToConfirm(widget.expected),
              ),
              onChanged: (_) => setState(() {}),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          key: const Key('typeToConfirmButton'),
          onPressed: _typed.text.trim() == widget.expected
              ? () => Navigator.of(context).pop(true)
              : null,
          child: Text(widget.actionLabel),
        ),
      ],
    );
  }
}

// ---- Backup now ----------------------------------------------------------

class BackupRequest {
  const BackupRequest(this.storage, this.mode, this.compress);

  final String storage;
  final BackupMode mode;
  final BackupCompress compress;
}

class BackupDialog extends StatefulWidget {
  const BackupDialog({required this.client, required this.guest, super.key});

  final ProxmoxClient client;
  final PveResource guest;

  @override
  State<BackupDialog> createState() => _BackupDialogState();
}

class _BackupDialogState extends State<BackupDialog> {
  List<PveNodeStorage>? _storages;
  Object? _error;
  String? _storage;
  var _mode = BackupMode.snapshot;
  var _compress = BackupCompress.zstd;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final list = await widget.client.getNodeStorages(
        widget.guest.node,
        content: 'backup',
      );
      if (!mounted) return;
      setState(() {
        _storages = list;
        _storage = list.isEmpty ? null : list.first.storage;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _error = error);
    }
  }

  String _modeLabel(BackupMode m) {
    final l10n = context.l10n;
    return switch (m) {
      BackupMode.snapshot => l10n.backupModeSnapshot,
      BackupMode.suspend => l10n.backupModeSuspend,
      BackupMode.stop => l10n.backupModeStop,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final storages = _storages;
    Widget body;
    if (_error != null) {
      body = Text(localizedError(l10n, _error!));
    } else if (storages == null) {
      body = Center(
        child: CircularProgressIndicator(
          semanticsLabel: context.l10n.progressLoading,
        ),
      );
    } else if (storages.isEmpty) {
      body = Text(l10n.backupNoStorage);
    } else {
      body = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DropdownButtonFormField<String>(
            key: const Key('backupStorageField'),
            initialValue: _storage,
            decoration: InputDecoration(labelText: l10n.backupStorage),
            items: [
              for (final s in storages)
                DropdownMenuItem(value: s.storage, child: Text(s.storage)),
            ],
            onChanged: (v) => setState(() => _storage = v),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<BackupMode>(
            key: const Key('backupModeField'),
            initialValue: _mode,
            decoration: InputDecoration(labelText: l10n.backupMode),
            items: [
              for (final m in BackupMode.values)
                DropdownMenuItem(value: m, child: Text(_modeLabel(m))),
            ],
            onChanged: (v) => setState(() => _mode = v ?? _mode),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<BackupCompress>(
            key: const Key('backupCompressField'),
            initialValue: _compress,
            decoration: InputDecoration(labelText: l10n.backupCompression),
            items: [
              for (final c in BackupCompress.values)
                DropdownMenuItem(
                  value: c,
                  child: Text(
                    c == BackupCompress.none
                        ? l10n.backupCompressNone
                        : c.name.toUpperCase(),
                  ),
                ),
            ],
            onChanged: (v) => setState(() => _compress = v ?? _compress),
          ),
        ],
      );
    }
    return BDialog(
      scrollable: false,
      title: Text(l10n.backupNow),
      content: SingleChildScrollView(child: body),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          key: const Key('backupStartButton'),
          onPressed: _storage == null
              ? null
              : () => Navigator.of(
                  context,
                ).pop(BackupRequest(_storage!, _mode, _compress)),
          child: Text(l10n.backupStart),
        ),
      ],
    );
  }
}

Future<void> startBackupFlow(
  BuildContext context,
  ProxmoxClient client,
  PveResource guest,
) async {
  final request = await showBDialog<BackupRequest>(
    context: context,
    builder: (_) => BackupDialog(client: client, guest: guest),
  );
  if (request == null || !context.mounted) return;
  await runTaskWithFeedback(
    context,
    client,
    guest.node,
    () => client.backupGuest(
      guest,
      storage: request.storage,
      mode: request.mode,
      compress: request.compress,
    ),
  );
}

// ---- Restore -------------------------------------------------------------

class RestoreDialog extends StatefulWidget {
  const RestoreDialog({required this.client, required this.guest, super.key});

  final ProxmoxClient client;
  final PveResource guest;

  @override
  State<RestoreDialog> createState() => _RestoreDialogState();
}

class _RestoreDialogState extends State<RestoreDialog> {
  List<PveNodeStorage>? _storages;
  List<PveStorageContent>? _volumes;
  Object? _error;
  Object? _volumesError;
  String? _storage;
  String? _volume;
  final _typed = TextEditingController();

  @override
  void initState() {
    super.initState();
    unawaited(_loadStorages());
  }

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  Future<void> _loadStorages() async {
    try {
      final list = await widget.client.getNodeStorages(
        widget.guest.node,
        content: 'backup',
      );
      if (!mounted) return;
      setState(() => _storages = list);
      if (list.isNotEmpty) {
        await _pickStorage(list.first.storage);
      }
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _error = error);
    }
  }

  Future<void> _pickStorage(String storage) async {
    setState(() {
      _storage = storage;
      _volumes = null;
      _volume = null;
      _volumesError = null;
    });
    try {
      final all = await widget.client.getBackupVolumes(
        widget.guest.node,
        storage,
        vmid: widget.guest.vmid,
      );
      // Only backups made by the same guest type can be restored over it.
      final kind = 'vzdump-${widget.guest.type}-';
      final volumes = all.where((v) => v.volumeId.contains(kind)).toList()
        ..sort((a, b) => (b.createdAt ?? 0).compareTo(a.createdAt ?? 0));
      if (!mounted || _storage != storage) return;
      setState(() {
        _volumes = volumes;
        _volume = volumes.isEmpty ? null : volumes.first.volumeId;
      });
    } on Object catch (error) {
      if (!mounted || _storage != storage) return;
      setState(() => _volumesError = error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final vmid = '${widget.guest.vmid}';
    final storages = _storages;
    Widget body;
    if (_error != null) {
      body = Text(localizedError(l10n, _error!));
    } else if (storages == null) {
      body = Center(
        child: CircularProgressIndicator(
          semanticsLabel: context.l10n.progressLoading,
        ),
      );
    } else if (storages.isEmpty) {
      body = Text(l10n.backupNoStorage);
    } else {
      final volumes = _volumes;
      body = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.restoreWarning(vmid)),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            key: const Key('restoreStorageField'),
            initialValue: _storage,
            decoration: InputDecoration(labelText: l10n.backupStorage),
            items: [
              for (final s in storages)
                DropdownMenuItem(value: s.storage, child: Text(s.storage)),
            ],
            onChanged: (v) {
              if (v != null) unawaited(_pickStorage(v));
            },
          ),
          const SizedBox(height: 12),
          if (_volumesError != null)
            Text(localizedError(l10n, _volumesError!))
          else if (volumes == null)
            Center(
              child: CircularProgressIndicator(
                semanticsLabel: context.l10n.progressLoading,
              ),
            )
          else if (volumes.isEmpty)
            Text(l10n.restoreNoBackups)
          else
            DropdownButtonFormField<String>(
              key: const Key('restoreVolumeField'),
              isExpanded: true,
              initialValue: _volume,
              decoration: InputDecoration(labelText: l10n.restoreSelectBackup),
              items: [
                for (final v in volumes)
                  DropdownMenuItem(
                    value: v.volumeId,
                    child: Text(
                      v.createdAt == null
                          ? v.volumeId
                          : '${timestamp(v.createdAt!)} - '
                                '${bytes(v.size)}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (v) => setState(() => _volume = v),
            ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('typeToConfirmField'),
            controller: _typed,
            decoration: InputDecoration(
              labelText: l10n.typeVmidToConfirm(vmid),
            ),
            onChanged: (_) => setState(() {}),
          ),
        ],
      );
    }
    final ready = _volume != null && _typed.text.trim() == vmid;
    return BDialog(
      scrollable: false,
      title: Text(l10n.restoreBackup),
      content: SingleChildScrollView(child: body),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          key: const Key('restoreConfirmButton'),
          onPressed: ready ? () => Navigator.of(context).pop(_volume) : null,
          child: Text(l10n.restoreAction),
        ),
      ],
    );
  }
}

/// Returns true when a restore task finished successfully.
Future<bool> startRestoreFlow(
  BuildContext context,
  ProxmoxClient client,
  PveResource guest,
) async {
  final volume = await showBDialog<String>(
    context: context,
    builder: (_) => RestoreDialog(client: client, guest: guest),
  );
  if (volume == null || !context.mounted) return false;
  return runTaskWithFeedback(
    context,
    client,
    guest.node,
    () => client.restoreBackup(
      node: guest.node,
      type: guest.type,
      vmid: guest.vmid!,
      volumeId: volume,
      force: true,
    ),
  );
}

// ---- Delete --------------------------------------------------------------

/// Returns true when the guest was deleted.
Future<bool> startDeleteFlow(
  BuildContext context,
  ProxmoxClient client,
  PveResource guest,
) async {
  final l10n = context.l10n;
  final purge = ValueNotifier<bool>(false);
  final destroyUnreferenced = ValueNotifier<bool>(false);
  final ok = await showBDialog<bool>(
    context: context,
    builder: (_) => TypeToConfirmDialog(
      title: l10n.deleteGuestTitle(guest.name),
      warning: l10n.deleteGuestWarning,
      expected: '${guest.vmid}',
      actionLabel: l10n.delete,
      child: _DeleteOptions(
        purge: purge,
        destroyUnreferenced: destroyUnreferenced,
      ),
    ),
  );
  final purgeValue = purge.value;
  final destroyValue = destroyUnreferenced.value;
  purge.dispose();
  destroyUnreferenced.dispose();
  if (ok != true || !context.mounted) return false;
  return runTaskWithFeedback(
    context,
    client,
    guest.node,
    () => client.deleteGuest(
      guest,
      purge: purgeValue,
      destroyUnreferenced: destroyValue,
    ),
  );
}

/// The two delete options of the Proxmox web UI (both off by default).
class _DeleteOptions extends StatelessWidget {
  const _DeleteOptions({
    required this.purge,
    required this.destroyUnreferenced,
  });

  final ValueNotifier<bool> purge;
  final ValueNotifier<bool> destroyUnreferenced;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    Widget tile(Key key, ValueNotifier<bool> state, String label) =>
        ValueListenableBuilder<bool>(
          valueListenable: state,
          builder: (_, value, _) => CheckboxListTile(
            key: key,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            dense: true,
            value: value,
            onChanged: (v) => state.value = v ?? false,
            title: Text(label),
          ),
        );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        tile(const Key('deletePurgeCheck'), purge, l10n.deleteGuestPurge),
        tile(
          const Key('deleteDestroyUnreferencedCheck'),
          destroyUnreferenced,
          l10n.deleteGuestDestroyUnreferenced,
        ),
      ],
    );
  }
}

// ---- Disks ---------------------------------------------------------------

bool isCdromValue(String value) => value.contains('media=cdrom');

/// Storages that can hold the disk, by guest type.
String diskContentType(PveResource guest) =>
    guest.type == 'qemu' ? 'images' : 'rootdir';

/// Runs a config-save action with a snack bar for the error; true on success.
Future<bool> _saveWithFeedback(
  BuildContext context,
  Future<void> Function() save,
) async {
  final l10n = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  try {
    await save();
    messenger.showSnackBar(SnackBar(content: Text(l10n.configSaved)));
    return true;
  } on Object catch (error) {
    messenger.showSnackBar(
      SnackBar(content: Text(localizedError(l10n, error))),
    );
    return false;
  }
}

Future<bool> startResizeFlow(
  BuildContext context,
  ProxmoxClient client,
  PveResource guest,
  String disk,
) async {
  final size = await showBDialog<String>(
    context: context,
    builder: (_) => _ResizeDialog(disk: disk),
  );
  if (size == null || !context.mounted) return false;
  return _saveWithFeedback(
    context,
    () => client.resizeGuestDisk(guest, disk: disk, size: size),
  );
}

class _ResizeDialog extends StatefulWidget {
  const _ResizeDialog({required this.disk});

  final String disk;

  @override
  State<_ResizeDialog> createState() => _ResizeDialogState();
}

class _ResizeDialogState extends State<_ResizeDialog> {
  final _size = TextEditingController(text: '+');
  String? _error;

  @override
  void dispose() {
    _size.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return BDialog(
      scrollable: false,
      title: Text('${l10n.diskResize} - ${widget.disk}'),
      content: TextField(
        key: const Key('resizeSizeField'),
        controller: _size,
        autofocus: true,
        decoration: InputDecoration(
          labelText: l10n.diskResizeSize,
          errorText: _error,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          key: const Key('resizeConfirmButton'),
          onPressed: () {
            final value = _size.text.trim();
            if (!isValidDiskSize(value)) {
              setState(() => _error = l10n.diskResizeInvalid);
              return;
            }
            Navigator.of(context).pop(value);
          },
          child: Text(l10n.confirm),
        ),
      ],
    );
  }
}

class _MoveRequest {
  const _MoveRequest(this.storage, this.deleteSource);

  final String storage;
  final bool deleteSource;
}

Future<bool> startMoveFlow(
  BuildContext context,
  ProxmoxClient client,
  PveResource guest,
  String disk,
  String currentValue,
) async {
  final current = currentValue.split(':').first;
  final request = await showBDialog<_MoveRequest>(
    context: context,
    builder: (_) => _MoveDialog(
      client: client,
      guest: guest,
      disk: disk,
      currentStorage: current,
    ),
  );
  if (request == null || !context.mounted) return false;
  return runTaskWithFeedback(
    context,
    client,
    guest.node,
    () => client.moveGuestDisk(
      guest,
      disk: disk,
      storage: request.storage,
      deleteSource: request.deleteSource,
    ),
  );
}

class _MoveDialog extends StatefulWidget {
  const _MoveDialog({
    required this.client,
    required this.guest,
    required this.disk,
    required this.currentStorage,
  });

  final ProxmoxClient client;
  final PveResource guest;
  final String disk;
  final String currentStorage;

  @override
  State<_MoveDialog> createState() => _MoveDialogState();
}

class _MoveDialogState extends State<_MoveDialog> {
  List<PveNodeStorage>? _storages;
  Object? _error;
  String? _storage;
  var _deleteSource = true;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final all = await widget.client.getNodeStorages(
        widget.guest.node,
        content: diskContentType(widget.guest),
      );
      final list = all
          .where((s) => s.storage != widget.currentStorage)
          .toList();
      if (!mounted) return;
      setState(() {
        _storages = list;
        _storage = list.isEmpty ? null : list.first.storage;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _error = error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final storages = _storages;
    Widget body;
    if (_error != null) {
      body = Text(localizedError(l10n, _error!));
    } else if (storages == null) {
      body = Center(
        child: CircularProgressIndicator(
          semanticsLabel: context.l10n.progressLoading,
        ),
      );
    } else if (storages.isEmpty) {
      body = Text(l10n.diskMoveNoStorage);
    } else {
      body = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DropdownButtonFormField<String>(
            key: const Key('moveStorageField'),
            initialValue: _storage,
            decoration: InputDecoration(labelText: l10n.diskMoveTarget),
            items: [
              for (final s in storages)
                DropdownMenuItem(value: s.storage, child: Text(s.storage)),
            ],
            onChanged: (v) => setState(() => _storage = v),
          ),
          SwitchListTile(
            key: const Key('moveDeleteSwitch'),
            secondary: const Icon(Icons.delete_sweep_rounded),
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.diskMoveDeleteSource),
            value: _deleteSource,
            onChanged: (v) => setState(() => _deleteSource = v),
          ),
        ],
      );
    }
    return BDialog(
      scrollable: false,
      title: Text('${l10n.diskMove} - ${widget.disk}'),
      content: SingleChildScrollView(child: body),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          key: const Key('moveConfirmButton'),
          onPressed: _storage == null
              ? null
              : () => Navigator.of(
                  context,
                ).pop(_MoveRequest(_storage!, _deleteSource)),
          child: Text(l10n.confirm),
        ),
      ],
    );
  }
}

Future<bool> startMountIsoFlow(
  BuildContext context,
  ProxmoxClient client,
  PveResource guest,
  String slot,
) async {
  final volume = await showBDialog<String>(
    context: context,
    builder: (_) => _IsoDialog(client: client, guest: guest, slot: slot),
  );
  if (volume == null || !context.mounted) return false;
  return _saveWithFeedback(
    context,
    () => client.mountIso(guest, slot: slot, volumeId: volume),
  );
}

class _IsoDialog extends StatefulWidget {
  const _IsoDialog({
    required this.client,
    required this.guest,
    required this.slot,
  });

  final ProxmoxClient client;
  final PveResource guest;
  final String slot;

  @override
  State<_IsoDialog> createState() => _IsoDialogState();
}

class _IsoDialogState extends State<_IsoDialog> {
  List<String>? _isos;
  Object? _error;
  String? _iso;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final storages = await widget.client.getNodeStorages(
        widget.guest.node,
        content: 'iso',
      );
      // One unreachable storage must not hide the ISOs of the others.
      Object? firstError;
      var failed = 0;
      final perStorage = await Future.wait([
        for (final s in storages)
          widget.client
              .getNodeStorageContent(
                widget.guest.node,
                s.storage,
                content: 'iso',
              )
              .then<List<String>>(
                (volumes) => [for (final v in volumes) v.volumeId],
                onError: (Object error) {
                  firstError ??= error;
                  failed++;
                  return <String>[];
                },
              ),
      ]);
      if (storages.isNotEmpty && failed == storages.length) {
        throw firstError!;
      }
      final isos = [for (final list in perStorage) ...list];
      if (!mounted) return;
      setState(() {
        _isos = isos;
        _iso = isos.isEmpty ? null : isos.first;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _error = error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isos = _isos;
    Widget body;
    if (_error != null) {
      body = Text(localizedError(l10n, _error!));
    } else if (isos == null) {
      body = Center(
        child: CircularProgressIndicator(
          semanticsLabel: context.l10n.progressLoading,
        ),
      );
    } else if (isos.isEmpty) {
      body = Text(l10n.isoNone);
    } else {
      body = DropdownButtonFormField<String>(
        key: const Key('isoField'),
        isExpanded: true,
        initialValue: _iso,
        decoration: InputDecoration(labelText: l10n.isoSelect),
        items: [
          for (final v in isos)
            DropdownMenuItem(
              value: v,
              child: Text(v, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: (v) => setState(() => _iso = v),
      );
    }
    return BDialog(
      scrollable: false,
      title: Text('${l10n.isoMount} - ${widget.slot}'),
      content: SingleChildScrollView(child: body),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          key: const Key('isoConfirmButton'),
          onPressed: _iso == null
              ? null
              : () => Navigator.of(context).pop(_iso),
          child: Text(l10n.confirm),
        ),
      ],
    );
  }
}

Future<bool> startEjectIsoFlow(
  BuildContext context,
  ProxmoxClient client,
  PveResource guest,
  String slot,
) async {
  final l10n = context.l10n;
  final ok = await showBDialog<bool>(
    context: context,
    builder: (context) => BDialog(
      scrollable: false,
      title: Text(l10n.isoEject),
      content: Text(l10n.isoEjectConfirm(slot)),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          key: const Key('ejectConfirmButton'),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.isoEject),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return false;
  return _saveWithFeedback(context, () => client.ejectIso(guest, slot: slot));
}
