import 'dart:async';

import 'package:flutter/material.dart';
import 'package:pve_manager/core/l10n/l10n_extensions.dart';
import 'package:pve_manager/core/ui/scroll_padding.dart';
import 'package:pve_manager/core/widgets/error_state.dart';
import 'package:pve_manager/data/models/node_log_entry.dart';
import 'package:pve_manager/data/models/node_task.dart';
import 'package:pve_manager/data/models/paged_result.dart';
import 'package:pve_manager/data/models/pve_node.dart';
import 'package:pve_manager/data/repositories/app_settings_repository.dart';
import 'package:pve_manager/data/services/proxmox_api_exception.dart';
import 'package:pve_manager/data/services/proxmox_client.dart';
import 'package:pve_manager/ui/b_theme_extensions.dart';
import 'package:pve_manager/ui/tokens.dart';
import 'package:pve_manager/ui/widgets/b_app_bar.dart';
import 'package:pve_manager/view/node/task_log_screen.dart';
import 'package:pve_manager/view/node/task_row.dart';

/// Most log entries kept in memory; paging stops once the list is this long.
const int kLogEntryCap = 2000;

// Old PVE versions answer 404/501 for a route they do not have.
bool _journalMissing(Object error) =>
    error is ProxmoxApiException &&
    error.code == ProxmoxErrorCode.requestFailed &&
    (error.values['statusCode'] == 404 || error.values['statusCode'] == 501);

class NodeTasksLogsScreen extends StatefulWidget {
  const NodeTasksLogsScreen({
    required this.client,
    required this.node,
    super.key,
  });

  final ProxmoxClient client;
  final PveNode node;

  @override
  State<NodeTasksLogsScreen> createState() => _NodeTasksLogsScreenState();
}

