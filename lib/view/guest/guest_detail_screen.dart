import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:pve_manager/core/l10n/l10n_extensions.dart';
import 'package:pve_manager/core/refresh/refresh_scheduler.dart';
import 'package:pve_manager/core/ui/glass_card.dart' show lightHaptic;
import 'package:pve_manager/core/ui/motion.dart';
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
import 'package:pve_manager/ui/b_theme_extensions.dart';
import 'package:pve_manager/ui/tokens.dart';
import 'package:pve_manager/ui/widgets/b_app_bar.dart';
import 'package:pve_manager/ui/widgets/b_button.dart';
import 'package:pve_manager/ui/widgets/b_progress.dart';
import 'package:pve_manager/ui/widgets/b_row.dart';
import 'package:pve_manager/ui/widgets/b_section.dart';
import 'package:pve_manager/ui/widgets/b_sheet.dart';
import 'package:pve_manager/ui/widgets/b_tab_bar.dart';
import 'package:pve_manager/view/guest/guest_admin_actions.dart';
import 'package:pve_manager/view/guest/guest_clone.dart';
import 'package:pve_manager/view/guest/guest_config_screen.dart';
import 'package:pve_manager/view/guest/guest_console_card.dart';
import 'package:pve_manager/view/guest/guest_snapshots_screen.dart';
import 'package:pve_manager/view/guest/guest_tasks_screen.dart';
import 'package:pve_manager/view/local_terminal_screen.dart';

/// What the status dot, usage lines and action buttons read. Replaced only
/// when one of those values changed, so an unchanged poll repaints nothing.
@immutable
class _GuestView {
  const _GuestView(this.guest, {this.refreshing = false});

  final PveResource guest;
  final bool refreshing;

  bool sameAs(_GuestView other) {
    final a = guest;
    final b = other.guest;
    return refreshing == other.refreshing &&
        a.id == b.id &&
        a.name == b.name &&
        a.status == b.status &&
        a.template == b.template &&
        a.cpu == b.cpu &&
        a.memoryUsed == b.memoryUsed &&
        a.memoryTotal == b.memoryTotal &&
        a.diskUsed == b.diskUsed &&
        a.diskTotal == b.diskTotal;
  }
}

/// The chart area: the series are built once per RRD change.
@immutable
class _HistoryState {
  const _HistoryState({
    this.data,
    this.error,
    this.loading = false,
    this.timeframe,
  });

  final PerformanceHistoryData? data;

