import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:pve_manager/core/alerts/hardware_alerts.dart';
import 'package:pve_manager/core/alerts/node_alert_store.dart';
import 'package:pve_manager/core/l10n/l10n_extensions.dart';
import 'package:pve_manager/core/refresh/refresh_scheduler.dart';
import 'package:pve_manager/core/ui/scroll_padding.dart';
import 'package:pve_manager/core/utils/formatters.dart';
import 'package:pve_manager/core/widgets/copyable_text.dart';
import 'package:pve_manager/core/widgets/error_state.dart';
import 'package:pve_manager/core/widgets/hardware_alert_banner.dart';
import 'package:pve_manager/core/widgets/performance_history_card.dart';
import 'package:pve_manager/core/widgets/usage_line.dart';
import 'package:pve_manager/data/models/node_hardware.dart';
import 'package:pve_manager/data/models/node_power_action.dart';
import 'package:pve_manager/data/models/node_rrd_point.dart';
import 'package:pve_manager/data/models/node_status.dart';
import 'package:pve_manager/data/models/pve_node.dart';
import 'package:pve_manager/data/repositories/app_settings_repository.dart';
import 'package:pve_manager/data/services/node_hardware_probe.dart';
import 'package:pve_manager/data/services/proxmox_client.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';
import 'package:pve_manager/ui/b_theme_extensions.dart';
import 'package:pve_manager/ui/tokens.dart';
import 'package:pve_manager/ui/widgets/b_app_bar.dart';
import 'package:pve_manager/ui/widgets/b_chip.dart';
import 'package:pve_manager/ui/widgets/b_dialog.dart';
import 'package:pve_manager/ui/widgets/b_progress.dart';
import 'package:pve_manager/ui/widgets/b_row.dart';
import 'package:pve_manager/ui/widgets/b_section.dart';
import 'package:pve_manager/ui/widgets/b_sheet.dart';
import 'package:pve_manager/ui/widgets/b_tab_bar.dart';
import 'package:pve_manager/view/local_terminal_screen.dart';
import 'package:pve_manager/view/node/node_tasks_logs_screen.dart';

class NodeDetailScreen extends StatefulWidget {
  const NodeDetailScreen({
    required this.client,
    required this.node,
    required this.autoRefreshIntervalListenable,
    this.embedded = false,
    super.key,
  });

  final ProxmoxClient client;
  final PveNode node;
  final ValueListenable<Duration> autoRefreshIntervalListenable;
  final bool embedded;

  @override
  State<NodeDetailScreen> createState() => _NodeDetailScreenState();
}

/// Clock of the history refetch gate; tests replace it.
@visibleForTesting
DateTime Function() nodeHistoryNow = DateTime.now;

/// Spacing of the RRD samples per timeframe, the same table as the guest
/// detail screen (`_sampleStep` there): PVE 9 keeps 1 min, 30 min, 6 h and
/// 1 week archives (pve-cluster src/pmxcfs/status.c:1216-1219) and serves
/// hour/day at 1 min, week/month at 30 min, year at 6 h (src/PVE/RRD.pm:64-71).
/// Older servers answer at coarser steps, so these only ever refetch a little
/// early.
const Map<String, Duration> _sampleStep = <String, Duration>{
  'hour': Duration(minutes: 1),
  'day': Duration(minutes: 1),
  'week': Duration(minutes: 30),
  'month': Duration(minutes: 30),
  'year': Duration(hours: 6),
};

/// What the status cards show; a new instance per visible change.
@immutable
class _StatusView {
  const _StatusView(this.status, this.thermal, this.diskLoading);

  final NodeStatus status;
  final NodeThermalState thermal;
  final bool diskLoading;

  @override
  bool operator ==(Object other) =>
      other is _StatusView &&
      identical(other.status, status) &&
      identical(other.thermal, thermal) &&
      other.diskLoading == diskLoading;

  @override
  int get hashCode => Object.hash(
    identityHashCode(status),
    identityHashCode(thermal),
    diskLoading,
  );
}

/// What the hardware probe knows right now. A new instance per change, so the
/// notifier below only fires when something the cards show has changed.
@immutable
class _ProbeView {
  const _ProbeView({
    this.state = NodeHardwareProbeState.idle,
    this.hardware,
    this.failure,
    this.alerts = const <HardwareAlert>[],
  });

  final NodeHardwareProbeState state;
  final NodeHardware? hardware;
  final ProbeFailure? failure;
  final List<HardwareAlert> alerts;
}

class _NodeDetailScreenState extends State<NodeDetailScreen> {
  RefreshScheduler? _scheduler;

  // Loads in flight, and the id of the newest status load; only the newest may
  // publish.
  int _detailsInFlight = 0;
  Future<Object?>? _inFlight;
  int _detailGeneration = 0;
  int _historyGeneration = 0;