class _NodeTasksLogsScreenState extends State<NodeTasksLogsScreen>
    with SingleTickerProviderStateMixin {
  static const Duration _loadTimeout = Duration(seconds: 8);
  static const Duration _logLoadTimeout = Duration(seconds: 25);

  late final TabController _tabController;
  int _tasksLoadId = 0;
  int _logsLoadId = 0;
  int _tasksStart = 0;
  bool _failedOnly = false;
  // A reset asked while a load was running: runs once after it. The value
  // says whether it keeps the list on screen meanwhile.
  bool? _tasksQueuedSilent;
  bool _logsQueued = false;
  int? _logsNextStart;
  String? _logsCursor;
  bool _useSyslog = false;
  bool _tasksLoading = false;
  bool _logsLoading = false;
  bool _tasksHasMore = false;
  bool _logsHasMore = false;
  Object? _tasksError;
  Object? _logsError;
  List<NodeTask>? _tasks;
  List<NodeLogEntry>? _logs;
  ProxmoxClient? _tasksClient;
  ProxmoxClient? _logsClient;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this)
      ..addListener(_handleTabChange);
    unawaited(_restoreTab());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _loadTasks(reset: true);
      }
    });
  }

  @override
  void dispose() {
    _tasksLoadId++;
    _logsLoadId++;
    _tasksClient?.close();
    _logsClient?.close();
    _tabController.removeListener(_handleTabChange);
    _tabController.dispose();
    super.dispose();
  }

  String get _serverKey => widget.client.serverKey;

  Future<void> _restoreTab() async {
    try {
      final prefs = await AppSettingsRepository.instance.getDashboardPrefs(
        _serverKey,
      );
      if (mounted && prefs.tasksTab != _tabController.index) {
        _tabController.index = prefs.tasksTab;
      }
    } on Object {
      // Stay on the first tab.
    }
  }

  Future<void> _saveTab() async {
    try {
      final repo = AppSettingsRepository.instance;
      final prefs = await repo.getDashboardPrefs(_serverKey);
      await repo.setDashboardPrefs(
        _serverKey,
        prefs.copyWith(tasksTab: _tabController.index),
      );
    } on Object {
      // Not saving the tab is harmless.
    }
  }

  void _handleTabChange() {
    if (!_tabController.indexIsChanging) {
      unawaited(_saveTab());
    }
    if (_tabController.index == 1 && _logs == null && !_logsLoading) {
      _loadLogs(reset: true);
    }
  }

  /// With [silent] the list on screen stays while it is re-read in place
  /// (as many rows as are loaded now); errors then keep the stale rows.
  Future<void> _loadTasks({bool reset = false, bool silent = false}) async {
    if (_tasksLoading) {
      if (reset) {
        _tasksQueuedSilent = silent && (_tasksQueuedSilent ?? true);
      }
      return;
    }
    silent = silent && reset && (_tasks?.isNotEmpty ?? false);

    final loadId = ++_tasksLoadId;
    final start = reset ? 0 : _tasksStart;
    final limit = silent && _tasks!.length > 20 ? _tasks!.length : 20;
    _tasksClient?.close();

    setState(() {
      _tasksLoading = true;
      if (!silent) {
        _tasksError = null;
      }
      if (reset && !silent) {
        _tasks = null;
        _tasksStart = 0;
        _tasksHasMore = false;
      }
    });

    ProxmoxClient? client;
    try {
      client = widget.client.forkSession();
      _tasksClient = client;
      final result = await client
          .getNodeTasks(widget.node.name, start: start, limit: limit)
          .timeout(_loadTimeout);
      if (!mounted || loadId != _tasksLoadId) {
        return;
      }
      setState(() {
        _tasks = <NodeTask>[if (!reset) ...?_tasks, ...result.items];
        _tasksStart = start + result.items.length;
        _tasksHasMore = result.hasMore;
        _tasksError = null;
        _tasksLoading = false;
      });
    } on Object catch (error) {
      if (!mounted || loadId != _tasksLoadId) {
        return;
      }
      setState(() {
        if (!silent) {
          _tasksError = error;
        }
        _tasksLoading = false;
      });
    } finally {
      if (identical(_tasksClient, client)) {
        _tasksClient = null;
      }
      client?.close();
      final queued = _tasksQueuedSilent;
      if (queued != null && mounted && loadId == _tasksLoadId) {
        _tasksQueuedSilent = null;
        unawaited(_loadTasks(reset: true, silent: queued));
      }
    }
  }

  Future<PagedResult<NodeLogEntry>> _fetchLogs(
    ProxmoxClient client, {
    required bool reset,
  }) async {
    final node = widget.node.name;
    if (!_useSyslog) {
      try {
        return await client
            .getNodeJournal(node, endCursor: reset ? null : _logsCursor)
            .timeout(_logLoadTimeout);
      } on Object catch (error) {
        // Keep the syslog as the fallback for PVE without the journal route.
        if (!reset || !_journalMissing(error)) {
          rethrow;
        }
        _useSyslog = true;
      }
    }
    return client
        .getNodeSyslog(node, start: reset ? null : _logsNextStart)
        .timeout(_logLoadTimeout);
  }

  Future<void> _loadLogs({bool reset = false}) async {
    if (_logsLoading) {
      if (reset) {
        _logsQueued = true;
      }
      return;
    }

    final loadId = ++_logsLoadId;
    if (!reset && _logsCursor == null && _logsNextStart == null) {
      return;
    }
    _logsClient?.close();

    setState(() {
      _logsLoading = true;
      _logsError = null;
      if (reset) {
        _logs = null;
        _logsNextStart = null;
        _logsCursor = null;
        _logsHasMore = false;
      }
    });

    ProxmoxClient? client;
    try {
      client = widget.client.forkSession();
      _logsClient = client;
      final result = await _fetchLogs(client, reset: reset);
      if (!mounted || loadId != _logsLoadId) {
        return;
      }
      setState(() {
        var logs = <NodeLogEntry>[if (!reset) ...?_logs, ...result.items];
        var more = result.hasMore;
        if (logs.length >= kLogEntryCap) {
          // Drop the oldest page and stop paging further back.
          logs = logs.sublist(0, kLogEntryCap);
          more = false;
        }
        _logs = logs;
        _logsNextStart = result.nextStart;
        _logsCursor = result.nextCursor;
        _logsHasMore = more;
        _logsLoading = false;
      });
    } on Object catch (error) {
      if (!mounted || loadId != _logsLoadId) {
        return;
      }
      setState(() {
        _logsError = error;
        _logsLoading = false;
      });
    } finally {
      if (identical(_logsClient, client)) {
        _logsClient = null;
      }
      client?.close();
      if (_logsQueued && mounted && loadId == _logsLoadId) {
        _logsQueued = false;
        unawaited(_loadLogs(reset: true));
      }
    }
  }

  void _cancelTasks() {
    _tasksQueuedSilent = null;
    _tasksLoadId++;
    _tasksClient?.close();
    _tasksClient = null;
    if (_tasksLoading) {
      setState(() {
        _tasksLoading = false;
      });
    }
  }

  void _cancelLogs() {
    _logsQueued = false;
    _logsLoadId++;
    _logsClient?.close();
    _logsClient = null;
    if (_logsLoading) {
      setState(() {
        _logsLoading = false;
      });
    }
  }

  void _refresh() {
    if (_tabController.index == 0) {
      _loadTasks(reset: true);
    } else {
      _loadLogs(reset: true);
    }
  }

  Future<void> _openTask(NodeTask task) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => TaskLogScreen(
          client: widget.client,
          node: widget.node.name,
          task: task,
        ),
      ),
    );
    if (mounted) {
      // The list stays as it was while it refreshes behind the scenes.
      await _loadTasks(reset: true, silent: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return Scaffold(
      appBar: BAppBar(
        title: Text(l10n.tasksAndLogs),
        actions: [
          IconButton(
            tooltip: l10n.refresh,
            onPressed: _refresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: [
            Tab(text: l10n.tasks),
            Tab(text: l10n.logs),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _KeepAlive(
            child: _AsyncList<NodeTask>(
              isLoading: _tasksLoading,
              items: _tasks,
              error: _tasksError,
              hasMore: _tasksHasMore,
              onLoad: () => _loadTasks(reset: true),
              onLoadMore: _loadTasks,
              onCancel: _cancelTasks,
              loadText: l10n.loadTasks,
              loadMoreText: l10n.loadMore,
              emptyText: l10n.noTasks,
              builder: (items) => _TaskList(
                tasks: _failedOnly
                    ? items.where((task) => task.isFailed).toList()
                    : items,
                emptyText: l10n.noTasks,
                failedOnly: _failedOnly,
                onFailedOnlyChanged: (on) => setState(() => _failedOnly = on),
                onOpen: _openTask,
              ),
            ),
          ),
          _KeepAlive(
            child: _AsyncList<NodeLogEntry>(
              isLoading: _logsLoading,
              items: _logs,
              error: _logsError,
              hasMore: _logsHasMore,
              onLoad: () => _loadLogs(reset: true),
              onLoadMore: _loadLogs,
              onCancel: _cancelLogs,
              loadText: l10n.loadLogs,
              loadMoreText: l10n.loadMore,
              emptyText: l10n.noLogs,
              builder: (items) => _LogList(logs: items),
            ),
          ),
        ],
      ),
    );
  }
}

/// Keeps a tab's list (scroll offset, loaded pages) alive while the other tab
/// is shown.
class _KeepAlive extends StatefulWidget {
  const _KeepAlive({required this.child});

  final Widget child;

  @override
  State<_KeepAlive> createState() => _KeepAliveState();
}

class _KeepAliveState extends State<_KeepAlive>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

class _AsyncList<T> extends StatelessWidget {
  const _AsyncList({
    required this.isLoading,
    required this.items,
    required this.error,
    required this.hasMore,
    required this.onLoad,
    required this.onLoadMore,
    required this.onCancel,
    required this.loadText,
    required this.loadMoreText,
    required this.emptyText,
    required this.builder,
  });

  final bool isLoading;
  final List<T>? items;
  final Object? error;
  final bool hasMore;
  final VoidCallback onLoad;
  final VoidCallback onLoadMore;
  final VoidCallback onCancel;
  final String loadText;
  final String loadMoreText;
  final String emptyText;
  final Widget Function(List<T> items) builder;

  @override
  Widget build(BuildContext context) {
    // Pages already on screen stay put while more are loading; the footer
    // shows the progress.
    if (isLoading && (this.items?.isEmpty ?? true)) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text(loadText),
            const SizedBox(height: 12),
            TextButton(onPressed: onCancel, child: Text(context.l10n.cancel)),
          ],
        ),
      );
    }

    final error = this.error;
    final items = this.items;
    final hasItems = items != null && items.isNotEmpty;
    if (error != null && !hasItems) {
      return ErrorState(
        message: localizedError(context.l10n, error),
        onRetry: onLoad,
      );
    }

    if (items == null) {
      return Center(
        child: FilledButton.icon(
          onPressed: onLoad,
          icon: const Icon(Icons.article_rounded),
          label: Text(loadText),
        ),
      );
    }

    if (items.isEmpty) {
      return Center(child: Text(emptyText));
    }

    return Column(
      children: [
        Expanded(child: builder(items)),
        _ListFooter(
          isLoading: isLoading,
          hasMore: hasMore,
          error: error,
          onLoadMore: onLoadMore,
          onCancel: onCancel,
          loadMoreText: loadMoreText,
        ),
      ],
    );
  }
}

