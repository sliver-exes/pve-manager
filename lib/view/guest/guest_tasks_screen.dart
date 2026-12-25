import 'package:flutter/material.dart';

import 'package:pve_manager/core/l10n/l10n_extensions.dart';
import 'package:pve_manager/core/theme/app_tokens.dart';
import 'package:pve_manager/core/ui/scroll_padding.dart';
import 'package:pve_manager/core/widgets/empty_state.dart';
import 'package:pve_manager/core/widgets/error_state.dart';
import 'package:pve_manager/data/models/node_task.dart';
import 'package:pve_manager/data/models/pve_resource.dart';
import 'package:pve_manager/data/services/proxmox_client.dart';
import 'package:pve_manager/ui/widgets/b_app_bar.dart';
import 'package:pve_manager/view/node/task_log_screen.dart';
import 'package:pve_manager/view/node/task_row.dart';

/// UPID of a guest task carries `:<vmid>:` after the process id.
bool taskBelongsToGuest(NodeTask task, int vmid) =>
    task.upid.contains(':$vmid:');

/// Recent tasks of one guest (start, stop, backup, snapshot and so on).
class GuestTasksScreen extends StatefulWidget {
  const GuestTasksScreen({
    required this.client,
    required this.guest,
    super.key,
  });

  final ProxmoxClient client;
  final PveResource guest;

  @override
  State<GuestTasksScreen> createState() => _GuestTasksScreenState();
}

class _GuestTasksScreenState extends State<GuestTasksScreen> {
  late Future<List<NodeTask>> _future = _load();

  Future<List<NodeTask>> _load() async {
    final vmid = widget.guest.vmid!;
    final result = await widget.client.getNodeTasks(
      widget.guest.node,
      limit: 50,
      vmid: vmid,
    );
    return result.items.where((t) => taskBelongsToGuest(t, vmid)).toList();
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _open(NodeTask task) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => TaskLogScreen(
          client: widget.client,
          node: widget.guest.node,
          task: task,
        ),
      ),
    );
    if (mounted) {
      _reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: BAppBar(
        title: Text('${l10n.tasks} - ${widget.guest.name}'),
        actions: [
          IconButton(
            tooltip: l10n.refresh,
            onPressed: _reload,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: FutureBuilder<List<NodeTask>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return ErrorState(
              message: localizedError(l10n, snapshot.error!),
              onRetry: _reload,
            );
          }
          final tasks = snapshot.data!;
          if (tasks.isEmpty) {
            return Padding(
              padding: const EdgeInsets.all(AppSpace.lg),
              child: EmptyState(
                text: l10n.noTasks,
                icon: Icons.history_rounded,
              ),
            );
          }
          return ListView.builder(
            padding: pageScrollPadding(context, all: 0).copyWith(
              top: AppSpace.sm,
            ),
            itemCount: tasks.length,
            itemBuilder: (context, i) => TaskRow(
              key: Key('guestTask-${tasks[i].upid}'),
              task: tasks[i],
              onOpen: _open,
            ),
          );
        },
      ),
    );
  }
}