  NodeStatus? _status;
  NodeThermalState _thermalState = const NodeThermalState.empty();
  int _statusFingerprint = 0;
  PerformanceHistoryData? _history;
  DateTime? _historyFetchedAt;
  Object? _error;

  bool _isExtendedThermalLoading = false;
  int _extendedThermalGeneration = 0;
  NodeThermalState? _extendedThermalState;
  String _timeframe = 'hour';
  NodeHardwareProbe? _probe;
  HardwareAlertTracker _alertTracker = HardwareAlertTracker();
  AlertThresholds _thresholds = const AlertThresholds();
  NodeHardware? _evaluatedHardware;
  List<HardwareAlert> _alerts = const <HardwareAlert>[];
  final ValueNotifier<_ProbeView> _probeView = ValueNotifier<_ProbeView>(
    const _ProbeView(),
  );

  // Ticks only touch these: the status cards and the history card listen to
  // them, so the rest of the screen is not rebuilt.
  final ValueNotifier<_StatusView?> _statusView = ValueNotifier<_StatusView?>(
    null,
  );
  final ValueNotifier<PerformanceHistoryData?> _historyView =
      ValueNotifier<PerformanceHistoryData?>(null);

  static const _timeframes = <String>['hour', 'day', 'week', 'month', 'year'];

  @override
  void initState() {
    super.initState();
    unawaited(_loadInitial());
    widget.autoRefreshIntervalListenable.addListener(_startRefreshTimer);
    _startRefreshTimer();
    unawaited(_startHardwareProbe());
  }

  /// Opens one probe session for this visit, unless disabled in Settings.
  Future<void> _startHardwareProbe() async {
    var enabled = true;
    try {
      enabled = await AppSettingsRepository.instance.getHardwareProbeEnabled();
    } on Object {
      enabled = true;
    }
    if (!enabled || !mounted || _probe != null) {
      return;
    }
    try {
      _thresholds = await AppSettingsRepository.instance.getAlertThresholds();
    } on Object {
      _thresholds = const AlertThresholds();
    }
    if (!mounted || _probe != null) {
      return;
    }
    _alertTracker = HardwareAlertTracker();
    _evaluatedHardware = null;
    final client = widget.client;
    final node = widget.node.name;
    final probe = NodeHardwareProbe(
      transportFactory: () => NodeShellProbeTransport.open(client, node),
      shouldRun: () => mounted && (ModalRoute.of(context)?.isCurrent ?? true),
    );
    _probe = probe;
    probe.addListener(() {
      if (mounted) {
        _evaluateAlerts(probe);
        _publishProbe(probe);
      }
    });
    await probe.start();
  }

  /// Hands the probe's current reading to the cards that show it. Does
  /// nothing when none of the shown values changed.
  void _publishProbe(NodeHardwareProbe probe) {
    final current = _probeView.value;
    if (current.state == probe.state &&
        identical(current.hardware, probe.hardware) &&
        current.failure == probe.failure &&
        identical(current.alerts, _alerts)) {
      return;
    }
    _probeView.value = _ProbeView(
      state: probe.state,
      hardware: probe.hardware,
      failure: probe.failure,
      alerts: _alerts,
    );
  }

  /// Evaluates each new probe reading of this visit and publishes the result
  /// for the node list badge.
  void _evaluateAlerts(NodeHardwareProbe probe) {
    final hardware = probe.hardware;
    if (probe.state != NodeHardwareProbeState.available ||
        hardware == null ||
        identical(hardware, _evaluatedHardware)) {
      return;
    }
    _evaluatedHardware = hardware;
    _alerts = _alertTracker.evaluate(hardware, _thresholds);
    NodeAlertStore.instance.update(
      widget.client.origin,
      widget.node.name,
      _alerts,
    );
  }

  Future<void> _restartHardwareProbe() async {
    _alerts = const <HardwareAlert>[];
    _probe?.dispose();
    _probe = null;
    _probeView.value = const _ProbeView();
    await _startHardwareProbe();
  }

  @override
  void didUpdateWidget(NodeDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.node.name != widget.node.name ||
        oldWidget.client != widget.client) {
      _extendedThermalGeneration++;
      _isExtendedThermalLoading = false;
      _extendedThermalState = null;
      _status = null;
      _history = null;
      _historyFetchedAt = null;
      _statusView.value = null;
      _historyView.value = null;
      _historyGeneration++;
      _error = null;
      _statusFingerprint = 0;
      unawaited(_loadInitial());
      unawaited(_restartHardwareProbe());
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
    _probe?.dispose();
    _probeView.dispose();
    _statusView.dispose();
    _historyView.dispose();
    super.dispose();
  }

