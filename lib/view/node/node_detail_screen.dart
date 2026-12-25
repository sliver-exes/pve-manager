import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:pve_manager/core/alerts/hardware_alerts.dart';
import 'package:pve_manager/core/alerts/node_alert_store.dart';
import 'package:pve_manager/core/l10n/l10n_extensions.dart';
import 'package:pve_manager/core/refresh/refresh_scheduler.dart';
import 'package:pve_manager/core/theme/app_tokens.dart';
import 'package:pve_manager/core/ui/app_section.dart';
import 'package:pve_manager/core/ui/glass_chrome.dart';
import 'package:pve_manager/core/ui/scroll_padding.dart';
import 'package:pve_manager/core/ui/status_glow_chip.dart';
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

class _NodeDetailScreenState extends State<NodeDetailScreen> {
  late Future<_NodeDetailData> _detailFuture;
  RefreshScheduler? _scheduler;
  // Loads in flight, and the id of the newest one; only the newest may publish.
  int _detailsInFlight = 0;
  int _detailGeneration = 0;
  bool _isExtendedThermalLoading = false;
  int _extendedThermalGeneration = 0;
  _NodeDetailData? _lastDetailData;
  NodeThermalState? _extendedThermalState;
  String _timeframe = 'hour';
  NodeHardwareProbe? _probe;
  HardwareAlertTracker _alertTracker = HardwareAlertTracker();
  AlertThresholds _thresholds = const AlertThresholds();
  NodeHardware? _evaluatedHardware;
  List<HardwareAlert> _alerts = const <HardwareAlert>[];

  static const _timeframes = <String>['hour', 'day', 'week', 'month', 'year'];

