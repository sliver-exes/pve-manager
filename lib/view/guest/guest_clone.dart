import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:pve_manager/core/l10n/l10n_extensions.dart';
import 'package:pve_manager/data/models/node_task.dart';
import 'package:pve_manager/data/models/pve_admin.dart';
import 'package:pve_manager/data/models/pve_resource.dart';
import 'package:pve_manager/data/services/proxmox_client.dart';
import 'package:pve_manager/ui/widgets/b_dialog.dart';
import 'package:pve_manager/ui/widgets/b_sheet.dart';
import 'package:pve_manager/view/guest/guest_admin_actions.dart'
    show diskContentType, runTaskWithFeedback;
import 'package:pve_manager/view/node/task_log_screen.dart';

/// What the Clone sheet collected.
class CloneRequest {
  const CloneRequest({
    required this.newVmid,
    required this.name,
    required this.full,
    this.storage,
    this.target,
    this.pool,
  });

  final int newVmid;
  final String name;
  final bool full;
  final String? storage;
  final String? target;
  final String? pool;
}

final _dnsLabel = RegExp(r'^[a-zA-Z0-9]([a-zA-Z0-9-]*[a-zA-Z0-9])?$');

/// PVE's dns-name: dot-separated labels of at most 63 characters, 253 in all.
bool isValidCloneName(String text) {
  final name = text.trim();
  return name.length <= 253 &&
      name
          .split('.')
          .every((label) => label.length <= 63 && _dnsLabel.hasMatch(label));
}

/// Whether [text] is a usable new VMID (100 or more).
bool isValidNewVmid(String text) {
  final n = int.tryParse(text.trim());
  return n != null && n >= 100 && n <= 999999999;
}

/// True from the moment the clone request is sent until the server answers,
/// so a second clone cannot be started while the first is still being asked.
var _cloneRequestInFlight = false;

/// Opens the Clone sheet, starts the clone and shows its task log. Returns
/// true when a clone task was started. While the request is on its way a
/// snack bar says so, and a second clone is refused.
Future<bool> startCloneFlow(
  BuildContext context,
  ProxmoxClient client,
  PveResource guest,
) async {
  if (_cloneRequestInFlight) return false;
  final request = await showBSheet<CloneRequest>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    surfaceKey: const Key('glassSheetSurface'),
    builder: (_) => CloneSheet(client: client, guest: guest),
  );
  if (request == null || !context.mounted || _cloneRequestInFlight) {
    return false;
  }
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  final l10n = context.l10n;
  _cloneRequestInFlight = true;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(l10n.cloneStarting),
        duration: const Duration(minutes: 5),
      ),
    );
  try {
    final String upid;
    try {
      upid = await client.cloneGuest(
        guest,
        newVmid: request.newVmid,
        name: request.name,
        full: request.full,
        storage: request.storage,
        target: request.target,
        pool: request.pool,
      );
    } finally {
      _cloneRequestInFlight = false;
      messenger.hideCurrentSnackBar();
    }
    await navigator.push<void>(
      MaterialPageRoute<void>(
        builder: (_) => TaskLogScreen(
          client: client,
          node: guest.node,
          task: NodeTask(
            upid: upid,
            node: guest.node,
            type: guest.type == 'qemu' ? 'qmclone' : 'vzclone',
            user: '-',
            status: 'running',
            startTime: DateTime.now().millisecondsSinceEpoch ~/ 1000,
            endTime: 0,
          ),
        ),
      ),
    );
    return true;
  } on Object catch (error) {
    messenger.showSnackBar(
      SnackBar(content: Text(localizedError(l10n, error))),
    );
    return false;
  }
}