  void _startRefreshTimer() {
    final scheduler = _scheduler ??= RefreshScheduler(
      interval: () => widget.autoRefreshIntervalListenable.value,
      isVisible: () => mounted && (ModalRoute.of(context)?.isCurrent ?? true),
      // A tick asks for /status, and for the history once a new RRD sample
      // can exist (see [_historyDue]); mount, a timeframe change and a pull
      // to refresh always fetch it.
      onTick: () => _refresh(history: _historyDue),
    );
    scheduler.start();
  }

  /// A new RRD sample can only exist one step after the last successful fetch
  /// for the shown timeframe. Stays true after a failed fetch, so the next
  /// tick retries it.
  bool get _historyDue {
    final at = _historyFetchedAt;
    if (at == null) {
      return true;
    }
    final step = _sampleStep[_timeframe] ?? const Duration(minutes: 1);
    return nodeHistoryNow().difference(at) >= step;
  }

  /// First load: status and history together. A failure only matters while
  /// there is nothing to show yet.
  Future<void> _loadInitial() async {
    final failure = await _load(history: true);
    if (failure != null && mounted && _status == null) {
      setState(() => _error = failure);
    }
  }

  /// Fetches /status (and the RRD history when [history]) and publishes what
  /// changed. Returns the error, or null when it worked.
  Future<Object?> _load({required bool history}) {
    final future = _loadNow(history: history);
    _inFlight = future;
    return future;
  }

  Future<Object?> _loadNow({required bool history}) async {
    final generation = ++_detailGeneration;
    _detailsInFlight++;
    try {
      final timeframe = _timeframe;
      // A tick that recovers from a failed first load must also bring the
      // history, which is otherwise only fetched on mount.
      final withHistory = history || _history == null;
      final results = await Future.wait<Object?>([
        widget.client.getNodeStatus(widget.node.name),
        // A failing history fetch must not hold back the status.
        if (withHistory)
          _fetchHistory(
            timeframe,
          ).then<Object?>((_) => null, onError: (Object _) => null),
      ]);
      final status = results[0] as NodeStatus;
      if (!mounted || generation != _detailGeneration) {
        return null;
      }
      _publishStatus(status);
      return null;
    } on Object catch (error) {
      return error;
    } finally {
      _detailsInFlight--;
    }
  }

  void _publishStatus(NodeStatus status) {
    final cached =
        _extendedThermalState ??
        widget.client.cachedNodeThermalState(widget.node.name);
    if (_extendedThermalState == null && cached != null) {
      _extendedThermalState = cached;
    }
    final thermal = cached == null || cached.isEmpty
        ? status.thermalState
        : cached;
    final fingerprint = _fingerprint(status, thermal);
    final changed = _status == null || fingerprint != _statusFingerprint;
    _loadExtendedThermalStateInBackground();
    if (!changed && _error == null) {
      return;
    }
    final first = _status == null;
    _status = status;
    _thermalState = thermal;
    _statusFingerprint = fingerprint;
    if (first || _error != null) {
      // Leaves the spinner or the error state: the body itself changes.
      setState(() {
        _error = null;
        _syncStatusView();
      });
    } else {
      _syncStatusView();
    }
  }

  /// Hands the current status to the cards that show it; does nothing when
  /// what they show is the same.
  void _syncStatusView() {
    final status = _status;
    if (status == null) {
      _statusView.value = null;
      return;
    }
    final next = _StatusView(
      status,
      _thermalState,
      _isExtendedThermalLoading &&
          _shouldLoadExtendedThermalState(_thermalState),
    );
    if (_statusView.value != next) {
      _statusView.value = next;
    }
  }

  /// Fetches the RRD history for [timeframe] and swaps it in when it differs
  /// from what is shown (equal data keeps the same series, so nothing
  /// repaints).
  Future<void> _fetchHistory(String timeframe) async {
    final generation = ++_historyGeneration;
    final points = await widget.client.getNodeRrdData(
      widget.node.name,
      timeframe: timeframe,
    );
    if (!mounted ||
        generation != _historyGeneration ||
        timeframe != _timeframe) {
      return;
    }
    _historyFetchedAt = nodeHistoryNow();
    final next = PerformanceHistoryData.reuse(
      _history,
      PerformanceHistoryData.fromPoints(_historyPoints(points)),
    );
    if (identical(next, _history) || _sameHistory(_history, next)) {
      return;
    }
    _history = next;
    _historyView.value = next;
  }

  /// Returns false when the refresh failed (drives the retry backoff) and
  /// null when it was skipped because a load is already running. With [wait]
  /// (a pull to refresh) it waits for the running load and then loads again,
  /// so the gesture always ends with fresh data.
  Future<bool?> _refresh({bool history = true, bool wait = false}) async {
    while (_detailsInFlight > 0) {
      if (!wait) {
        return null;
      }
      await _inFlight;
      if (!mounted) {
        return null;
      }
    }
    final error = await _load(history: history);
    return error == null;
  }

