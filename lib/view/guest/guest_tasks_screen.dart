import 'package:flutter/material.dart';

import 'package:pve_manager/core/l10n/l10n_extensions.dart';
import 'package:pve_manager/core/theme/app_tokens.dart';
import 'package:pve_manager/core/ui/glass_chrome.dart';
import 'package:pve_manager/core/ui/status_glow_chip.dart';
import 'package:pve_manager/core/utils/formatters.dart';
import 'package:pve_manager/core/widgets/copyable_text.dart';
import 'package:pve_manager/core/widgets/empty_state.dart';
import 'package:pve_manager/core/widgets/error_state.dart';
import 'package:pve_manager/data/models/node_task.dart';
import 'package:pve_manager/data/models/pve_resource.dart';
import 'package:pve_manager/data/services/proxmox_client.dart';
import 'package:pve_manager/ui/widgets/b_row.dart';
import 'package:pve_manager/ui/widgets/b_status_dot.dart';
import 'package:pve_manager/view/node/task_log_screen.dart';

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

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: GlassAppBar(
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
            padding: const EdgeInsets.all(AppSpace.lg),
            itemCount: tasks.length,
            itemBuilder: (context, i) {
              final task = tasks[i];
              final status = task.isRunning ? 'running' : task.status;
              final color = switch (status) {
                'running' || 'OK' => GlassStatusColors.running,
                final String w when w.startsWith('WARNINGS') =>
                  GlassStatusColors.warning,
                _ => GlassStatusColors.error,
              };
              return BRow(
                key: Key('guestTask-${task.upid}'),
                leading: BStatusDot(color: color),
                title: Text(task.type),
                subtitle: Text('${task.user} · ${timestamp(task.startTime)}'),
                trailing: Text(
                  localizedStatus(l10n, status),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                onLongPress: () => copyToClipboard(context, task.upid),
                onTap: () => Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(
                    builder: (_) => TaskLogScreen(
                      client: widget.client,
                      node: widget.guest.node,
                      task: task,
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
