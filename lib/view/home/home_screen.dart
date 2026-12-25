import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:pve_manager/app/app_links.dart';
import 'package:pve_manager/core/l10n/l10n_extensions.dart';
import 'package:pve_manager/core/widgets/inline_message.dart';
import 'package:pve_manager/data/models/pve_server_config.dart';
import 'package:pve_manager/data/repositories/server_repository.dart';
import 'package:pve_manager/data/repositories/snapshot_cache.dart';
import 'package:pve_manager/data/services/proxmox_api_exception.dart';
import 'package:pve_manager/data/services/proxmox_client.dart';
import 'package:pve_manager/ui/b_theme_extensions.dart';
import 'package:pve_manager/ui/tokens.dart';
import 'package:pve_manager/ui/widgets/b_app_bar.dart';
import 'package:pve_manager/ui/widgets/b_dialog.dart';
import 'package:pve_manager/ui/widgets/b_row.dart';
import 'package:pve_manager/ui/widgets/b_sheet.dart';
import 'package:pve_manager/view/dashboard/dashboard_screen.dart';
import 'package:pve_manager/view/home/widgets/certificate_trust_dialog.dart';
import 'package:pve_manager/view/home/widgets/empty_servers.dart';
import 'package:pve_manager/view/home/widgets/server_card.dart';
import 'package:pve_manager/view/home/widgets/server_form_dialog.dart';
import 'package:pve_manager/view/settings/settings_screen.dart';

const double _settingsSidebarWidth = 400;
const double _settingsSidebarBreakpoint = 840;

/// Width from which the server list becomes a two-column grid.
const double serverGridBreakpoint = 840;

/// Settings open as a full-height side pane on wide screens and in landscape.
bool useSettingsPane(Size size) =>
    size.width >= _settingsSidebarBreakpoint || size.width > size.height;