  void _loadExtendedThermalStateInBackground() {
    if (!widget.client.isNodeThermalStateStale(widget.node.name) ||
        _isExtendedThermalLoading) {
      return;
    }

    _isExtendedThermalLoading = true;
    final generation = ++_extendedThermalGeneration;
    unawaited(_loadExtendedThermalState(generation));
  }

  Future<void> _loadExtendedThermalState(int generation) async {
    try {
      final extendedThermalState = await widget.client.getNodeThermalState(
        widget.node.name,
        refresh: true,
      );
      if (!mounted ||
          generation != _extendedThermalGeneration ||
          extendedThermalState.isEmpty) {
        return;
      }

      _extendedThermalState = extendedThermalState;
      final status = _status;
      if (status != null) {
        _thermalState = extendedThermalState;
        _statusFingerprint = _fingerprint(status, extendedThermalState);
      }
    } on Object {
      // Extended SMART temperatures are best-effort and should not block details.
    } finally {
      if (mounted && generation == _extendedThermalGeneration) {
        // Only the system card shows this, and only when it actually changed.
        _isExtendedThermalLoading = false;
        _syncStatusView();
      }
    }
  }

  void _setTimeframe(String value) {
    if (_timeframe == value) {
      return;
    }

    final previous = _timeframe;
    _historyFetchedAt = null;
    setState(() => _timeframe = value);
    unawaited(_reloadHistory(value, previous));
  }

  Future<void> _reloadHistory(String timeframe, String previous) async {
    try {
      await _fetchHistory(timeframe);
    } on Object {
      // The old history is still on screen: put its tab back instead of
      // showing the new tab over the old timeframe's data.
      if (mounted && _timeframe == timeframe) {
        setState(() => _timeframe = previous);
      }
    }
  }

  Future<void> _openTasksLogs() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) =>
            NodeTasksLogsScreen(client: widget.client, node: widget.node),
      ),
    );
    if (mounted) {
      await _refresh(history: false);
    }
  }

  Future<void> _openTerminal() async {
    try {
      await Navigator.of(context, rootNavigator: true).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => LocalTerminalScreen.node(
            title: context.l10n.terminalTitle(widget.node.name),
            client: widget.client,
            node: widget.node.name,
          ),
        ),
      );
      if (mounted) {
        await _refresh(history: false);
      }
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(localizedError(context.l10n, error))),
      );
    }
  }

  Future<void> _showPowerActions() async {
    final action = await showBSheet<NodePowerAction>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final action in NodePowerAction.values)
              BRow(
                leading: Icon(action.icon),
                title: Text(action.localizedLabel(context.l10n)),
                divider: false,
                onTap: () => Navigator.of(context).pop(action),
              ),
          ],
        ),
      ),
    );

    if (action == null || !mounted) {
      return;
    }

    final confirmed = await showBDialog<bool>(
      context: context,
      builder: (context) {
        final label = action.localizedLabel(context.l10n);
        return BDialog(
          title: Text(label),
          content: Text(context.l10n.nodePowerConfirm(widget.node.name, label)),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(context.l10n.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(context.l10n.confirm),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) {
      return;
    }

    try {
      await widget.client.executeNodePowerAction(widget.node.name, action);
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.l10n.powerRequestSent(action.localizedLabel(context.l10n)),
          ),
        ),
      );
      await _refresh(history: false);
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(localizedError(context.l10n, error))),
      );
    }
  }

  Widget _body(BuildContext context, AppLocalizations l10n) {
    final status = _status;
    if (status == null) {
      final error = _error;
      if (error != null) {
        return ErrorState(
          message: localizedError(l10n, error),
          onRetry: () async {
            setState(() => _error = null);
            await _loadInitial();
          },
        );
      }
      return Center(
        child: CircularProgressIndicator(semanticsLabel: l10n.progressLoading),
      );
    }

    final labels = <String>[
      for (final value in _timeframes) _timeframeLabel(l10n, value),
    ];
    final sections = <Widget Function(BuildContext)>[
      // Index 0 and 2 (banner, hardware) own their bottom gap, see
      // [_selfSpacedSections]: when empty they leave no blank space.
      (_) => ValueListenableBuilder<_ProbeView>(
        valueListenable: _probeView,
        builder: (_, view, _) =>
            HardwareAlertBanner(alerts: view.alerts, thresholds: _thresholds),
      ),
      (_) => ValueListenableBuilder<_StatusView?>(
        valueListenable: _statusView,
        builder: (_, data, _) => data == null
            ? const SizedBox.shrink()
            : ValueListenableBuilder<_ProbeView>(
                valueListenable: _probeView,
                builder: (_, view, _) => _SystemInfoCard(
                  status: data.status,
                  thermalState: data.thermal,
                  probeHardware: view.hardware,
                  isDiskDetailsLoading: data.diskLoading,
                ),
              ),
      ),
      (_) => ValueListenableBuilder<_StatusView?>(
        valueListenable: _statusView,
        builder: (_, data, _) => data == null
            ? const SizedBox.shrink()
            : ValueListenableBuilder<_ProbeView>(
                valueListenable: _probeView,
                builder: (_, view, _) =>
                    _HardwareSection(view: view, thermalState: data.thermal),
              ),
      ),
      (_) => ValueListenableBuilder<_StatusView?>(
        valueListenable: _statusView,
        builder: (_, data, _) => data == null
            ? const SizedBox.shrink()
            : _ResourceUsageCard(status: data.status),
      ),
      (_) => BTabBar(
        labels: labels,
        index: _timeframes.indexOf(_timeframe),
        onChanged: (i) => _setTimeframe(_timeframes[i]),
      ),
      (_) => ValueListenableBuilder<PerformanceHistoryData?>(
        valueListenable: _historyView,
        builder: (_, history, _) => PerformanceHistoryCard.fromData(
          data: history ?? _emptyHistory,
          showDiskIo: false,
        ),
      ),
    ];

    return RefreshIndicator(
      onRefresh: () async {
        await _refresh(wait: true);
      },
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: pageScrollPadding(context),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, index) => _selfSpacedSections.contains(index)
                    ? sections[index](context)
                    : Padding(
                        padding: const EdgeInsets.only(bottom: AppSpace.md),
                        child: sections[index](context),
                      ),
                childCount: sections.length,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return Scaffold(
      appBar: BAppBar(
        automaticallyImplyLeading: !widget.embedded,
        compact: widget.embedded,
        title: Text(l10n.nodeDetails),
        actions: [
          IconButton(
            tooltip: l10n.tasksAndLogs,
            onPressed: _openTasksLogs,
            icon: const Icon(Icons.list_rounded),
          ),
          IconButton(
            tooltip: l10n.terminal,
            onPressed: _openTerminal,
            icon: const Icon(Icons.terminal_rounded),
          ),
          IconButton(
            tooltip: l10n.power,
            onPressed: _showPowerActions,
            icon: const Icon(Icons.power_settings_new_rounded),
          ),
        ],
      ),
      body: _body(context, l10n),
    );
  }
}

