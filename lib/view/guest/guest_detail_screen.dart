import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:pve_manager/core/l10n/l10n_extensions.dart';
import 'package:pve_manager/core/refresh/refresh_scheduler.dart';
import 'package:pve_manager/core/ui/app_section.dart';
import 'package:pve_manager/core/ui/glass_chrome.dart';
import 'package:pve_manager/core/ui/motion.dart';
import 'package:pve_manager/core/ui/scroll_padding.dart';
import 'package:pve_manager/core/utils/formatters.dart';
import 'package:pve_manager/core/widgets/copyable_text.dart';
import 'package:pve_manager/core/widgets/menu_row.dart';
import 'package:pve_manager/core/widgets/performance_history_card.dart';
import 'package:pve_manager/core/widgets/status_pill.dart';
import 'package:pve_manager/core/widgets/usage_line.dart';
import 'package:pve_manager/data/models/guest_action.dart';
import 'package:pve_manager/data/models/guest_rrd_point.dart';
import 'package:pve_manager/data/models/guest_terminal_info.dart';
import 'package:pve_manager/data/models/pve_resource.dart';
import 'package:pve_manager/data/repositories/app_settings_repository.dart';
import 'package:pve_manager/data/services/proxmox_client.dart';
import 'package:pve_manager/data/services/remote_console_launcher.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';
import 'package:pve_manager/view/guest/guest_admin_actions.dart';
import 'package:pve_manager/view/guest/guest_clone.dart';
import 'package:pve_manager/view/guest/guest_config_screen.dart';
import 'package:pve_manager/view/guest/guest_console_card.dart';
import 'package:pve_manager/view/guest/guest_snapshots_screen.dart';
import 'package:pve_manager/view/guest/guest_tasks_screen.dart';
import 'package:pve_manager/view/local_terminal_screen.dart';

class GuestDetailScreen extends StatefulWidget {
  const GuestDetailScreen({
    required this.client,
    required this.guest,
    required this.autoRefreshIntervalListenable,
    this.embedded = false,
    this.onActionCompleted,
    this.onOpenConfig,
    this.statusPollInterval = const Duration(seconds: 2),
    super.key,
  });

  final ProxmoxClient client;
  final PveResource guest;
  final ValueListenable<Duration> autoRefreshIntervalListenable;
  final bool embedded;
  final VoidCallback? onActionCompleted;
  final VoidCallback? onOpenConfig;

  /// How often the status is polled while a power action settles.
  final Duration statusPollInterval;

  @override
  State<GuestDetailScreen> createState() => _GuestDetailScreenState();
}

class _GuestDetailScreenState extends State<GuestDetailScreen> {
  late PveResource _guest;
  late Future<List<GuestRrdPoint>> _historyFuture;
  RefreshScheduler? _scheduler;
  bool _isRefreshing = false;
  bool _isGuestStatusRefreshing = false;
  bool _isActionRunning = false;
  bool _canClone = true;
  GuestAction? _pendingAction;
  // True once a power action was sent: the dashboard refreshes on the way back.
  bool _changed = false;
  int _guestStatusGeneration = 0;
  List<GuestRrdPoint>? _lastHistory;
  String _timeframe = 'hour';
  GuestTerminalInfo? _terminalInfo;
  bool _isTerminalInfoLoading = false;
  bool _preferDisplay = false;
  int _terminalInfoGeneration = 0;
  String _notes = '';

  static const _timeframes = <String>['hour', 'day', 'week', 'month', 'year'];

  @override
  void initState() {
    super.initState();
    widget.client.canCloneGuest(widget.guest).then((ok) {
      if (mounted && ok != _canClone) setState(() => _canClone = ok);
    });
    _guest = widget.client.applyCachedGuestDiskUsage(widget.guest);
    _historyFuture = _loadHistory();
    unawaited(_loadTerminalInfo());
    unawaited(_loadNotes());
    unawaited(_refreshGuestStatus(notifyStart: false));
    widget.autoRefreshIntervalListenable.addListener(_startRefreshTimer);
    _startRefreshTimer();
  }

