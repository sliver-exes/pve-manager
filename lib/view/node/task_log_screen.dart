import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:pve_manager/app/app_links.dart';
import 'package:pve_manager/core/l10n/l10n_extensions.dart';
import 'package:pve_manager/core/widgets/error_state.dart';
import 'package:pve_manager/core/widgets/status_pill.dart';
import 'package:pve_manager/data/models/node_task.dart';
import 'package:pve_manager/data/models/pve_admin.dart';
import 'package:pve_manager/data/services/proxmox_client.dart';
import 'package:pve_manager/ui/b_theme_extensions.dart';
import 'package:pve_manager/ui/tokens.dart';
import 'package:pve_manager/ui/widgets/b_app_bar.dart';
import 'package:pve_manager/ui/widgets/b_dialog.dart';

/// Most lines the task log keeps in memory; older ones are dropped first.
const int kLogLineCap = 5000;

enum _LogAction { copy, share, refresh }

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

class _TaskLogScreenState extends State<TaskLogScreen>
    with WidgetsBindingObserver {
  static const int _pageSize = 2000;

  List<TaskLogLine>? _lines;
  // Index (0-based, in the task log) of the first kept line, and of the next
  // line the poll asks for.
  var _firstIndex = 0;
  var _nextIndex = 0;
  var _loadingEarlier = false;
  var _loading = false;
  // A refresh asked while a load was running: runs once after it.
  var _queued = false;
  // Set while this screen moves the list itself, so that is not read as the
  // user scrolling away.
  var _jumping = false;
  Object? _error;
  // What the inline error banner retries.
  var _errorFromEarlier = false;
  late bool _running = widget.task.isRunning;
  var _stopping = false;
  String? _exitStatus;
  Timer? _timer;
  final ScrollController _scroll = ScrollController();
  // Keeps the view at the newest line while the task runs.
  late bool _follow = widget.task.isRunning;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_load());
    _startTimer();
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = null;
    if (_running) {
      _timer = Timer.periodic(widget.refreshInterval, (_) => _load());
    }
  }

  // No polling while the app is in the background.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (_running && _timer == null) {
        unawaited(_load());
        _startTimer();
      }
    } else {
      _timer?.cancel();
      _timer = null;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    // One load at a time (poll, refresh and load-earlier share the line
    // indexes): a request made meanwhile runs once afterwards.
    if (_loading || _loadingEarlier) {
      _queued = true;
      return;
    }
    _loading = true;
    try {
      // Status first: a task that ends during this poll then has its last
      // lines in the log we read next.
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
      final first = _lines == null;
      var from = _nextIndex;
      var fresh = <TaskLogLine>[];
      var firstIndex = _firstIndex;
      if (first) {
        // Read from the top; a log that fits in one page costs one request.
        fresh = await _readFrom(0, _pageSize);
        if (fresh.length >= _pageSize) {
          // Long log: show only its tail.
          final total = await _findTotal(fresh.length);
          firstIndex = total > _pageSize ? total - _pageSize : 0;
          from = firstIndex;
          fresh = await _readFrom(from, kLogLineCap);
        }
      } else {
        fresh = await _readFrom(from, kLogLineCap);
      }
      if (!mounted) return;
      final changed =
          first ||
          fresh.isNotEmpty ||
          running != _running ||
          (exit != null && exit != _exitStatus) ||
          _error != null;
      if (changed) {
        setState(() {
          final lines = _lines ?? <TaskLogLine>[];
          if (first) {
            _firstIndex = firstIndex;
            _nextIndex = firstIndex;
          }
          lines.addAll(fresh);
          _nextIndex += fresh.length;
          if (lines.length > kLogLineCap) {
            final drop = lines.length - kLogLineCap;
            lines.removeRange(0, drop);
            _firstIndex += drop;
          }
          _lines = lines;
          _error = null;
          _running = running;
          _exitStatus = exit ?? _exitStatus;
        });
        if (fresh.isNotEmpty) {
          _scrollToEnd();
        }
      }
      if (!running) {
        _timer?.cancel();
      }
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _errorFromEarlier = false;
      });
    } finally {
      _loading = false;
      _runQueued();
    }
  }

  void _runQueued() {
    if (_queued && mounted) {
      _queued = false;
      unawaited(_load());
    }
  }

  /// Reads pages from line [start] until a short page, at most [max] lines.
  Future<List<TaskLogLine>> _readFrom(int start, int max) async {
    final out = <TaskLogLine>[];
    while (out.length < max) {
      final want = max - out.length < _pageSize ? max - out.length : _pageSize;
      final page = await widget.client.getTaskLog(
        widget.node,
        widget.task.upid,
        start: start + out.length,
        limit: want,
      );
      out.addAll(page);
      if (page.length < want) {
        break;
      }
    }
    return out;
  }

  /// Number of lines in the log, given that it has at least [known]. The log
  /// API answers an empty page past the end, so one-line probes at doubling
  /// offsets and then a bisection find it without reading the whole log.
  Future<int> _findTotal(int known) async {
    Future<bool> exists(int index) async {
      final page = await widget.client.getTaskLog(
        widget.node,
        widget.task.upid,
        start: index,
        limit: 1,
      );
      return page.isNotEmpty;
    }

    var low = known; // lines [0, low) exist
    var high = low * 2;
    while (await exists(high)) {
      low = high + 1;
      high *= 2;
    }
    // Index `low - 1` exists, index `high` does not.
    while (low < high) {
      final mid = (low + high) ~/ 2;
      if (await exists(mid)) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    return low;
  }

  Future<void> _loadEarlier() async {
    final lines = _lines;
    if (lines == null || _firstIndex == 0 || _loadingEarlier || _loading) {
      return;
    }
    _loadingEarlier = true;
    final before = _scroll.hasClients ? _scroll.position : null;
    final oldPixels = before?.pixels ?? 0;
    final oldMax = before?.maxScrollExtent ?? 0;
    try {
      final start = _firstIndex > _pageSize ? _firstIndex - _pageSize : 0;
      final page = await widget.client.getTaskLog(
        widget.node,
        widget.task.upid,
        start: start,
        limit: _firstIndex - start,
      );
      if (!mounted) return;
      setState(() {
        lines.insertAll(0, page);
        _firstIndex = start;
        _error = null;
      });
      // Keep the lines the user was reading where they were.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _scroll.hasClients) {
          final grown = _scroll.position.maxScrollExtent - oldMax;
          _jumpTo(oldPixels + grown);
        }
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _errorFromEarlier = true;
      });
    } finally {
      _loadingEarlier = false;
      _runQueued();
    }
  }

  // Earlier pages are only offered while the whole log still fits the cap.
  bool get _canLoadEarlier =>
      _firstIndex > 0 && (_lines?.length ?? 0) + _pageSize <= kLogLineCap;

  void _scrollToEnd() {
    if (!_follow) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _follow && _scroll.hasClients) {
        _jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  void _jumpTo(double offset) {
    _jumping = true;
    try {
      _scroll.jumpTo(offset.clamp(0, _scroll.position.maxScrollExtent));
    } finally {
      _jumping = false;
    }
  }

  // Follow pauses when the user scrolls up and resumes at the bottom.
  bool _onScroll(ScrollNotification n) {
    if (_jumping ||
        n.depth != 0 ||
        n is! ScrollUpdateNotification && n is! ScrollEndNotification) {
      return false;
    }
    final atBottom = n.metrics.maxScrollExtent - n.metrics.pixels <= 24;
    if (!atBottom && _follow) {
      setState(() => _follow = false);
    } else if (atBottom && !_follow && _running) {
      setState(() => _follow = true);
    }
    return false;
  }

  void _runAction(_LogAction action) {
    switch (action) {
      case _LogAction.copy:
        unawaited(_copy());
      case _LogAction.share:
        unawaited(_share());
      case _LogAction.refresh:
        unawaited(_load());
    }
  }

  String get _logText =>
      (_lines ?? const <TaskLogLine>[]).map((line) => line.text).join('\n');

  Future<void> _copy() async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(ClipboardData(text: _logText));
    messenger.showSnackBar(SnackBar(content: Text(l10n.taskLogCopied)));
  }

  Future<void> _share() async {
    final shared = await AppLinkBridge.share(
      _logText,
      subject: '${widget.task.type} ${widget.task.upid}',
    );
    if (!shared && mounted) {
      // No share sheet here: fall back to the clipboard.
      await _copy();
    }
  }

  Future<void> _stop() async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showBDialog<bool>(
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
      body = ErrorState(message: localizedError(l10n, _error!), onRetry: _load);
    } else if (lines == null) {
      body = const Center(child: CircularProgressIndicator());
    } else if (lines.isEmpty) {
      final error = _error;
      body = error == null
          ? Center(child: Text(l10n.taskLogEmpty))
          : Column(
              children: [
                _ErrorBanner(
                  message: localizedError(l10n, error),
                  retryText: l10n.retry,
                  onRetry: _load,
                ),
                Expanded(child: Center(child: Text(l10n.taskLogEmpty))),
              ],
            );
    } else {
      final view = _LogView(
        lines: lines,
        controller: _scroll,
        onLoadEarlier: _canLoadEarlier ? _loadEarlier : null,
        loadEarlierText: l10n.loadMore,
      );
      final error = _error;
      body = NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: error == null
            ? view
            : Column(
                children: [
                  _ErrorBanner(
                    message: localizedError(l10n, error),
                    retryText: l10n.retry,
                    onRetry: _errorFromEarlier ? _loadEarlier : _load,
                  ),
                  Expanded(child: view),
                ],
              ),
      );
    }
    // Copy, share and refresh move into a menu when the bar is narrow or the
    // text is scaled, so stop and follow always stay visible.
    final compact =
        MediaQuery.sizeOf(context).width < 480 ||
        MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final hasLines = lines != null && lines.isNotEmpty;
    return Scaffold(
      appBar: BAppBar(
        title: Text(
          '${l10n.taskLog} - ${widget.task.type}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Center(
              // Long statuses shrink instead of pushing the buttons off.
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 96),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: StatusPill(
                    status: _running
                        ? 'running'
                        : (_exitStatus ?? widget.task.status),
                  ),
                ),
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
            key: const Key('taskFollowButton'),
            tooltip: _follow ? l10n.taskFollowPause : l10n.taskFollow,
            isSelected: _follow,
            onPressed: () {
              setState(() => _follow = !_follow);
              _scrollToEnd();
            },
            icon: const Icon(Icons.vertical_align_bottom_rounded),
            selectedIcon: const Icon(Icons.arrow_circle_down_rounded),
          ),
          if (compact)
            PopupMenuButton<_LogAction>(
              key: const Key('taskMoreButton'),
              tooltip: l10n.taskMoreActions,
              onSelected: _runAction,
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: _LogAction.copy,
                  enabled: hasLines,
                  child: Text(l10n.taskCopyLog),
                ),
                PopupMenuItem(
                  value: _LogAction.share,
                  enabled: hasLines,
                  child: Text(l10n.taskShareLog),
                ),
                PopupMenuItem(
                  value: _LogAction.refresh,
                  child: Text(l10n.refresh),
                ),
              ],
            )
          else ...[
            IconButton(
              key: const Key('taskCopyButton'),
              tooltip: l10n.taskCopyLog,
              onPressed: hasLines ? _copy : null,
              icon: const Icon(Icons.copy_rounded),
            ),
            IconButton(
              key: const Key('taskShareButton'),
              tooltip: l10n.taskShareLog,
              onPressed: hasLines ? _share : null,
              icon: const Icon(Icons.share_rounded),
            ),
            IconButton(
              tooltip: l10n.refresh,
              onPressed: _load,
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ],
      ),
      body: body,
    );
  }
}