/// Asks to convert [guest] to a template and does it. True when started.
Future<bool> startConvertFlow(
  BuildContext context,
  ProxmoxClient client,
  PveResource guest,
) async {
  final l10n = context.l10n;
  final ok = await showBDialog<bool>(
    context: context,
    builder: (dialogContext) => BDialog(
      scrollable: false,
      title: Text(l10n.convertTemplateTitle),
      content: Text(l10n.convertTemplateBody(guest.name)),
      actions: [
        TextButton(
          key: const Key('convertCancel'),
          onPressed: () => Navigator.pop(dialogContext, false),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          key: const Key('convertConfirm'),
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text(l10n.convertAction),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return false;
  return runTaskWithFeedback(
    context,
    client,
    guest.node,
    () => client.convertToTemplate(guest),
  );
}

class CloneSheet extends StatefulWidget {
  const CloneSheet({required this.client, required this.guest, super.key});

  final ProxmoxClient client;
  final PveResource guest;

  @override
  State<CloneSheet> createState() => _CloneSheetState();
}

class _CloneSheetState extends State<CloneSheet> {
  final _vmid = TextEditingController();
  final _name = TextEditingController();
  final _pool = TextEditingController();
  late bool _full = !widget.guest.template;
  late String _target = widget.guest.node;
  List<String> _nodes = const [];
  List<PveNodeStorage> _storages = const [];
  int _storagesGeneration = 0;
  String? _storage;
  bool _submitted = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _vmid.dispose();
    _name.dispose();
    _pool.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final id = await widget.client.getNextVmid();
      if (mounted && _vmid.text.isEmpty) _vmid.text = '$id';
    } on Object {
      // The field stays empty and editable.
    }
    try {
      final nodes = await widget.client.getNodes();
      if (mounted) setState(() => _nodes = [for (final n in nodes) n.name]);
    } on Object {
      // Falls back to the guest's own node.
    }
    await _loadStorages();
  }

  Future<void> _loadStorages() async {
    // Only the answer for the node picked last may fill the list.
    final generation = ++_storagesGeneration;
    try {
      final all = await widget.client.getNodeStorages(
        _target,
        content: 'images',
      );
      final ct = widget.guest.type == 'lxc'
          ? await widget.client.getNodeStorages(_target, content: 'rootdir')
          : const <PveNodeStorage>[];
      final want = diskContentType(widget.guest);
      final list = widget.guest.type == 'lxc' ? ct : all;
      if (mounted && generation == _storagesGeneration) {
        setState(() {
          _storages = list.where((s) => s.content.contains(want)).toList();
          if (_storage != null &&
              !_storages.any((s) => s.storage == _storage)) {
            _storage = null;
          }
        });
      }
    } on Object {
      if (mounted && generation == _storagesGeneration) {
        setState(() => _storages = const []);
      }
    }
  }

  bool get _vmidOk => isValidNewVmid(_vmid.text);
  bool get _nameOk => _name.text.trim().isEmpty || isValidCloneName(_name.text);

  void _submit() {
    setState(() => _submitted = true);
    if (!_vmidOk || !_nameOk) return;
    Navigator.pop(
      context,
      CloneRequest(
        newVmid: int.parse(_vmid.text.trim()),
        name: _name.text.trim(),
        full: _full,
        storage: _full ? _storage : null,
        target: _target == widget.guest.node ? null : _target,
        pool: _pool.text.trim().isEmpty ? null : _pool.text.trim(),
      ),
    );
  }

  Widget _dropdown<V>({
    required Key key,
    required String label,
    required V? value,
    required List<DropdownMenuItem<V>> items,
    required ValueChanged<V?> onChanged,
  }) => InputDecorator(
    decoration: InputDecoration(labelText: label),
    child: DropdownButtonHideUnderline(
      child: DropdownButton<V>(
        key: key,
        isExpanded: true,
        isDense: true,
        value: value,
        items: items,
        onChanged: onChanged,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final guest = widget.guest;
    final nodes = _nodes.contains(guest.node)
        ? _nodes
        : [guest.node, ..._nodes];
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        key: const Key('cloneSheet'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.cloneTitle(guest.name),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('cloneVmidField'),
            controller: _vmid,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onChanged: (_) {
              if (_submitted) setState(() {});
            },
            decoration: InputDecoration(
              labelText: l10n.cloneNewId,
              errorText: _submitted && !_vmidOk ? l10n.cloneNewIdInvalid : null,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('cloneNameField'),
            controller: _name,
            onChanged: (_) {
              if (_submitted) setState(() {});
            },
            decoration: InputDecoration(
              labelText: l10n.cloneName,
              errorText: _submitted && !_nameOk ? l10n.cloneNameInvalid : null,
            ),
          ),
          const SizedBox(height: 12),
          SegmentedButton<bool>(
            key: const Key('cloneModeSwitch'),
            segments: [
              if (guest.template)
                ButtonSegment(value: false, label: Text(l10n.cloneModeLinked)),
              ButtonSegment(value: true, label: Text(l10n.cloneModeFull)),
            ],
            selected: {_full},
            onSelectionChanged: (v) => setState(() => _full = v.first),
          ),
          if (_full) ...[
            const SizedBox(height: 12),
            _dropdown<String?>(
              key: const Key('cloneStorageField'),
              label: l10n.cloneTargetStorage,
              value: _storage,
              items: [
                DropdownMenuItem(child: Text(l10n.cloneSameStorage)),
                for (final s in _storages)
                  DropdownMenuItem(value: s.storage, child: Text(s.storage)),
              ],
              onChanged: (v) => setState(() => _storage = v),
            ),
          ],
          const SizedBox(height: 12),
          _dropdown<String>(
            key: const Key('cloneTargetField'),
            label: l10n.cloneTargetNode,
            value: _target,
            items: [
              for (final n in nodes) DropdownMenuItem(value: n, child: Text(n)),
            ],
            onChanged: (v) {
              if (v == null) return;
              setState(() => _target = v);
              _loadStorages();
            },
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('clonePoolField'),
            controller: _pool,
            decoration: InputDecoration(labelText: l10n.clonePool),
          ),
          const SizedBox(height: 16),
          FilledButton(
            key: const Key('cloneSubmit'),
            onPressed: _submit,
            child: Text(l10n.clone),
          ),
        ],
      ),
    );
  }
}