  @override
  void didUpdateWidget(GuestDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.guest.id != widget.guest.id) {
      _guestStatusGeneration++;
      _isGuestStatusRefreshing = false;
      _guest = widget.client.applyCachedGuestDiskUsage(widget.guest);
      _lastHistory = null;
      _historyFuture = _loadHistory();
      unawaited(_loadTerminalInfo());
      unawaited(_loadNotes());
      unawaited(_refreshGuestStatus(notifyStart: false));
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
    super.dispose();
  }

  void _startRefreshTimer() {
    final scheduler = _scheduler ??= RefreshScheduler(
      interval: () => widget.autoRefreshIntervalListenable.value,
      isVisible: () => mounted && (ModalRoute.of(context)?.isCurrent ?? true),
      onTick: _refreshData,
    );
    scheduler.start();
  }

  static String _historySignature(List<GuestRrdPoint> points) => points
      .map(
        (p) =>
            '${p.time},${p.cpu},${p.memoryUsed},${p.netIn},${p.netOut},'
            '${p.diskRead},${p.diskWrite}',
      )
      .join(';');

  Future<List<GuestRrdPoint>> _loadHistory() async {
    final requested = _guest.id;
    final history = await widget.client.getGuestRrdData(
      _guest,
      timeframe: _timeframe,
    );
    if (requested == _guest.id) {
      _lastHistory = history;
    }
    return history;
  }

  /// Returns false when the refresh failed (drives the retry backoff) and
  /// null when it was skipped because a load is already running.
  Future<bool?> _refreshData() async {
    if (_isRefreshing) {
      return null;
    }

    _isRefreshing = true;
    final shown = _lastHistory;
    final timeframe = _timeframe;
    final guestId = _guest.id;
    final historyFuture = _loadHistory();
    if (shown == null) {
      setState(() {
        _historyFuture = historyFuture;
      });
    } else {
      // Keep the charts as they are unless the refreshed history differs.
      unawaited(
        historyFuture.then<void>((fresh) {
          if (mounted &&
              guestId == _guest.id &&
              timeframe == _timeframe &&
              _historySignature(fresh) != _historySignature(shown)) {
            setState(() {
              _historyFuture = historyFuture;
            });
          }
        }, onError: (Object _) {}),
      );
    }

    unawaited(_loadNotes());
    await _refreshGuestStatus();

    try {
      await historyFuture;
      return true;
    } on Object {
      // FutureBuilder renders the error when there is no cached history.
      return false;
    } finally {
      _isRefreshing = false;
    }
  }

  Future<void> _loadNotes() async {
    try {
      final requested = _guest.id;
      final notes = await widget.client.getGuestNotes(_guest);
      if (mounted && requested == _guest.id && notes != _notes) {
        setState(() => _notes = notes);
      }
    } on Object {
      // Notes are optional; keep what is shown.
    }
  }

  Future<void> _refreshGuestStatus({bool notifyStart = true}) async {
    if (_isGuestStatusRefreshing) {
      return;
    }

    final generation = ++_guestStatusGeneration;
    _isGuestStatusRefreshing = true;
    if (notifyStart && mounted) {
      setState(() {});
    }

    try {
      final guest = await widget.client.getGuestCurrentStatus(_guest);
      if (mounted && generation == _guestStatusGeneration) {
        setState(() {
          _guest = guest;
        });
      }
    } on Object {
      // Keep the last visible resource usage if a refresh fails.
    } finally {
      if (mounted && generation == _guestStatusGeneration) {
        setState(() {
          _isGuestStatusRefreshing = false;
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
      _historyFuture = _loadHistory();
    });
  }

  /// Loads the VM's serial/vga settings and the per-VM display preference.
  /// Any failure leaves [_terminalInfo] null, which falls back to Display.
  Future<void> _loadTerminalInfo() async {
    final guest = widget.guest;
    final vmid = guest.vmid;
    final generation = ++_terminalInfoGeneration;
    if (guest.type != 'qemu' || vmid == null) {
      _terminalInfo = null;
      _isTerminalInfoLoading = false;
      return;
    }
    _isTerminalInfoLoading = true;
    _terminalInfo = null;
    GuestTerminalInfo? info;
    var prefer = false;
    try {
      info = await widget.client.getGuestTerminalInfo(guest);
    } on Object {
      info = null;
    }
    try {
      prefer = await AppSettingsRepository.instance.getPreferDisplay(
        widget.client.serverKey,
        vmid,
      );
    } on Object {
      prefer = false;
    }
    if (!mounted || generation != _terminalInfoGeneration) {
      return;
    }
    setState(() {
      _terminalInfo = info;
      _preferDisplay = prefer;
      _isTerminalInfoLoading = false;
    });
  }

  Future<void> _setPreferDisplay(bool value) async {
    final vmid = widget.guest.vmid;
    setState(() => _preferDisplay = value);
    if (vmid == null) {
      return;
    }
    try {
      await AppSettingsRepository.instance.setPreferDisplay(
        widget.client.serverKey,
        vmid,
        value,
      );
    } on Object {
      // The preference stays in memory for this session.
    }
  }

  Future<void> _openSerialTerminal() async {
    final guest = widget.guest;
    final port = _terminalInfo?.serialPort;
    if (port == null) {
      return;
    }
    await Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => LocalTerminalScreen.guest(
          title: context.l10n.serialTerminalTitle(guest.name, port),
          client: widget.client,
          guest: guest,
          serialPort: port,
        ),
      ),
    );
  }