/// The log lines: one mono [Text] per line in a lazy list, selectable through
/// a single [SelectionArea] around the whole list.
class _LogView extends StatelessWidget {
  const _LogView({
    required this.lines,
    required this.controller,
    required this.loadEarlierText,
    this.onLoadEarlier,
  });

  final List<TaskLogLine> lines;
  final ScrollController controller;
  final VoidCallback? onLoadEarlier;
  final String loadEarlierText;

  @override
  Widget build(BuildContext context) {
    final b = context.b;
    final style = TextStyle(
      fontFamily: kMonoFamily,
      fontSize: 12,
      height: 18 / 12,
      color: b.fg2,
    );
    final offset = onLoadEarlier == null ? 0 : 1;
    return SelectionArea(
      child: ListView.builder(
        key: const Key('taskLogList'),
        controller: controller,
        padding: const EdgeInsets.all(AppSpace.md),
        itemCount: lines.length + offset,
        itemBuilder: (_, i) {
          if (offset == 1 && i == 0) {
            return Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                key: const Key('taskLogLoadEarlier'),
                onPressed: onLoadEarlier,
                child: Text(loadEarlierText),
              ),
            );
          }
          return Text(lines[i - offset].text, style: style);
        },
      ),
    );
  }
}

/// Inline failure notice above a log that keeps its lines.
class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({
    required this.message,
    required this.retryText,
    required this.onRetry,
  });

  final String message;
  final String retryText;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final b = context.b;
    return Semantics(
      liveRegion: true,
      container: true,
      child: Material(
        color: b.p.bad.withValues(alpha: 0.12),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.md,
            vertical: AppSpace.xs,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  message,
                  key: const Key('taskLogErrorBanner'),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              TextButton(
                key: const Key('taskLogRetry'),
                onPressed: onRetry,
                child: Text(retryText),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