  @override
  void initState() {
    super.initState();
    _detailFuture = _loadDetailTracked();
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
        setState(() {});
      }
    });
    await probe.start();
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
      _detailFuture = _loadDetailTracked();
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

  Future<_NodeDetailData> _loadDetail(int generation, String timeframe) async {
    final results = await Future.wait<Object>([
      widget.client.getNodeStatus(widget.node.name),
      widget.client.getNodeRrdData(widget.node.name, timeframe: timeframe),
    ]);
    final status = results[0] as NodeStatus;
    final cachedExtendedThermalState =
        _extendedThermalState ??
        widget.client.cachedNodeThermalState(widget.node.name);
    if (_extendedThermalState == null && cachedExtendedThermalState != null) {
      _extendedThermalState = cachedExtendedThermalState;
    }
    final thermalState =
        cachedExtendedThermalState == null || cachedExtendedThermalState.isEmpty
        ? status.thermalState
        : cachedExtendedThermalState;

    final detail = _NodeDetailData(
      status: status,
      thermalState: thermalState,
      rrdPoints: results[1] as List<NodeRrdPoint>,
    );
    if (generation == _detailGeneration) {
      _lastDetailData = detail;
      _loadExtendedThermalStateInBackground();
    }
    return detail;
  }

  Future<_NodeDetailData> _loadDetailTracked() async {
    final generation = ++_detailGeneration;
    final timeframe = _timeframe;
    _detailsInFlight++;
    try {
      return await _loadDetail(generation, timeframe);
    } finally {
      _detailsInFlight--;
    }
  }

  /// Returns false when the refresh failed (drives the retry backoff) and
  /// null when it was skipped because a load is already running.
  Future<bool?> _refresh() async {
    if (_detailsInFlight > 0) {
      return null;
    }

    final future = _loadDetailTracked();
    setState(() {
      _detailFuture = future;
    });

    try {
      await future;
      return true;
    } on Object {
      // FutureBuilder renders the error state when there is no cached detail.
      return false;
    }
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
      final lastDetailData = _lastDetailData;
      if (lastDetailData != null) {
        final updatedDetailData = lastDetailData.copyWith(
          thermalState: extendedThermalState,
        );
        _lastDetailData = updatedDetailData;
        // Never discard a load that is still in flight (it carries the
        // current timeframe and already reads _extendedThermalState).
        if (_detailsInFlight == 0) {
          _detailFuture = Future<_NodeDetailData>.value(updatedDetailData);
        }
      }
    } on Object {
      // Extended SMART temperatures are best-effort and should not block details.
    } finally {
      if (mounted && generation == _extendedThermalGeneration) {
        setState(() {
          _isExtendedThermalLoading = false;
        });
      }
    }
  }

  void _setTimeframe(String value) {
    if (_timeframe == value) {
      return;
    }

    setState(() {
      _timeframe = value;
      _detailFuture = _loadDetailTracked();
    });
  }

  Future<void> _openTasksLogs() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) =>
            NodeTasksLogsScreen(client: widget.client, node: widget.node),
      ),
    );
    if (mounted) {
      await _refresh();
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
        await _refresh();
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
    final action = await showGlassSheet<NodePowerAction>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: NodePowerAction.values.map((action) {
            final label = action.localizedLabel(context.l10n);
            return ListTile(
              leading: Icon(action.icon),
              title: Text(label),
              onTap: () => Navigator.of(context).pop(action),
            );
          }).toList(),
        ),
      ),
    );

    if (action == null || !mounted) {
      return;
    }

    final confirmed = await showGlassDialog<bool>(
      context: context,
      builder: (context) {
        final label = action.localizedLabel(context.l10n);
        return AlertDialog(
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
      await _refresh();
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(localizedError(context.l10n, error))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return Scaffold(
      appBar: GlassAppBar(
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
      body: FutureBuilder<_NodeDetailData>(
        future: _detailFuture,
        builder: (context, snapshot) {
          final data = snapshot.data ?? _lastDetailData;
          if (snapshot.connectionState == ConnectionState.waiting &&
              data == null) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError && data == null) {
            return ErrorState(
              message: localizedError(l10n, snapshot.error!),
              onRetry: _refresh,
            );
          }

          final detailData = data!;
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              padding: pageScrollPadding(context),
              children: [
                HardwareAlertBanner(alerts: _alerts, thresholds: _thresholds),
                _SystemInfoCard(
                  status: detailData.status,
                  thermalState: detailData.thermalState,
                  probeHardware: _probe?.hardware,
                  isDiskDetailsLoading:
                      _isExtendedThermalLoading &&
                      _shouldLoadExtendedThermalState(detailData.thermalState),
                ),
                _HardwareSection(
                  probe: _probe,
                  thermalState: detailData.thermalState,
                ),
                const SizedBox(height: 16),
                _ResourceUsageCard(status: detailData.status),
                const SizedBox(height: 16),
                _TimeframeSelector(
                  values: _timeframes,
                  selected: _timeframe,
                  onSelected: _setTimeframe,
                ),
                const SizedBox(height: 16),
                PerformanceHistoryCard(
                  showDiskIo: false,
                  points: detailData.rrdPoints
                      .map(
                        (point) => PerformanceHistoryPoint(
                          time: point.time,
                          cpu: point.cpu,
                          memoryUsed: point.memoryUsed,
                          memoryTotal: point.memoryTotal,
                          netIn: point.netIn,
                          netOut: point.netOut,
                          diskRead: point.diskRead,
                          diskWrite: point.diskWrite,
                        ),
                      )
                      .toList(),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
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

class _NodeDetailData {
  const _NodeDetailData({
    required this.status,
    required this.thermalState,
    required this.rrdPoints,
  });

  final NodeStatus status;
  final NodeThermalState thermalState;
  final List<NodeRrdPoint> rrdPoints;

  _NodeDetailData copyWith({NodeThermalState? thermalState}) {
    return _NodeDetailData(
      status: status,
      thermalState: thermalState ?? this.thermalState,
      rrdPoints: rrdPoints,
    );
  }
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

    return _DetailCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _CardTitle(title: l10n.systemInfo, icon: Icons.info_outline_rounded),
          const SizedBox(height: 16),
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

    return _DetailCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _CardTitle(title: l10n.resourceUsage, icon: Icons.speed_rounded),
          const SizedBox(height: 16),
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

class _TimeframeSelector extends StatelessWidget {
  const _TimeframeSelector({
    required this.values,
    required this.selected,
    required this.onSelected,
  });

  final List<String> values;
  final String selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return _DetailCard(
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: values.map((value) {
          final active = value == selected;
          final label = _timeframeLabel(context, value);
          return ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 92),
            child: active
                ? FilledButton.tonal(
                    onPressed: () => onSelected(value),
                    child: Text(label),
                  )
                : OutlinedButton(
                    onPressed: () => onSelected(value),
                    child: Text(label),
                  ),
          );
        }).toList(),
      ),
    );
  }

  String _timeframeLabel(BuildContext context, String value) {
    final l10n = context.l10n;
    return switch (value) {
      'hour' => l10n.timeframeHour,
      'day' => l10n.timeframeDay,
      'week' => l10n.timeframeWeek,
      'month' => l10n.timeframeMonth,
      'year' => l10n.timeframeYear,
      _ => value,
    };
  }
}

class _DetailCard extends StatelessWidget {
  const _DetailCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AppSection(padding: const EdgeInsets.all(AppSpace.lg), child: child);
  }
}

class _CardTitle extends StatelessWidget {
  const _CardTitle({required this.title, required this.icon});

  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) =>
      AppSectionHeader(title: title, icon: icon);
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Text(
              label,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: CopyableText(
              value,
              textAlign: TextAlign.right,
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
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
    final theme = Theme.of(context);
    final labelStyle = theme.textTheme.titleMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
      fontWeight: FontWeight.w700,
    );
    final valueStyle = theme.textTheme.titleMedium?.copyWith(
      fontWeight: FontWeight.w700,
    );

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
              style: labelStyle,
            ),
          ),
          const SizedBox(width: 12),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.visible,
            softWrap: false,
            textAlign: TextAlign.right,
            style: valueStyle,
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
    final colorScheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 132),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    minHeight: 4,
                    backgroundColor: colorScheme.surfaceContainerHighest,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HardwareSection extends StatelessWidget {
  const _HardwareSection({required this.probe, required this.thermalState});

  final NodeHardwareProbe? probe;
  final NodeThermalState thermalState;

  @override
  Widget build(BuildContext context) {
    final probe = this.probe;
    if (probe == null || probe.state == NodeHardwareProbeState.idle) {
      return const SizedBox.shrink();
    }
    final l10n = context.l10n;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    if (probe.state == NodeHardwareProbeState.unavailable) {
      final reason = probe.failure?.label;
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Text(
          reason == null
              ? l10n.hardwareUnavailable
              : '${l10n.hardwareFailed(reason)}\n${l10n.hardwareUnavailable}',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: muted),
        ),
      );
    }
    final hardware = probe.hardware;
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

    return Column(
      children: [
        if (hasTemps || hardware.fans.isNotEmpty) ...[
          const SizedBox(height: 16),
          _DetailCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (hasTemps) ...[
                  _CardTitle(
                    title: l10n.temperaturesTitle,
                    icon: Icons.thermostat_rounded,
                  ),
                  const SizedBox(height: 12),
                  if (cpu.isNotEmpty) _CpuTemperatureRows(hardware: hardware),
                  ..._groupedRows(l10n.hwBoard, board),
                  ..._groupedRows(l10n.hwNvme, nvme),
                  ..._groupedRows(l10n.hwOther, other),
                ],
                if (hardware.fans.isNotEmpty) ...[
                  if (hasTemps) const SizedBox(height: 12),
                  _CardTitle(title: l10n.fansTitle, icon: Icons.air_rounded),
                  const SizedBox(height: 8),
                  for (final fan in hardware.fans)
                    if (fan.fault)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: StatusGlowChip(
                            label: l10n.fanFault(_fanName(fan.label)),
                            color: AppPalette.danger,
                            icon: Icons.warning_amber_rounded,
                          ),
                        ),
                      )
                    else
                      _InfoRow(label: fan.label, value: '${fan.rpm} RPM'),
                ],
              ],
            ),
          ),
        ],
        if (hardware.nics.isNotEmpty) ...[
          const SizedBox(height: 16),
          _DetailCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _CardTitle(title: l10n.networkTitle, icon: Icons.lan_rounded),
                const SizedBox(height: 12),
                for (final nic in hardware.nics) _NicRow(nic: nic),
              ],
            ),
          ),
        ],
      ],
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
    final color = nic.isSlow
        ? ensureContrast(
              AppPalette.warning,
              Theme.of(context).colorScheme.surface,
            )
        : Theme.of(context).colorScheme.onSurface;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Text(
        text,
        key: ValueKey('nic-${nic.name}'),
        style: Theme.of(context).textTheme.titleSmall?.copyWith(color: color),
      ),
    );
  }
}

/// "fan1" -> "Fan 1"; other labels are kept.
String _fanName(String label) {
  final match = RegExp(r'^fan(\d+)$', caseSensitive: false).firstMatch(label);
  return match == null ? label : 'Fan ${match.group(1)}';
}