  /// VMs: pick the serial text console or the display (the old console card).
  Future<void> _showVmConsoleSheet() async {
    final guest = widget.guest;
    await showGlassSheet<void>(
      context: context,
      useRootNavigator: widget.embedded,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: Material(
          type: MaterialType.transparency,
          child: SingleChildScrollView(
            child: StatefulBuilder(
              builder: (context, setSheet) => GuestConsoleCard(
                key: const Key('guestConsoleSheet'),
                inSheet: true,
                vmid: guest.vmid!,
                info: _terminalInfo,
                isLoading: _isTerminalInfoLoading,
                preferDisplay: _preferDisplay,
                onPreferDisplayChanged: (v) {
                  unawaited(_setPreferDisplay(v));
                  setSheet(() {});
                },
                onOpenTerminal: () {
                  Navigator.of(sheetContext).pop();
                  unawaited(_openSerialTerminal());
                },
                onOpenDisplay: () {
                  Navigator.of(sheetContext).pop();
                  unawaited(_openDisplay());
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openDisplay() => _openConsole(forceDisplay: true);

  Future<void> _openConsole({bool forceDisplay = false}) async {
    final guest = widget.guest;
    final l10n = context.l10n;
    try {
      if (guest.type == 'lxc' && !forceDisplay) {
        await Navigator.of(context, rootNavigator: true).push<void>(
          MaterialPageRoute<void>(
            builder: (_) => LocalTerminalScreen.guest(
              title: l10n.terminalTitle(guest.name),
              client: widget.client,
              guest: guest,
            ),
          ),
        );
        return;
      }

      await RemoteConsoleLauncher.open(
        context: context,
        title: guest.type == 'qemu'
            ? l10n.vncTitle(guest.name)
            : l10n.terminalTitle(guest.name),
        client: widget.client,
        uri: widget.client.guestConsoleUri(guest),
        l10n: l10n,
      );
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(localizedError(l10n, error))));
    }
  }

  Future<void> _showPowerActions() async {
    final action = await showGlassSheet<GuestAction>(
      context: context,
      useRootNavigator: widget.embedded,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: GuestAction.values
              .where((action) => action.isAvailableFor(widget.guest.type))
              .map((action) {
                return ListTile(
                  leading: Icon(action.icon),
                  title: Text(action.localizedLabel(context.l10n)),
                  onTap: () => Navigator.of(context).pop(action),
                );
              })
              .toList(),
        ),
      ),
    );

    if (action == null || !mounted) {
      return;
    }
    if (action.needsConfirm) {
      final ok = await confirmGuestAction(
        context,
        actionLabel: action.localizedLabel(context.l10n),
        guestName: widget.guest.name,
      );
      if (!ok || !mounted) {
        return;
      }
    }
    await _runAction(action);
  }

  Future<void> _onMoreSelected(String value) async {
    final guest = widget.guest;
    switch (value) {
      case 'backup':
        await startBackupFlow(context, widget.client, guest);
      case 'restore':
        final restored = await startRestoreFlow(context, widget.client, guest);
        if (restored && mounted) {
          await _refreshData();
        }
      case 'clone':
        if (await startCloneFlow(context, widget.client, guest) && mounted) {
          _changed = true;
          widget.onActionCompleted?.call();
        }
      case 'template':
        if (await startConvertFlow(context, widget.client, guest) && mounted) {
          _changed = true;
          await _refreshData();
          widget.onActionCompleted?.call();
        }
      case 'delete':
        final deleted = await startDeleteFlow(context, widget.client, guest);
        if (!deleted || !mounted) {
          return;
        }
        if (widget.embedded) {
          widget.onActionCompleted?.call();
        } else {
          Navigator.of(context).pop(true);
        }
    }
  }

  Future<void> _openSnapshots() async {
    await Navigator.of(context, rootNavigator: widget.embedded).push<void>(
      MaterialPageRoute<void>(
        builder: (_) =>
            GuestSnapshotsScreen(client: widget.client, guest: widget.guest),
      ),
    );
    if (mounted) {
      await _refreshData();
    }
  }

  Future<void> _openConfig() async {
    final onOpenConfig = widget.onOpenConfig;
    if (widget.embedded && onOpenConfig != null) {
      onOpenConfig();
      return;
    }

    await Navigator.of(context, rootNavigator: widget.embedded).push<void>(
      MaterialPageRoute<void>(
        builder: (_) =>
            GuestConfigScreen(client: widget.client, guest: widget.guest),
      ),
    );
    if (mounted) {
      await _refreshData();
    }
  }

  /// Status a power action ends in, or null when there is no fixed one.
  static String? _targetStatus(GuestAction action) => switch (action) {
    GuestAction.start || GuestAction.resume => 'running',
    GuestAction.shutdown || GuestAction.stop => 'stopped',
    GuestAction.suspend => 'paused',
    GuestAction.reboot || GuestAction.reset => null,
  };

  static String _pendingLabel(AppLocalizations l10n, GuestAction action) =>
      switch (action) {
        GuestAction.start => l10n.guestStarting,
        GuestAction.shutdown => l10n.guestShuttingDown,
        GuestAction.reboot => l10n.guestRebooting,
        GuestAction.stop => l10n.guestStopping,
        GuestAction.suspend => l10n.guestSuspending,
        GuestAction.resume => l10n.guestResuming,
        GuestAction.reset => l10n.guestResetting,
      };

  /// Polls the status until it reaches the action's end state. Returns false
  /// when it did not settle in time or the screen went away.
  Future<bool> _waitForSettled(GuestAction action) async {
    final target = _targetStatus(action);
    // Reboot and reset have no end state to wait for: look once, later.
    final attempts = target == null ? 1 : 60;
    for (var i = 0; i < attempts; i++) {
      await Future<void>.delayed(widget.statusPollInterval);
      if (!mounted) {
        return false;
      }
      try {
        final guest = await widget.client.getGuestCurrentStatus(_guest);
        if (!mounted) {
          return false;
        }
        setState(() => _guest = guest);
        if (target == null || guest.status == target) {
          return true;
        }
      } on Object {
        // Keep polling; a single failed read is not the end.
      }
    }
    return false;
  }

  Future<void> _runAction(GuestAction action) async {
    lightHaptic();
    setState(() {
      _isActionRunning = true;
      _pendingAction = action;
    });

    try {
      await widget.client.executeGuestAction(widget.guest, action);
      if (!mounted) {
        return;
      }
      _changed = true;
      final settled = await _waitForSettled(action);
      if (!mounted) {
        return;
      }
      final l10n = context.l10n;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            settled
                ? l10n.guestStatusSettled(widget.guest.name, _guest.status)
                : l10n.guestActionTimedOut(widget.guest.name),
          ),
        ),
      );
      widget.onActionCompleted?.call();
      await _refreshData();
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(localizedError(context.l10n, error))),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isActionRunning = false;
          _pendingAction = null;
        });
      }
    }
  }

  /// Start when stopped, Shutdown when running; the sheet keeps the rest.
  Widget? _buildPrimaryPowerControl(AppLocalizations l10n) {
    final pending = _pendingAction;
    if (pending != null) {
      return Row(
        key: const Key('guestPendingAction'),
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 8),
          Text(_pendingLabel(l10n, pending)),
        ],
      );
    }
    if (_guest.template) {
      return FilledButton.icon(
        key: const Key('guestCloneButton'),
        onPressed: () => _onMoreSelected('clone'),
        icon: const Icon(Icons.copy_rounded),
        label: Text(l10n.clone),
      );
    }
    final GuestAction action;
    switch (_guest.status) {
      case 'running':
        action = GuestAction.shutdown;
      case 'stopped':
        action = GuestAction.start;
      default:
        return null;
    }
    return FilledButton.icon(
      key: const Key('guestPrimaryPowerButton'),
      onPressed: _isActionRunning ? null : () => _runAction(action),
      icon: Icon(action.icon),
      label: Text(action.localizedLabel(l10n)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final guest = _guest;
    final l10n = context.l10n;
    final isDiskUsageLoading = _isDiskUsageLoading(
      guest,
      isGuestStatusRefreshing: _isGuestStatusRefreshing,
    );
    final powerControl = _buildPrimaryPowerControl(l10n);
    // The console button sits under the power button, only while running.
    final showConsoleButton = guest.status == 'running' && !guest.template;

    final scaffold = Scaffold(
      appBar: GlassAppBar(
        automaticallyImplyLeading: !widget.embedded,
        compact: widget.embedded,
        title: Text(guest.name),
        actions: [
          IconButton(
            tooltip: l10n.snapshots,
            onPressed: _openSnapshots,
            icon: const Icon(Icons.photo_camera_back_rounded),
          ),
          IconButton(
            tooltip: l10n.hardwareConfig,
            onPressed: _openConfig,
            icon: const Icon(Icons.tune_rounded),
          ),
          if (!guest.template)
            IconButton(
              tooltip: l10n.powerActions,
              onPressed: _isActionRunning ? null : _showPowerActions,
              icon: const Icon(Icons.power_settings_new_rounded),
            ),
          PopupMenuButton<String>(
            key: const Key('guestMoreMenu'),
            tooltip: l10n.moreActions,
            onSelected: _onMoreSelected,
            itemBuilder: (_) => [
              if (_canClone && !guest.template)
                PopupMenuItem(
                  value: 'clone',
                  child: MenuRow(icon: Icons.copy_rounded, label: l10n.clone),
                ),
              if (_canClone && !guest.template)
                PopupMenuItem(
                  value: 'template',
                  child: MenuRow(
                    icon: Icons.inventory_rounded,
                    label: l10n.convertToTemplate,
                  ),
                ),
              PopupMenuItem(
                value: 'backup',
                child: MenuRow(
                  icon: Icons.backup_rounded,
                  label: l10n.backupNow,
                ),
              ),
              PopupMenuItem(
                value: 'restore',
                child: MenuRow(
                  icon: Icons.settings_backup_restore_rounded,
                  label: l10n.restoreBackup,
                ),
              ),
              PopupMenuItem(
                value: 'delete',
                child: MenuRow(
                  icon: Icons.delete_outline_rounded,
                  label: l10n.deleteGuest,
                  destructive: true,
                ),
              ),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: pageScrollPadding(context),
        children: [
          AppSection(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        backgroundColor: Theme.of(
                          context,
                        ).colorScheme.primaryContainer,
                        child: Icon(
                          guest.type == 'qemu'
                              ? Icons.desktop_windows_rounded
                              : Icons.inventory_2_rounded,
                          color: Theme.of(
                            context,
                          ).colorScheme.onPrimaryContainer,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            CopyableText(
                              guest.name,
                              style: Theme.of(context).textTheme.titleLarge
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 4),
                            CopyableText(
                              '${localizedResourceType(l10n, guest.type)} '
                              '${guest.vmid} · ${guest.node}',
                              copyValue: '${guest.vmid}',
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onSurfaceVariant,
                                  ),
                            ),
                          ],
                        ),
                      ),
                      StatusPill(status: guest.status),
                    ],
                  ),
                  const SizedBox(height: 16),
                  UsageLine(
                    label: 'CPU',
                    value: guest.cpu,
                    text: percent(guest.cpu),
                  ),
                  const SizedBox(height: 12),
                  UsageLine(
                    label: l10n.memory,
                    value: guest.memoryRatio,
                    text:
                        '${bytes(guest.memoryUsed)} / ${bytes(guest.memoryTotal)}',
                  ),
                  const SizedBox(height: 12),
                  UsageLine(
                    label: l10n.disk,
                    value: guest.diskRatio,
                    text: isDiskUsageLoading
                        ? ''
                        : '${bytes(guest.diskUsed)} / ${bytes(guest.diskTotal)}',
                    isLoading: isDiskUsageLoading,
                  ),
                  if (powerControl != null) ...[
                    const SizedBox(height: 16),
                    SizedBox(width: double.infinity, child: powerControl),
                  ],
                  SmoothReveal(
                    show: showConsoleButton,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: SizedBox(
                        width: double.infinity,
                        child: FilledButton.tonalIcon(
                          key: const Key('guestConsoleButton'),
                          onPressed: guest.type == 'qemu' && guest.vmid != null
                              ? _showVmConsoleSheet
                              : _openConsole,
                          icon: const Icon(Icons.terminal_rounded),
                          label: Text(l10n.openRemoteTerminal),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_notes.isNotEmpty) ...[
            const SizedBox(height: 16),
            AppSection(
              child: ListTile(
                key: const Key('guestNotesCard'),
                leading: const Icon(Icons.sticky_note_2_rounded),
                title: Text(l10n.notes),
                subtitle: SelectableText(_notes),
                isThreeLine: true,
              ),
            ),
          ],
          const SizedBox(height: 16),
          AppSection(
            child: ListTile(
              key: const Key('guestTasksRow'),
              leading: const Icon(Icons.history_rounded),
              title: Text(l10n.tasks),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.of(context, rootNavigator: widget.embedded)
                  .push<void>(
                    MaterialPageRoute<void>(
                      builder: (_) => GuestTasksScreen(
                        client: widget.client,
                        guest: widget.guest,
                      ),
                    ),
                  ),
            ),
          ),
          const SizedBox(height: 16),
          _GuestTimeframeSelector(
            values: _timeframes,
            selected: _timeframe,
            onSelected: _setTimeframe,
          ),
          const SizedBox(height: 16),
          FutureBuilder<List<GuestRrdPoint>>(
            future: _historyFuture,
            builder: (context, snapshot) {
              final points = snapshot.data ?? _lastHistory;
              if (snapshot.connectionState == ConnectionState.waiting &&
                  points == null) {
                return const AppSection(
                  child: SizedBox(
                    height: 212,
                    child: Center(child: CircularProgressIndicator()),
                  ),
                );
              }

              if (snapshot.hasError && points == null) {
                return AppSection(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(localizedError(l10n, snapshot.error!)),
                  ),
                );
              }

              final historyPoints = points!;
              return PerformanceHistoryCard(
                points: historyPoints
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
              );
            },
          ),
        ],
      ),
    );

    if (widget.embedded) {
      return scaffold;
    }
    // Backing out hands the dashboard a result so it refreshes after a power
    // action; the screen itself stays open while the action settles.
    return PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          Navigator.of(context).pop(_changed);
        }
      },
      child: scaffold,
    );
  }
}

bool _isDiskUsageLoading(
  PveResource guest, {
  required bool isGuestStatusRefreshing,
}) {
  return guest.type == 'qemu' &&
      guest.status == 'running' &&
      guest.diskUsed <= 0 &&
      isGuestStatusRefreshing;
}

class _GuestTimeframeSelector extends StatelessWidget {
  const _GuestTimeframeSelector({
    required this.values,
    required this.selected,
    required this.onSelected,
  });

  final List<String> values;
  final String selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return AppSection(
      child: Padding(
        padding: const EdgeInsets.all(12),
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