  /// The timeframe [data] was loaded for.
  final String? timeframe;
  final Object? error;
  final bool loading;
}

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
  late final ValueNotifier<_GuestView> _view;
  final _history = ValueNotifier<_HistoryState>(
    const _HistoryState(loading: true),
  );
  final _notes = ValueNotifier<String>('');
  final _timeframe = ValueNotifier<String>('hour');
  final _pending = ValueNotifier<GuestAction?>(null);
  final _canClone = ValueNotifier<bool>(true);
  // Bumped when the terminal info finishes loading, for an open console sheet.
  final _terminalInfoLoaded = ValueNotifier<int>(0);
  RefreshScheduler? _scheduler;
  bool _isRefreshing = false;
  // A forced refresh asked for while another one was running.
  bool _forceQueued = false;
  bool _isGuestStatusRefreshing = false;
  // True once a power action was sent: the dashboard refreshes on the way back.
  final _changed = ValueNotifier<bool>(false);
  int _guestStatusGeneration = 0;
  int _historyGeneration = 0;
  String? _historySignatureShown;
  DateTime? _historyFetchedAt;
  GuestTerminalInfo? _terminalInfo;
  bool _isTerminalInfoLoading = false;
  bool _preferDisplay = false;
  int _terminalInfoGeneration = 0;

  static const _timeframes = <String>['hour', 'day', 'week', 'month', 'year'];

  /// Spacing of the RRD samples per timeframe. A tick refetches the history
  /// only after one step. PVE 9 (`pve-vm-9.0` files) keeps 1 min, 30 min, 6 h
  /// and 1 week archives (pve-cluster src/pmxcfs/status.c:1216-1219) and
  /// serves hour/day at 1 min, week/month at 30 min, year at 6 h
  /// (pve-cluster src/PVE/RRD.pm:64-71). Pre-9 servers answer at coarser steps
  /// (RRD.pm:56-62), so these finer steps only ever refetch a little early.
  static const _sampleStep = <String, Duration>{
    'hour': Duration(minutes: 1),
    'day': Duration(minutes: 1),
    'week': Duration(minutes: 30),
    'month': Duration(minutes: 30),
    'year': Duration(hours: 6),
  };

  PveResource get _guest => _view.value.guest;

  @override
  void initState() {
    super.initState();
    widget.client.canCloneGuest(widget.guest).then((ok) {
      if (mounted) _canClone.value = ok;
    });
    _view = ValueNotifier(
      _GuestView(widget.client.applyCachedGuestDiskUsage(widget.guest)),
    );
    unawaited(_fetchHistory());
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
      _view.value = _GuestView(
        widget.client.applyCachedGuestDiskUsage(widget.guest),
      );
      _historySignatureShown = null;
      _historyFetchedAt = null;
      _history.value = const _HistoryState(loading: true);
      // Do not show the previous guest's notes while the new ones load.
      _notes.value = '';
      unawaited(_fetchHistory());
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
    _view.dispose();
    _history.dispose();
    _notes.dispose();
    _timeframe.dispose();
    _pending.dispose();
    _canClone.dispose();
    _changed.dispose();
    _terminalInfoLoaded.dispose();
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

  /// A new RRD sample can only exist one step after the last fetch.
  bool get _historyDue {
    final at = _historyFetchedAt;
    if (at == null) {
      return true;
    }
    final step = _sampleStep[_timeframe.value] ?? const Duration(minutes: 1);
    return DateTime.now().difference(at) >= step;
  }

  /// Loads the history; the charts only change when the signature differs
  /// from what is shown. Returns false on failure (drives the retry backoff).
  Future<bool> _fetchHistory() async {
    final generation = ++_historyGeneration;
    final requested = _guest.id;
    final requestedTimeframe = _timeframe.value;
    if (_history.value.data == null && !_history.value.loading) {
      _history.value = const _HistoryState(loading: true);
    }
    try {
      final points = await widget.client.getGuestRrdData(
        _guest,
        timeframe: requestedTimeframe,
      );
      if (!mounted ||
          generation != _historyGeneration ||
          requested != _guest.id) {
        return true;
      }
      _historyFetchedAt = DateTime.now();
      final signature = _historySignature(points);
      if (signature != _historySignatureShown || _history.value.data == null) {
        _historySignatureShown = signature;
        _history.value = _HistoryState(
          timeframe: requestedTimeframe,
          data: PerformanceHistoryData.reuse(
            _history.value.data,
            PerformanceHistoryData.fromPoints([
              for (final p in points)
                PerformanceHistoryPoint(
                  time: p.time,
                  cpu: p.cpu,
                  memoryUsed: p.memoryUsed,
                  memoryTotal: p.memoryTotal,
                  netIn: p.netIn,
                  netOut: p.netOut,
                  diskRead: p.diskRead,
                  diskWrite: p.diskWrite,
                ),
            ]),
          ),
        );
      }
      return true;
    } on Object catch (error) {
      if (mounted &&
          generation == _historyGeneration &&
          (_history.value.data == null ||
              _history.value.timeframe != requestedTimeframe)) {
        _history.value = _HistoryState(error: error);
      }
      return false;
    }
  }

  /// One refresh. A timer tick only polls the status (and the history once a
  /// new sample can exist); [force] (mount, coming back from another screen,
  /// after an action) also reloads the notes and the history. Returns false
  /// when it failed (retry backoff) and null when it was skipped.
  Future<bool?> _refreshData({bool force = false}) async {
    if (_isRefreshing) {
      if (force) {
        _forceQueued = true;
      }
      return null;
    }

    _isRefreshing = true;
    try {
      if (force) {
        unawaited(_loadNotes());
      }
      final history = force || _historyDue ? _fetchHistory() : null;
      await _refreshGuestStatus();
      return history == null ? true : await history;
    } finally {
      _isRefreshing = false;
      if (_forceQueued) {
        _forceQueued = false;
        if (mounted) {
          unawaited(_refreshData(force: true));
        }
      }
    }
  }

  Future<void> _loadNotes() async {
    try {
      final requested = _guest.id;
      final notes = await widget.client.getGuestNotes(_guest);
      if (mounted && requested == _guest.id) {
        _notes.value = notes;
      }
    } on Object {
      // Notes are optional; keep what is shown.
    }
  }

  void _setView(PveResource guest, {bool? refreshing}) {
    final next = _GuestView(
      guest,
      refreshing: refreshing ?? _view.value.refreshing,
    );
    if (!next.sameAs(_view.value)) {
      _view.value = next;
    }
  }

  Future<void> _refreshGuestStatus({bool notifyStart = true}) async {
    if (_isGuestStatusRefreshing) {
      return;
    }

    final generation = ++_guestStatusGeneration;
    _isGuestStatusRefreshing = true;
    if (notifyStart && mounted) {
      _setView(_guest, refreshing: true);
    }

    try {
      final guest = await widget.client.getGuestCurrentStatus(_guest);
      if (mounted && generation == _guestStatusGeneration) {
        _setView(guest);
      }
    } on Object {
      // Keep the last visible resource usage if a refresh fails.
    } finally {
      if (generation == _guestStatusGeneration) {
        _isGuestStatusRefreshing = false;
        if (mounted) {
          _setView(_guest, refreshing: false);
        }
      }
    }
  }

  void _setTimeframe(String value) {
    if (_timeframe.value == value) {
      return;
    }

    _timeframe.value = value;
    _historySignatureShown = null;
    _historyFetchedAt = null;
    _history.value = const _HistoryState(loading: true);
    unawaited(_fetchHistory());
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
    _terminalInfo = info;
    _preferDisplay = prefer;
    _isTerminalInfoLoading = false;
    _terminalInfoLoaded.value++;
  }

  Future<void> _setPreferDisplay(bool value) async {
    final vmid = widget.guest.vmid;
    _preferDisplay = value;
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
    await showBSheet<void>(
      context: context,
      surfaceKey: const Key('glassSheetSurface'),
      useRootNavigator: widget.embedded,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: Material(
          type: MaterialType.transparency,
          child: SingleChildScrollView(
            // Rebuilds when the info finishes loading while the sheet is open.
            child: ValueListenableBuilder<int>(
              valueListenable: _terminalInfoLoaded,
              builder: (context, _, _) => StatefulBuilder(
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
    final action = await showBSheet<GuestAction>(
      context: context,
      surfaceKey: const Key('glassSheetSurface'),
      useRootNavigator: widget.embedded,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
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
      case 'snapshots':
        await _openSnapshots();
      case 'config':
        await _openConfig();
      case 'backup':
        await startBackupFlow(context, widget.client, guest);
      case 'restore':
        final restored = await startRestoreFlow(context, widget.client, guest);
        if (restored && mounted) {
          await _refreshData(force: true);
        }
      case 'clone':
        if (await startCloneFlow(context, widget.client, guest) && mounted) {
          _changed.value = true;
          widget.onActionCompleted?.call();
        }
      case 'template':
        if (await startConvertFlow(context, widget.client, guest) && mounted) {
          _changed.value = true;
          await _refreshData(force: true);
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
      await _refreshData(force: true);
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
      await _refreshData(force: true);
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
        _setView(guest);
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
    _pending.value = action;

    try {
      await widget.client.executeGuestAction(widget.guest, action);
      if (!mounted) {
        return;
      }
      _changed.value = true;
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
      await _refreshData(force: true);
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(localizedError(context.l10n, error))),
      );
    } finally {
      if (mounted) {
        _pending.value = null;
      }
    }
  }

  /// Start when stopped, Shutdown when running; the sheet keeps the rest.
  Widget? _buildPrimaryPowerControl(
    AppLocalizations l10n,
    PveResource guest,
    GuestAction? pending,
  ) {
    if (pending != null) {
      // Same height as the BButton it replaces (48 dp with its hit area), so
      // the header does not shift when an action starts or ends.
      return Semantics(
        liveRegion: true,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: kMinInteractiveDimension,
          ),
          child: Row(
            key: const Key('guestPendingAction'),
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const ExcludeSemantics(
                child: SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  _pendingLabel(l10n, pending),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (guest.template) {
      return BButton(
        key: const Key('guestCloneButton'),
        onPressed: () => _onMoreSelected('clone'),
        icon: Icons.copy_rounded,
        label: l10n.clone,
      );
    }
    final GuestAction action;
    switch (guest.status) {
      case 'running':
        action = GuestAction.shutdown;
      case 'stopped':
        action = GuestAction.start;
      default:
        return null;
    }
    return BButton(
      key: const Key('guestPrimaryPowerButton'),
      onPressed: () => _runAction(action),
      icon: action.icon,
      label: action.localizedLabel(l10n),
    );
  }

  Widget _buildActionBar(BuildContext context) {
    final l10n = context.l10n;
    return ListenableBuilder(
      listenable: Listenable.merge([_view, _pending]),
      builder: (context, _) {
        final guest = _view.value.guest;
        final power = _buildPrimaryPowerControl(l10n, guest, _pending.value);
        // The console button sits under the power button, only while running.
        final showConsoleButton = guest.status == 'running' && !guest.template;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ?power,
            SmoothReveal(
              show: showConsoleButton,
              child: Padding(
                padding: const EdgeInsets.only(top: AppSpace.sm),
                child: SizedBox(
                  width: double.infinity,
                  child: BButton(
                    key: const Key('guestConsoleButton'),
                    primary: false,
                    onPressed: guest.type == 'qemu' && guest.vmid != null
                        ? _showVmConsoleSheet
                        : _openConsole,
                    icon: Icons.terminal_rounded,
                    label: l10n.openRemoteTerminal,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildAppBarActions(BuildContext context) {
    final l10n = context.l10n;
    return ListenableBuilder(
      listenable: Listenable.merge([_view, _pending, _canClone]),
      builder: (context, _) {
        final guest = _view.value.guest;
        final canClone = _canClone.value;
        // Four actions need about 192 dp: on a narrow screen or at a large
        // text scale the less-used two move into the overflow menu so the
        // title keeps room.
        final narrow =
            MediaQuery.sizeOf(context).width < 400 ||
            MediaQuery.textScalerOf(context).scale(14) > 14 * 1.3;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!narrow) ...[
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
            ],
            if (!guest.template)
              IconButton(
                tooltip: l10n.powerActions,
                onPressed: _pending.value != null ? null : _showPowerActions,
                icon: const Icon(Icons.power_settings_new_rounded),
              ),
            PopupMenuButton<String>(
              key: const Key('guestMoreMenu'),
              tooltip: l10n.moreActions,
              enabled: _pending.value == null,
              onSelected: _onMoreSelected,
              itemBuilder: (_) => [
                if (narrow) ...[
                  PopupMenuItem(
                    value: 'snapshots',
                    child: MenuRow(
                      icon: Icons.photo_camera_back_rounded,
                      label: l10n.snapshots,
                    ),
                  ),
                  PopupMenuItem(
                    value: 'config',
                    child: MenuRow(
                      icon: Icons.tune_rounded,
                      label: l10n.hardwareConfig,
                    ),
                  ),
                ],
                if (canClone && !guest.template)
                  PopupMenuItem(
                    value: 'clone',
                    child: MenuRow(icon: Icons.copy_rounded, label: l10n.clone),
                  ),
                if (canClone && !guest.template)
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
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tasksRow = BRow(
      key: const Key('guestTasksRow'),
      leading: const Icon(Icons.history_rounded),
      title: Text(l10n.tasks),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: () =>
          Navigator.of(context, rootNavigator: widget.embedded).push<void>(
            MaterialPageRoute<void>(
              builder: (_) =>
                  GuestTasksScreen(client: widget.client, guest: widget.guest),
            ),
          ),
    );
    final scaffold = Scaffold(
      appBar: BAppBar(
        automaticallyImplyLeading: !widget.embedded,
        compact: widget.embedded,
        title: ValueListenableBuilder<_GuestView>(
          valueListenable: _view,
          builder: (context, view, _) => Text(
            view.guest.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        actions: [_buildAppBarActions(context)],
      ),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: _GuestHeader(
              view: _view,
              actionBar: _buildActionBar(context),
            ),
          ),
          SliverToBoxAdapter(
            child: ValueListenableBuilder<String>(
              valueListenable: _notes,
              builder: (context, notes, _) => notes.isEmpty
                  ? const SizedBox.shrink()
                  : BRow(
                      key: const Key('guestNotesCard'),
                      leading: const Icon(Icons.sticky_note_2_rounded),
                      title: Text(l10n.notes),
                      subtitle: SelectableText(notes),
                    ),
            ),
          ),
          SliverToBoxAdapter(child: tasksRow),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(top: AppSpace.lg),
              child: ValueListenableBuilder<String>(
                valueListenable: _timeframe,
                builder: (context, selected, _) => BTabBar(
                  labels: [
                    for (final value in _timeframes)
                      _timeframeLabel(l10n, value),
                  ],
                  index: _timeframes.indexOf(selected),
                  onChanged: (i) => _setTimeframe(_timeframes[i]),
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              AppSpace.lg,
              AppSpace.lg,
              AppSpace.lg,
              AppSpace.lg + MediaQuery.viewPaddingOf(context).bottom,
            ),
            sliver: SliverToBoxAdapter(
              child: ValueListenableBuilder<_HistoryState>(
                valueListenable: _history,
                builder: (context, state, _) {
                  final data = state.data;
                  if (data != null) {
                    return PerformanceHistoryCard.fromData(data: data);
                  }
                  final error = state.error;
                  if (error != null) {
                    return BPanel(child: Text(localizedError(l10n, error)));
                  }
                  return const SizedBox(
                    height: 212,
                    child: Center(
                      child: SizedBox(
                        width: 160,
                        child: BProgress.indeterminate(),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );

    if (widget.embedded) {
      return scaffold;
    }
    // After a power action the dashboard needs a `true` result to refresh,
    // which only a manual pop can hand back: back is intercepted only then
    // (that is the state to unwind). Until then the system pops the route, so
    // predictive back keeps working; the dashboard treats the null result as
    // "nothing changed".
    return ValueListenableBuilder<bool>(
      valueListenable: _changed,
      child: scaffold,
      builder: (context, changed, child) => PopScope<Object?>(
        canPop: !changed,
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop) {
            Navigator.of(context).pop(true);
          }
        },
        child: child!,
      ),
    );
  }

  static String _timeframeLabel(AppLocalizations l10n, String value) =>
      switch (value) {
        'hour' => l10n.timeframeHour,
        'day' => l10n.timeframeDay,
        'week' => l10n.timeframeWeek,
        'month' => l10n.timeframeMonth,
        'year' => l10n.timeframeYear,
        _ => value,
      };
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

/// Name, type, status and usage on the page background (no card), then the
/// action bar. Only this block listens to the status poll.
class _GuestHeader extends StatelessWidget {
  const _GuestHeader({required this.view, required this.actionBar});

  final ValueListenable<_GuestView> view;
  final Widget actionBar;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final b = context.b;
    final type = Theme.of(context).textTheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: b.line)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: ValueListenableBuilder<_GuestView>(
          valueListenable: view,
          child: actionBar,
          builder: (context, state, actions) {
            final guest = state.guest;
            final isDiskUsageLoading = _isDiskUsageLoading(
              guest,
              isGuestStatusRefreshing: state.refreshing,
            );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      guest.type == 'qemu'
                          ? Icons.desktop_windows_rounded
                          : Icons.inventory_2_rounded,
                      color: b.fg2,
                    ),
                    const SizedBox(width: AppSpace.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          CopyableText(
                            guest.name,
                            style: type.headlineMedium?.copyWith(color: b.fg),
                          ),
                          const SizedBox(height: AppSpace.xs),
                          CopyableText(
                            '${localizedResourceType(l10n, guest.type)} '
                            '${guest.vmid} · ${guest.node}',
                            copyValue: '${guest.vmid}',
                            style: type.bodyMedium?.copyWith(
                              color: b.fg3Text,
                              fontFamily: kMonoFamily,
                            ),
                          ),
                        ],
                      ),
                    ),
                    StatusPill(status: guest.status),
                  ],
                ),
                const SizedBox(height: AppSpace.lg),
                UsageLine(
                  label: 'CPU',
                  value: guest.cpu,
                  text: percent(guest.cpu),
                ),
                const SizedBox(height: AppSpace.md),
                UsageLine(
                  label: l10n.memory,
                  value: guest.memoryRatio,
                  text:
                      '${bytes(guest.memoryUsed)} / ${bytes(guest.memoryTotal)}',
                ),
                const SizedBox(height: AppSpace.md),
                UsageLine(
                  label: l10n.disk,
                  value: guest.diskRatio,
                  text: isDiskUsageLoading
                      ? ''
                      : '${bytes(guest.diskUsed)} / ${bytes(guest.diskTotal)}',
                  isLoading: isDiskUsageLoading,
                ),
                const SizedBox(height: AppSpace.lg),
                actions!,
              ],
            );
          },
        ),
      ),
    );
  }
}