/// How long the delete can be undone.
const Duration serverUndoDuration = Duration(seconds: 6);

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.autoRefreshIntervalListenable,
    required this.onAutoRefreshIntervalChanged,
    this.repository,
    this.linkInbox,
  });

  final ValueListenable<Duration> autoRefreshIntervalListenable;
  final ValueChanged<Duration> onAutoRefreshIntervalChanged;

  /// Replaceable in tests; defaults to the shared repository.
  final ServerRepository? repository;

  /// Replaceable in tests; defaults to the shared link inbox.
  final AppLinkInbox? linkInbox;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final List<PveServerConfig> _servers = <PveServerConfig>[];
  late final ServerRepository _repository =
      widget.repository ?? ServerRepository.instance;
  late final AppLinkInbox _links = widget.linkInbox ?? AppLinkInbox.instance;
  // Servers removed from the list whose delete can still be undone.
  final Set<int> _pendingDeleteIds = <int>{};
  // The list, the loading flag, the connecting row and the error each have a
  // listenable, so a change rebuilds only the list subtree, never the app bar
  // or an open dialog.
  final ValueNotifier<List<PveServerConfig>> _list =
      ValueNotifier<List<PveServerConfig>>(const <PveServerConfig>[]);
  final ValueNotifier<bool> _initializing = ValueNotifier<bool>(true);
  final ValueNotifier<Object?> _connecting = ValueNotifier<Object?>(null);
  final ValueNotifier<String?> _error = ValueNotifier<String?>(null);
  bool _isLoading = false;

  bool get _isInitializing => _initializing.value;

  /// Pushes the server list to the list view, unless it holds the same
  /// servers in the same order (a reload or a connect that changed nothing).
  void _publish() {
    final current = _list.value;
    if (current.length == _servers.length) {
      var same = true;
      for (var i = 0; i < current.length && same; i++) {
        same = identical(current[i], _servers[i]) ||
            mapEquals(current[i].toMap(), _servers[i].toMap());
      }
      if (same) {
        return;
      }
    }
    _list.value = List<PveServerConfig>.unmodifiable(_servers);
  }

  void _setError(String? value) {
    if (_error.value != value) {
      _error.value = value;
    }
  }

  @override
  void initState() {
    super.initState();
    _links.addListener(_onLink);
    _loadServers();
  }

  @override
  void dispose() {
    _links.removeListener(_onLink);
    _list.dispose();
    _initializing.dispose();
    _connecting.dispose();
    _error.dispose();
    super.dispose();
  }

  Future<bool> _loadServers() async {
    try {
      final servers = await _repository.getServers();
      if (!mounted) {
        return true;
      }
      _servers
        ..clear()
        ..addAll(servers.where((s) => !_pendingDeleteIds.contains(s.id)));
      _publish();
      _initializing.value = false;
      unawaited(_onLink());
      return true;
    } on Object catch (error) {
      if (!mounted) {
        return false;
      }
      _setError(localizedError(context.l10n, error));
      _initializing.value = false;
      return false;
    }
  }

  /// Handles a shared address or a tapped alert once the list is loaded.
  /// The link is only taken when it can be handled now: during a connect or
  /// while the server form is open it stays in the inbox, and the action that
  /// was in the way runs this again when it finishes.
  Future<void> _onLink() async {
    if (!mounted || _isInitializing || _isLoading || _formOpen) {
      return;
    }
    if (_links.value == null) {
      return;
    }
    final link = _links.take();
    switch (link) {
      case null:
        return;
      case AddServerLink(:final origin):
        await _openServerForm(initialOrigin: origin);
      case OpenNodeLink(:final serverId, :final node):
        for (final server in _servers) {
          if (server.id == serverId) {
            await _connect(server, openNode: node);
            return;
          }
        }
    }
  }

  var _formOpen = false;

  /// Runs the server form flow; a link that arrived meanwhile is handled
  /// afterwards (see [_onLink]).
  Future<void> _openServerForm({
    PveServerConfig? server,
    int? index,
    String? initialOrigin,
  }) async {
    if (_formOpen) {
      return;
    }
    _formOpen = true;
    try {
      await _runServerForm(
        server: server,
        index: index,
        initialOrigin: initialOrigin,
      );
    } finally {
      _formOpen = false;
      if (mounted) {
        unawaited(_onLink());
      }
    }
  }

  Future<void> _runServerForm({
    PveServerConfig? server,
    int? index,
    String? initialOrigin,
  }) async {
    final result = await showBDialog<PveServerConfig>(
      context: context,
      builder: (context) =>
          ServerFormDialog(server: server, initialOrigin: initialOrigin),
    );

    if (result == null) {
      return;
    }

    final candidate = index == null ? result : result.copyWith(id: server?.id);
    final duplicate = findDuplicateServer(_servers, candidate);
    if (duplicate != null && mounted) {
      final choice = await showBDialog<_DuplicateChoice>(
        context: context,
        builder: (context) => BDialog(
          title: Text(context.l10n.duplicateServerTitle),
          content: Text(context.l10n.duplicateServerBody(duplicate.name)),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(context.l10n.cancel),
            ),
            TextButton(
              key: const Key('duplicateAddAnyway'),
              onPressed: () =>
                  Navigator.of(context).pop(_DuplicateChoice.addAnyway),
              child: Text(context.l10n.addAnyway),
            ),
            FilledButton(
              key: const Key('duplicateEditExisting'),
              onPressed: () =>
                  Navigator.of(context).pop(_DuplicateChoice.editExisting),
              child: Text(context.l10n.editExisting),
            ),
          ],
        ),
      );
      if (choice == _DuplicateChoice.editExisting && mounted) {
        await _runServerForm(
          server: duplicate,
          index: _servers.indexWhere((s) => s.id == duplicate.id),
        );
        return;
      }
      if (choice != _DuplicateChoice.addAnyway) {
        return;
      }
    }

    try {
      final serverToSave = index == null
          ? result
          : result.copyWith(
              id: server?.id,
              lastConnectedAt: server?.lastConnectedAt,
            );
      final saved = await _repository.saveServer(
        serverToSave,
        // Only a pin change made in the form is written; otherwise the stored
        // pin (maybe adopted since the form opened) stays.
        writeCertPin: server != null && result.certSha256 != server.certSha256,
      );
      final savedId = saved.id;
      if (server != null &&
          savedId != null &&
          (server.origin != saved.origin ||
              server.username != saved.username)) {
        // The old address's cached inventory would otherwise stay on disk.
        await SnapshotCache.instance.clear('id$savedId');
      }
      if (!mounted) {
        return;
      }
      _setError(null);
      if (index == null) {
        _servers.insert(0, saved);
      } else {
        _servers[index] = saved;
      }
      _publish();
      if (saved.sendsPasswordOverHttp) {
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(
            SnackBar(
              duration: const Duration(seconds: 8),
              content: Text(context.l10n.plainHttpPasswordWarning),
            ),
          );
      }
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      _setError(localizedError(context.l10n, error));
    }
  }

  Future<void> _showServerActions(int index) async {
    final server = _servers[index];
    final action = await showBSheet<ServerCardAction>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        final bad = context.statusColors.bad;
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              BRow(
                leading: const Icon(Icons.edit_rounded),
                title: Text(context.l10n.edit),
                subtitle: Text(server.name),
                onTap: () => Navigator.of(context).pop(ServerCardAction.edit),
              ),
              BRow(
                leading: const Icon(Icons.copy_rounded),
                title: Text(context.l10n.duplicate),
                onTap: () =>
                    Navigator.of(context).pop(ServerCardAction.duplicate),
              ),
              BRow(
                divider: false,
                leading: Icon(Icons.delete_outline_rounded, color: bad),
                title: Text(
                  context.l10n.delete,
                  style: TextStyle(color: bad),
                ),
                onTap: () =>
                    Navigator.of(context).pop(ServerCardAction.delete),
              ),
            ],
          ),
        );
      },
    );

    if (!mounted || action == null) {
      return;
    }
    await _applyServerAction(server, action);
  }

  Future<void> _applyServerAction(
    PveServerConfig server,
    ServerCardAction action,
  ) async {
    final index = _servers.indexWhere(
      (item) =>
          server.id != null ? item.id == server.id : identical(item, server),
    );
    if (index == -1) {
      return;
    }
    switch (action) {
      case ServerCardAction.edit:
        await _openServerForm(server: _servers[index], index: index);
      case ServerCardAction.duplicate:
        final copy = PveServerConfig(
          name: context.l10n.duplicateServerName(server.name),
          origin: server.origin,
          username: server.username,
          password: server.password,
          realm: server.realm,
          ignoreCertificateErrors: server.ignoreCertificateErrors,
          authMode: server.authMode,
          apiTokenId: server.apiTokenId,
          apiTokenSecret: server.apiTokenSecret,
          certSha256: server.certSha256,
        );
        await _openServerForm(server: copy);
      case ServerCardAction.delete:
        _deleteWithUndo(_servers[index], index);
    }
  }

  /// Takes the server off the list at once and offers Undo. The saved
  /// config and its secret are wiped only after the snack bar closes.
  void _deleteWithUndo(PveServerConfig server, int index) {
    final id = server.id;
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    _servers.removeAt(index);
    _setError(null);
    if (id != null) {
      _pendingDeleteIds.add(id);
    }
    _publish();
    messenger.clearSnackBars();
    final closed = messenger
        .showSnackBar(
          SnackBar(
            persist: false,
            duration: serverUndoDuration,
            content: Text(l10n.serverDeleted(server.name)),
            action: SnackBarAction(label: l10n.undo, onPressed: () {}),
          ),
        )
        .closed;
    unawaited(closed.then((reason) => _finishDelete(server, index, reason)));
  }

  Future<void> _finishDelete(
    PveServerConfig server,
    int index,
    SnackBarClosedReason reason,
  ) async {
    final id = server.id;
    if (reason == SnackBarClosedReason.action) {
      if (id != null) {
        _pendingDeleteIds.remove(id);
      }
      if (!mounted) {
        return;
      }
      _servers.insert(
        index > _servers.length ? _servers.length : index,
        server,
      );
      _publish();
      return;
    }
    Object? failure;
    try {
      if (id != null) {
        await _repository.deleteServer(id);
      }
    } on Object catch (error) {
      failure = error;
    }
    if (id != null) {
      _pendingDeleteIds.remove(id);
    }
    if (failure != null && mounted) {
      _setError(localizedError(context.l10n, failure));
      // The server is still saved: bring it back into the list.
      unawaited(_loadServers());
    }
  }

  Future<void> _openSettings() async {
    if (useSettingsPane(MediaQuery.sizeOf(context))) {
      await showGeneralDialog<void>(
        context: context,
        barrierDismissible: true,
        barrierLabel: MaterialLocalizations.of(
          context,
        ).modalBarrierDismissLabel,
        barrierColor: const Color(0x99000000),
        transitionDuration: BMotion.enter,
        pageBuilder: (context, animation, secondaryAnimation) {
          return Align(
            alignment: Alignment.centerRight,
            child: SizedBox(
              width: _settingsSidebarWidth,
              height: double.infinity,
              child: SettingsScreen(
                autoRefreshIntervalListenable:
                    widget.autoRefreshIntervalListenable,
                onAutoRefreshIntervalChanged:
                    widget.onAutoRefreshIntervalChanged,
                embedded: true,
              ),
            ),
          );
        },
        transitionBuilder: (context, animation, secondaryAnimation, child) {
          return SlideTransition(
            position: animation.drive(
              Tween<Offset>(
                begin: const Offset(1, 0),
                end: Offset.zero,
              ).chain(CurveTween(curve: BMotion.curve)),
            ),
            child: child,
          );
        },
      );
      return;
    }

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SettingsScreen(
          autoRefreshIntervalListenable: widget.autoRefreshIntervalListenable,
          onAutoRefreshIntervalChanged: widget.onAutoRefreshIntervalChanged,
        ),
      ),
    );
  }

  Future<void> _connect(PveServerConfig server, {String? openNode}) async {
    if (_isLoading) {
      return;
    }

    _isLoading = true;
    _connecting.value = _serverKey(server);
    _setError(null);

    ProxmoxClient? opened;
    try {
      final session = await _loginTrusting(server);
      if (session == null) {
        return;
      }
      final client = opened = session.client;
      server = session.server;
      client.preloadClusterNodeThermalStates();
      unawaited(client.preloadClusterGuestDiskUsage());
      if (!mounted) {
        client.close();
        return;
      }
      final connectedServer = await _repository.markConnected(server);
      final index = _servers.indexWhere((item) => item.id == server.id);
      if (index != -1) {
        _servers[index] = connectedServer;
        _publish();
      }
      _isLoading = false;
      _connecting.value = null;
      if (!mounted) {
        client.close();
        return;
      }
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => DashboardScreen(
            client: client,
            serverName: server.name,
            autoRefreshIntervalListenable: widget.autoRefreshIntervalListenable,
            initialNode: openNode,
          ),
        ),
      );
    } on Object catch (error) {
      opened?.close();
      if (!mounted) {
        return;
      }
      _setError(localizedError(context.l10n, error));
    } finally {
      _isLoading = false;
      if (mounted) {
        _connecting.value = null;
        unawaited(_onLink());
      }
    }
  }

  /// Logs in, asking the user first when the server shows a self-signed
  /// certificate that is new or differs from the pinned one. Null when the
  /// user declined or cancelled.
  Future<({ProxmoxClient client, PveServerConfig server})?> _loginTrusting(
    PveServerConfig server,
  ) async {
    var current = server;
    while (true) {
      final client = current.createClient();
      try {
        if (!await _loginWithOptionalTfa(client)) {
          client.close();
          return null;
        }
      } on Object {
        final seen = client.rejectedFingerprint;
        client.close();
        if (seen == null || !mounted) {
          rethrow;
        }
        final trusted = await showBDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (context) => CertificateTrustDialog(
            host: current.host,
            fingerprint: seen,
            previousFingerprint: current.certSha256,
          ),
        );
        if (trusted != true) {
          return null;
        }
        current = await _savePin(current, seen);
        continue;
      }
      final adopted = client.adoptedFingerprint;
      if (adopted != null) {
        current = await _savePin(current, adopted);
      }
      return (client: client, server: current);
    }
  }

  Future<PveServerConfig> _savePin(PveServerConfig server, String pin) {
    final pinned = server.copyWith(certSha256: pin);
    final id = server.id;
    if (id == null) {
      return Future.value(pinned);
    }
    return _repository.updateCertPin(id, pin).then((_) => pinned);
  }

  Future<bool> _loginWithOptionalTfa(ProxmoxClient client) async {
    try {
      await client.login();
      return true;
    } on ProxmoxTfaRequiredException catch (challenge) {
      if (!mounted) {
        return false;
      }

      return _showTwoFactorDialog(client: client, challenge: challenge);
    }
  }

  Future<bool> _showTwoFactorDialog({
    required ProxmoxClient client,
    required ProxmoxTfaRequiredException challenge,
  }) async {
    final result = await showBDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) =>
          _TwoFactorDialog(client: client, challenge: challenge),
    );
    return result ?? false;
  }

  Object _serverKey(PveServerConfig server) {
    return server.id ??
        Object.hash(
          server.origin,
          server.username,
          server.realm,
          server.authMode,
          server.apiTokenId,
        );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final wide = MediaQuery.sizeOf(context).width >= serverGridBreakpoint;

    return Scaffold(
      appBar: BAppBar(
        title: Text(l10n.appTitle),
        actions: [
          IconButton(
            tooltip: l10n.settings,
            onPressed: _openSettings,
            icon: const Icon(Icons.settings_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: wide ? 1120 : 560),
            child: _ServerList(
              list: _list,
              initializing: _initializing,
              connecting: _connecting,
              error: _error,
              wide: wide,
              serverKey: _serverKey,
              onAdd: _openServerForm,
              onConnect: _connect,
              onLongPress: _showServerActions,
              onAction: _applyServerAction,
            ),
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: l10n.addServer,
        onPressed: _openServerForm,
        child: const Icon(Icons.add_rounded),
      ),
    );
  }
}

/// The scrolling body of the home screen. It listens to the list, loading and
/// error notifiers itself, so the screen's State does not rebuild for them.
class _ServerList extends StatelessWidget {
  const _ServerList({
    required this.list,
    required this.initializing,
    required this.connecting,
    required this.error,
    required this.wide,
    required this.serverKey,
    required this.onAdd,
    required this.onConnect,
    required this.onLongPress,
    required this.onAction,
  });

  final ValueListenable<List<PveServerConfig>> list;
  final ValueListenable<bool> initializing;
  final ValueListenable<Object?> connecting;
  final ValueListenable<String?> error;
  final bool wide;
  final Object Function(PveServerConfig) serverKey;
  final VoidCallback onAdd;
  final Future<void> Function(PveServerConfig server) onConnect;
  final Future<void> Function(int index) onLongPress;
  final Future<void> Function(PveServerConfig, ServerCardAction) onAction;

  Widget _row(int index, List<PveServerConfig> servers) {
    final server = servers[index];
    return ValueListenableBuilder<Object?>(
      valueListenable: connecting,
      builder: (context, key, _) => ServerCard(
        server: server,
        isConnecting: key != null && key == serverKey(server),
        onTap: () => onConnect(server),
        onLongPress: () => onLongPress(index),
        onAction: (action) => onAction(server, action),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([list, initializing, error]),
      builder: (context, _) {
        final servers = list.value;
        final message = error.value;
        final errorBox = message == null
            ? null
            : Padding(
                padding: const EdgeInsets.only(top: AppSpace.lg),
                child: InlineMessage(
                  icon: Icons.error_outline_rounded,
                  text: message,
                  color: context.statusColors.bad,
                ),
              );
        if (initializing.value || servers.isEmpty) {
          return CustomScrollView(
            slivers: [
              SliverFillRemaining(
                hasScrollBody: false,
                child: Padding(
                  padding: const EdgeInsets.all(AppSpace.lg),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (initializing.value)
                        const Center(child: CircularProgressIndicator())
                      else
                        Center(child: EmptyServers(onAdd: onAdd)),
                      ?errorBox,
                    ],
                  ),
                ),
              ),
            ],
          );
        }
        final textScale = MediaQuery.textScalerOf(context).scale(1);
        return CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.lg,
                AppSpace.sm,
                AppSpace.lg,
                0,
              ),
              sliver: wide
                  ? SliverGrid(
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        crossAxisSpacing: AppSpace.lg,
                        // Padding 24, title 20, three 18 dp subtitle lines.
                        mainAxisExtent: 24 + 74 * textScale,
                      ),
                      delegate: SliverChildBuilderDelegate(
                        (context, index) => _row(index, servers),
                        childCount: servers.length,
                      ),
                    )
                  : SliverList.builder(
                      itemCount: servers.length,
                      itemBuilder: (context, index) => _row(index, servers),
                    ),
            ),
            if (errorBox != null)
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.lg),
                sliver: SliverToBoxAdapter(child: errorBox),
              ),
            // Room for the add button over the last row.
            const SliverToBoxAdapter(child: SizedBox(height: 88)),
          ],
        );
      },
    );
  }
}

