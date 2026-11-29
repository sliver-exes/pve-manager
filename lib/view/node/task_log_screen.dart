import 'dart:async';

import 'package:flutter/material.dart';

import 'package:pve_manager/core/l10n/l10n_extensions.dart';
import 'package:pve_manager/core/ui/glass_chrome.dart';
import 'package:pve_manager/core/widgets/error_state.dart';
import 'package:pve_manager/core/widgets/status_pill.dart';
import 'package:pve_manager/data/models/node_task.dart';
import 'package:pve_manager/data/models/pve_admin.dart';
import 'package:pve_manager/data/services/proxmox_client.dart';

/// Shows the log of one task and lets the user stop it while it runs.
class TaskLogScreen extends StatefulWidget {
  const TaskLogScreen({
    required this.client,
    required this.node,
    required this.task,
    this.refreshInterval = const Duration(seconds: 3),
    super.key,
  });

  final ProxmoxClient client;
  final String node;
  final NodeTask task;
  final Duration refreshInterval;

  @override
  State<TaskLogScreen> createState() => _TaskLogScreenState();
}

class _TaskLogScreenState extends State<TaskLogScreen> {
  List<TaskLogLine>? _lines;
  Object? _error;
  late bool _running = widget.task.isRunning;
  var _stopping = false;
  String? _exitStatus;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    if (_running) {
      _timer = Timer.periodic(widget.refreshInterval, (_) => _load());
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final lines = await widget.client.getTaskLog(
        widget.node,
        widget.task.upid,
        limit: 2000,
      );
      var running = _running;
      String? exit;
      if (running) {
        final status = await widget.client.getTaskStatus(
          widget.node,
          widget.task.upid,
        );
        running = status.isRunning;
        exit = status.exitStatus;
      }
      if (!mounted) return;
      setState(() {
        _lines = lines;
        _error = null;
        _running = running;
        _exitStatus = exit ?? _exitStatus;
      });
      if (!running) {
        _timer?.cancel();
      }
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _error = error);
    }
  }

  Future<void> _stop() async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showGlassDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.taskStop),
        content: Text(l10n.taskStopConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            key: const Key('taskStopConfirmButton'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.taskStop),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _stopping = true);
    try {
      await widget.client.stopTask(widget.node, widget.task.upid);
      messenger.showSnackBar(SnackBar(content: Text(l10n.taskStopRequested)));
    } on Object catch (error) {
      messenger.showSnackBar(
        SnackBar(content: Text(localizedError(l10n, error))),
      );
    }
    if (!mounted) return;
    setState(() => _stopping = false);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final lines = _lines;
    Widget body;
    if (_error != null && lines == null) {
      body = ErrorState(
        message: localizedError(l10n, _error!),
        onRetry: _load,
      );
    } else if (lines == null) {
      body = const Center(child: CircularProgressIndicator());
    } else if (lines.isEmpty) {
      body = Center(child: Text(l10n.taskLogEmpty));
    } else {
      body = ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: lines.length,
        itemBuilder: (_, i) => SelectableText(
          lines[i].text,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
        ),
      );
    }
    return Scaffold(
      appBar: GlassAppBar(
        title: Text('${l10n.taskLog} - ${widget.task.type}'),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Center(
              child: StatusPill(
                status: _running
                    ? 'running'
                    : (_exitStatus ?? widget.task.status),
              ),
            ),
          ),
          if (_running)
            IconButton(
              key: const Key('taskStopButton'),
              tooltip: l10n.taskStop,
              onPressed: _stopping ? null : _stop,
              icon: const Icon(Icons.stop_circle_outlined),
            ),
          IconButton(
            tooltip: l10n.refresh,
            onPressed: _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: body,
    );
  }
}