/// Sections that can render nothing and therefore add their own bottom gap
/// only when they show something: the alert banner and the hardware block.
const Set<int> _selfSpacedSections = {0, 2};

final PerformanceHistoryData _emptyHistory = PerformanceHistoryData.fromPoints(
  const <PerformanceHistoryPoint>[],
);

List<PerformanceHistoryPoint> _historyPoints(List<NodeRrdPoint> points) {
  return <PerformanceHistoryPoint>[
    for (final point in points)
      PerformanceHistoryPoint(
        time: point.time,
        cpu: point.cpu,
        memoryUsed: point.memoryUsed,
        memoryTotal: point.memoryTotal,
        netIn: point.netIn,
        netOut: point.netOut,
        diskRead: point.diskRead,
        diskWrite: point.diskWrite,
      ),
  ];
}

bool _sameHistory(PerformanceHistoryData? a, PerformanceHistoryData b) =>
    a != null &&
    identical(a.cpu, b.cpu) &&
    identical(a.memory, b.memory) &&
    identical(a.network, b.network) &&
    identical(a.diskIo, b.diskIo) &&
    a.memoryTotal == b.memoryTotal;

/// Everything the cards show from a status reading, as one int, so a refresh
/// with the same numbers does not rebuild.
int _fingerprint(NodeStatus status, NodeThermalState thermal) {
  final cpuInfo = status.cpuInfo;
  return Object.hash(
    status.cpu,
    status.memoryUsed,
    status.memoryTotal,
    status.swapUsed,
    status.swapTotal,
    status.rootUsed,
    status.rootTotal,
    status.uptime,
    Object.hashAll(status.loadAverage),
    status.pveVersion,
    status.kernelVersion,
    Object.hash(
      cpuInfo?.model,
      cpuInfo?.cores,
      cpuInfo?.cpus,
      cpuInfo?.sockets,
      cpuInfo?.mhz,
      Object.hashAll([
        for (final s in thermal.sensors)
          Object.hash(s.label, s.celsius, s.source),
      ]),
      Object.hashAll([
        for (final d in thermal.diskInfos) Object.hash(d.source, d.model),
      ]),
    ),
  );
}

String _timeframeLabel(AppLocalizations l10n, String value) {
  return switch (value) {
    'hour' => l10n.timeframeHour,
    'day' => l10n.timeframeDay,
    'week' => l10n.timeframeWeek,
    'month' => l10n.timeframeMonth,
    'year' => l10n.timeframeYear,
    _ => value,
  };
}