class _TwoFactorDialog extends StatefulWidget {
  const _TwoFactorDialog({required this.client, required this.challenge});

  final ProxmoxClient client;
  final ProxmoxTfaRequiredException challenge;

  @override
  State<_TwoFactorDialog> createState() => _TwoFactorDialogState();
}

enum _DuplicateChoice { addAnyway, editExisting }

/// The response PVE expects: TOTP codes as typed, recovery codes with the
/// `recovery:` prefix (added here when the user chose "recovery code").
String twoFactorResponse(String input, {required bool recovery}) {
  final text = input.trim();
  if (!recovery || text.toLowerCase().startsWith('recovery:')) {
    return text;
  }
  return 'recovery:$text';
}

class _TwoFactorDialogState extends State<_TwoFactorDialog> {
  final _controller = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  bool _isSubmitting = false;
  bool _recovery = false;
  String? _submitError;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSubmitting || !(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    setState(() {
      _isSubmitting = true;
      _submitError = null;
    });

    try {
      await widget.client.completeTwoFactor(
        widget.challenge,
        twoFactorResponse(_controller.text, recovery: _recovery),
      );
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop(true);
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _submitError = localizedError(context.l10n, error);
        _isSubmitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return BDialog(
      title: Text(l10n.twoFactorTitle),
      content: Form(
        key: _formKey,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _controller,
                autofocus: true,
                enabled: !_isSubmitting,
                autofillHints: const [AutofillHints.oneTimeCode],
                decoration: InputDecoration(
                  labelText: _recovery ? l10n.recoveryCode : l10n.twoFactorCode,
                  hintText: _recovery ? null : l10n.twoFactorCodeHint,
                  prefixIcon: Icon(
                    _recovery ? Icons.key_rounded : Icons.pin_rounded,
                  ),
                ),
                keyboardType: TextInputType.text,
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => unawaited(_submit()),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return l10n.enterTwoFactorCode;
                  }
                  return null;
                },
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  key: const Key('recoveryToggle'),
                  onPressed: _isSubmitting
                      ? null
                      : () => setState(() => _recovery = !_recovery),
                  icon: Icon(_recovery ? Icons.pin_rounded : Icons.key_rounded),
                  label: Text(
                    _recovery
                        ? l10n.useAuthenticatorCode
                        : l10n.useRecoveryCode,
                  ),
                ),
              ),
              if (_submitError != null) ...[
                const SizedBox(height: 12),
                Text(
                  _submitError!,
                  style: TextStyle(color: context.statusColors.bad),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSubmitting
              ? null
              : () => Navigator.of(context).pop(false),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: _isSubmitting ? null : () => unawaited(_submit()),
          child: _isSubmitting
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Theme.of(context).colorScheme.onPrimary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(l10n.verify),
                  ],
                )
              : Text(l10n.verify),
        ),
      ],
    );
  }
}