class _ListFooter extends StatelessWidget {
  const _ListFooter({
    required this.isLoading,
    required this.hasMore,
    required this.error,
    required this.onLoadMore,
    required this.onCancel,
    required this.loadMoreText,
  });

  final bool isLoading;
  final bool hasMore;
  final Object? error;
  final VoidCallback onLoadMore;
  final VoidCallback onCancel;
  final String loadMoreText;

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 12),
              Text(context.l10n.loadMore),
              const SizedBox(width: 12),
              TextButton(onPressed: onCancel, child: Text(context.l10n.cancel)),
            ],
          ),
        ),
      );
    }

    if (error != null) {
      return SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                liveRegion: true,
                child: Text(
                  localizedError(context.l10n, error!),
                  key: const Key('listLoadMoreError'),
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: 8),
              FilledButton.tonalIcon(
                onPressed: onLoadMore,
                icon: const Icon(Icons.refresh_rounded),
                label: Text(context.l10n.retry),
              ),
            ],
          ),
        ),
      );
    }

    if (!hasMore) {
      return const SizedBox.shrink();
    }

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: OutlinedButton.icon(
          onPressed: onLoadMore,
          icon: const Icon(Icons.expand_more_rounded),
          label: Text(loadMoreText),
        ),
      ),
    );
  }
}