bool _shouldLoadExtendedThermalState(NodeThermalState thermalState) {
  if (thermalState.isEmpty) {
    return true;
  }

  final diskTemperatures = thermalState.diskTemperatures;
  if (diskTemperatures.isEmpty) {
    return true;
  }

  return !diskTemperatures.any(
    (disk) => disk.type == NodeDiskTemperatureType.sata,
  );
}

class _SystemInfoCard extends StatelessWidget {
  const _SystemInfoCard({
    required this.status,
    required this.thermalState,
    required this.isDiskDetailsLoading,
    this.probeHardware,
  });

  final NodeStatus status;
  final NodeThermalState thermalState;
  final NodeHardware? probeHardware;
  final bool isDiskDetailsLoading;

  @override
  Widget build(BuildContext context) {
    final cpuInfo = status.cpuInfo;
    final l10n = context.l10n;
    final cpuModel = cpuInfo?.model;
    final loadAverage = status.loadAverage.isEmpty
        ? '-'
        : status.loadAverage
              .take(3)
              .map((value) => value.toStringAsFixed(2))
              .join('  ');
    final diskTemperatures = thermalState.diskTemperatures;

    return _Section(
      title: l10n.systemInfo,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (cpuModel != null)
            _InfoRow(label: l10n.processor, value: cpuModel),
          _InfoRow(
            label: l10n.cpuCores,
            value: l10n.cpuCoresValue(
              cpuInfo?.cores ?? 0,
              cpuInfo?.cpus ?? 0,
              cpuInfo?.sockets ?? 0,
            ),
          ),
          _InfoRow(label: l10n.pveVersion, value: status.pveVersion ?? '-'),
          _InfoRow(
            label: l10n.kernelVersion,
            value: status.kernelVersion ?? '-',
          ),
          _InfoRow(label: l10n.uptime, value: uptime(l10n, status.uptime)),
          _InfoRow(label: l10n.loadAverage, value: loadAverage),
          _InfoRow(
            label: l10n.cpuFrequencyGhz,
            value: _formatCpuFrequency(l10n, cpuInfo),
          ),
          _InfoRow(
            label: l10n.cpuTemperature,
            value: _formatCpuTemperature(l10n, thermalState, probeHardware),
          ),
          _DiskTemperatureRows(
            diskTemperatures: diskTemperatures,
            isLoading: isDiskDetailsLoading,
          ),
        ],
      ),
    );
  }
}

class _DiskTemperatureRows extends StatelessWidget {
  const _DiskTemperatureRows({
    required this.diskTemperatures,
    required this.isLoading,
  });

  final List<NodeDiskTemperature> diskTemperatures;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final visibleDiskTemperatures = isLoading
        ? const <NodeDiskTemperature>[]
        : diskTemperatures;
    final rows = <Widget>[
      ...visibleDiskTemperatures.map(
        (disk) => _DiskTemperatureRow(
          label: _diskTemperatureLabel(l10n, disk),
          value: l10n.temperatureValue(disk.formatTemperature()),
        ),
      ),
      if (isLoading) _DiskDetailsLoadingRow(label: l10n.disk),
    ];

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 260),
      reverseDuration: const Duration(milliseconds: 180),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) {
        return FadeTransition(
          opacity: animation,
          child: SizeTransition(
            sizeFactor: animation,
            alignment: Alignment.topCenter,
            child: child,
          ),
        );
      },
      child: Column(
        key: ValueKey<String>(_diskRowsKey(visibleDiskTemperatures, isLoading)),
        children: rows,
      ),
    );
  }
}

String _diskRowsKey(
  List<NodeDiskTemperature> diskTemperatures,
  bool isLoading,
) {
  final rowsKey = diskTemperatures
      .map((disk) => '${disk.type.name}:${disk.index}:${disk.model ?? ''}')
      .join('|');
  return '$isLoading:$rowsKey';
}

String _formatCpuFrequency(AppLocalizations l10n, CpuInfo? cpuInfo) {
  final mhz = cpuInfo?.mhz;
  if (mhz == null || mhz <= 0) {
    return '-';
  }

  final ghz = (mhz / 1000).toStringAsFixed(2);
  final cores = cpuInfo?.cores ?? 0;
  if (cores > 0) {
    return l10n.cpuFrequencyValue(cores, ghz);
  }
  return l10n.cpuFrequencyCurrentValue(ghz);
}

String _formatCpuTemperature(
  AppLocalizations l10n,
  NodeThermalState thermalState,
  NodeHardware? probeHardware,
) {
  final values = <String>[];
  final packageSensor = thermalState.cpuPackageSensor;
  if (packageSensor != null) {
    values.add(l10n.cpuPackageTemperature(packageSensor.formatTemperature()));
  }

  final coreSensors = thermalState.cpuCoreSensors;
  if (coreSensors.isNotEmpty) {
    final coreTemperatures = coreSensors.map((sensor) => sensor.celsius);
    final average =
        coreTemperatures.reduce((sum, value) => sum + value) /
        coreSensors.length;
    final min = coreTemperatures.reduce((a, b) => a < b ? a : b);
    final max = coreTemperatures.reduce((a, b) => a > b ? a : b);
    values.add(
      l10n.cpuCoreTemperature(
        NodeTemperatureSensor(
          label: 'Temperature',
          celsius: average,
        ).formatTemperature(),
        '${NodeTemperatureSensor(label: 'Temperature', celsius: min).formatTemperature()}~'
        '${NodeTemperatureSensor(label: 'Temperature', celsius: max).formatTemperature()}',
      ),
    );
  }

  if (values.isEmpty) {
    final primarySensor = thermalState.primaryCpuSensor;
    if (primarySensor == null) {
      // The API has no CPU temperature: use the shell probe (coretemp package,
      // else the hottest core, k10temp Tctl, x86_pkg_temp).
      final probeCpu = probeHardware?.cpuPackage;
      if (probeCpu != null) {
        return l10n.temperatureValue(
          NodeTemperatureSensor(
            label: 'Temperature',
            celsius: probeCpu.celsius,
          ).formatTemperature(),
        );
      }
      return '-';
    }
    return l10n.temperatureValue(primarySensor.formatTemperature());
  }

  return values.join(' | ');
}

String _diskTemperatureLabel(AppLocalizations l10n, NodeDiskTemperature disk) {
  final model = disk.model?.trim();
  if (model != null && model.isNotEmpty) {
    return model;
  }

  return switch (disk.type) {
    NodeDiskTemperatureType.nvme => l10n.nvmeDiskLabel(disk.index),
    NodeDiskTemperatureType.sata => l10n.sataDiskLabel(disk.index),
    NodeDiskTemperatureType.ssd => l10n.solidStateDiskLabel(disk.index),
  };
}

class _ResourceUsageCard extends StatelessWidget {
  const _ResourceUsageCard({required this.status});

  final NodeStatus status;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return _Section(
      title: l10n.resourceUsage,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          UsageLine(label: 'CPU', value: status.cpu, text: percent(status.cpu)),
          const SizedBox(height: 16),
          UsageLine(
            label: l10n.memory,
            value: status.memoryRatio,
            text: '${bytes(status.memoryUsed)} / ${bytes(status.memoryTotal)}',
          ),
          const SizedBox(height: 16),
          UsageLine(
            label: l10n.swap,
            value: status.swapRatio,
            text: '${bytes(status.swapUsed)} / ${bytes(status.swapTotal)}',
          ),
          const SizedBox(height: 16),
          UsageLine(
            label: l10n.rootPartition,
            value: status.rootRatio,
            text: '${bytes(status.rootUsed)} / ${bytes(status.rootTotal)}',
          ),
        ],
      ),
    );
  }
}

/// A mono section title over a flat panel holding the rows.
class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BSectionHeader(title),
        const SizedBox(height: AppSpace.sm),
        BPanel(child: child),
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final b = context.b;
    final type = Theme.of(context).textTheme.bodyMedium;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Flexible(
            flex: 2,
            child: Text(label, style: type?.copyWith(color: b.fg2)),
          ),
          const SizedBox(width: 16),
          Expanded(
            flex: 3,
            child: CopyableText(
              value,
              textAlign: TextAlign.right,
              style: type?.copyWith(
                color: b.fg,
                fontFamily: kMonoFamily,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DiskTemperatureRow extends StatelessWidget {
  const _DiskTemperatureRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final b = context.b;
    final type = Theme.of(context).textTheme.bodyMedium;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              softWrap: false,
              style: type?.copyWith(color: b.fg2),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.visible,
            softWrap: false,
            textAlign: TextAlign.right,
            style: type?.copyWith(
              color: b.fg,
              fontFamily: kMonoFamily,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _DiskDetailsLoadingRow extends StatelessWidget {
  const _DiskDetailsLoadingRow({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: context.b.fg2),
          ),
          const SizedBox(width: 16),
          const Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: SizedBox(width: 132, child: BProgress(height: 4)),
            ),
          ),
        ],
      ),
    );
  }
}

class _HardwareSection extends StatelessWidget {
  const _HardwareSection({required this.view, required this.thermalState});

  final _ProbeView view;
  final NodeThermalState thermalState;

  @override
  Widget build(BuildContext context) {
    if (view.state == NodeHardwareProbeState.idle) {
      return const SizedBox.shrink();
    }
    final l10n = context.l10n;
    final muted = context.b.fg3Text;
    if (view.state == NodeHardwareProbeState.unavailable) {
      final reason = view.failure?.label;
      return Padding(
        padding: const EdgeInsets.only(top: 4, bottom: AppSpace.md),
        child: Text(
          reason == null
              ? l10n.hardwareUnavailable
              : '${l10n.hardwareFailed(reason)}\n${l10n.hardwareUnavailable}',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: muted),
        ),
      );
    }
    final hardware = view.hardware;
    if (hardware == null || hardware.isEmpty) {
      return const SizedBox.shrink();
    }