class _TaskList extends StatelessWidget {
  const _TaskList({
    required this.tasks,
    required this.emptyText,
    required this.failedOnly,
    required this.onFailedOnlyChanged,
    required this.onOpen,
  });

  final List<NodeTask> tasks;
  final String emptyText;
  final bool failedOnly;
  final ValueChanged<bool> onFailedOnlyChanged;
  final ValueChanged<NodeTask> onOpen;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: FilterChip(
              key: const Key('failedTasksChip'),
              label: Text(context.l10n.failedOnly),
              selected: failedOnly,
              onSelected: onFailedOnlyChanged,
            ),
          ),
        ),
        Expanded(
          child: tasks.isEmpty
              ? Center(child: Text(emptyText))
              : ListView.builder(
                  key: const PageStorageKey<String>('nodeTasksList'),
                  padding: pageScrollPadding(context),
                  itemCount: tasks.length,
                  itemBuilder: (context, index) =>
                      TaskRow(task: tasks[index], onOpen: onOpen),
                ),
        ),
      ],
    );
  }
}

class _LogList extends StatelessWidget {
  const _LogList({required this.logs});

  final List<NodeLogEntry> logs;

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(
      context,
    ).textTheme.bodySmall!.copyWith(fontFamily: kMonoFamily);
    final p = context.b.p;
    return SelectionArea(
      child: ListView.builder(
        key: const PageStorageKey<String>('nodeLogsList'),
        padding: pageScrollPadding(context),
        itemCount: logs.length,
        itemBuilder: (context, index) {
          final log = logs[index];
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text(
              log.text,
              style: base.copyWith(
                color: switch (log.severity) {
                  LogSeverity.error => p.bad,
                  LogSeverity.warning => p.warn,
                  LogSeverity.normal => null,
                },
              ),
            ),
          );
        },
      ),
    );
  }
}