    final skipCpu = thermalState.cpuSensors.isNotEmpty;
    final skipNvme = thermalState.diskTemperatures.any(
      (disk) => disk.type == NodeDiskTemperatureType.nvme,
    );
    final cpu = skipCpu ? const <HardwareTemperature>[] : hardware.cpu;
    final nvme = skipNvme
        ? const <HardwareTemperature>[]
        : hardware.ofKind(HardwareTempKind.nvme);
    final board = hardware.ofKind(HardwareTempKind.board);
    final other = hardware.ofKind(HardwareTempKind.other);
    final hasTemps =
        cpu.isNotEmpty ||
        nvme.isNotEmpty ||
        board.isNotEmpty ||
        other.isNotEmpty;

    if (!hasTemps && hardware.fans.isEmpty && hardware.nics.isEmpty) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (hasTemps)
            _Section(
              title: l10n.temperaturesTitle,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (cpu.isNotEmpty) _CpuTemperatureRows(hardware: hardware),
                  ..._groupedRows(l10n.hwBoard, board),
                  ..._groupedRows(l10n.hwNvme, nvme),
                  ..._groupedRows(l10n.hwOther, other),
                ],
              ),
            ),
          if (hardware.fans.isNotEmpty) ...[
            if (hasTemps) const SizedBox(height: AppSpace.md),
            _Section(
              title: l10n.fansTitle,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final fan in hardware.fans)
                    if (fan.fault)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: BChip(
                            label: l10n.fanFault(_fanName(fan.label)),
                            color: context.statusColors.bad,
                            icon: Icons.warning_amber_rounded,
                          ),
                        ),
                      )
                    else
                      _InfoRow(label: fan.label, value: '${fan.rpm} RPM'),
                ],
              ),
            ),
          ],
          if (hardware.nics.isNotEmpty) ...[
            if (hasTemps || hardware.fans.isNotEmpty)
              const SizedBox(height: AppSpace.md),
            _Section(
              title: l10n.networkTitle,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [for (final nic in hardware.nics) _NicRow(nic: nic)],
              ),
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _groupedRows(String title, List<HardwareTemperature> temps) {
    return [
      for (final temp in temps)
        _InfoRow(
          label: temp.chip == temp.label
              ? '$title ${temp.chip}'
              : '$title ${temp.chip} ${temp.label}',
          value: _formatCelsius(temp.celsius),
        ),
    ];
  }
}

String _formatCelsius(double celsius) => '${celsius.toStringAsFixed(0)} °C';

class _CpuTemperatureRows extends StatelessWidget {
  const _CpuTemperatureRows({required this.hardware});

  final NodeHardware hardware;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final package = hardware.cpuPackage;
    final hottest = hardware.hottestCore;
    final cores = hardware.cpuCores;
    return Column(
      children: [
        if (package != null)
          _InfoRow(
            label: '${l10n.hwCpu} ${package.label}',
            value: _formatCelsius(package.celsius),
          ),
        if (hottest != null)
          _InfoRow(
            label: l10n.hwHottestCore,
            value: _formatCelsius(hottest.celsius),
          ),
        if (cores.length > 1)
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            leading: const Icon(Icons.memory_rounded),
            title: Text(l10n.hwAllCores),
            children: [
              for (final core in cores)
                _InfoRow(
                  label: core.label,
                  value: _formatCelsius(core.celsius),
                ),
            ],
          ),
      ],
    );
  }
}

class _NicRow extends StatelessWidget {
  const _NicRow({required this.nic});

  final HardwareNic nic;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final speed = nic.speedMbps == null
        ? l10n.hwNoLink
        : HardwareNic.formatSpeed(nic.speedMbps!);
    final duplex = switch (nic.duplex) {
      'full' => l10n.hwFullDuplex,
      'half' => l10n.hwHalfDuplex,
      _ => null,
    };
    final text = [
      nic.name,
      speed,
      ?duplex,
      if (nic.operstate.isNotEmpty) nic.operstate,
    ].join(' · ');
    final color = nic.isSlow ? context.statusColors.warn : context.b.fg;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Text(
        text,
        key: ValueKey('nic-${nic.name}'),
        style: Theme.of(
          context,
        ).textTheme.bodyMedium?.copyWith(color: color, fontFamily: kMonoFamily),
      ),
    );
  }
}

/// "fan1" -> "Fan 1"; other labels are kept.
String _fanName(String label) {
  final match = RegExp(r'^fan(\d+)$', caseSensitive: false).firstMatch(label);
  return match == null ? label : 'Fan ${match.group(1)}';
}
