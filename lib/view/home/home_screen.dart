import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:pve_manager/app/app_links.dart';
import 'package:pve_manager/core/l10n/l10n_extensions.dart';
import 'package:pve_manager/core/theme/app_tokens.dart';
import 'package:pve_manager/core/ui/glass_chrome.dart';
import 'package:pve_manager/core/widgets/inline_message.dart';
import 'package:pve_manager/data/models/pve_server_config.dart';
import 'package:pve_manager/data/repositories/server_repository.dart';
import 'package:pve_manager/data/repositories/snapshot_cache.dart';
import 'package:pve_manager/data/services/proxmox_api_exception.dart';
import 'package:pve_manager/data/services/proxmox_client.dart';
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
  bool _isInitializing = true;
  bool _isLoading = false;
  Object? _connectingServerKey;
  String? _error;

  @override
  void initState() {
    super.initState();
    _links.addListener(_onLink);
    _loadServers();
  }

  @override
  void dispose() {
    _links.removeListener(_onLink);
    super.dispose();
  }

  Future<bool> _loadServers() async {
    try {
      final servers = await _repository.getServers();
      if (!mounted) {
        return true;
      }
      setState(() {
        _servers
          ..clear()
          ..addAll(servers.where((s) => !_pendingDeleteIds.contains(s.id)));
        _isInitializing = false;
      });
      unawaited(_onLink());
      return true;
    } on Object catch (error) {
      if (!mounted) {
        return false;
      }
      setState(() {
        _error = localizedError(context.l10n, error);
        _isInitializing = false;
      });
      return false;
    }
  }

  /// Handles a shared address or a tapped alert once the list is loaded.
  Future<void> _onLink() async {
    if (!mounted || _isInitializing) {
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

  Future<void> _openServerForm({
    PveServerConfig? server,
    int? index,
    String? initialOrigin,
  }) async {
    final result = await showGlassDialog<PveServerConfig>(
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
      final choice = await showGlassDialog<_DuplicateChoice>(
        context: context,
        builder: (context) => AlertDialog(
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
        await _openServerForm(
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
      setState(() {
        _error = null;
        if (index == null) {
          _servers.insert(0, saved);
        } else {
          _servers[index] = saved;
        }
      });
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
      setState(() {
        _error = localizedError(context.l10n, error);
      });
    }
  }

  Future<void> _showServerActions(int index) async {
    final server = _servers[index];
    final action = await showGlassSheet<ServerCardAction>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit_rounded),
              title: Text(context.l10n.edit),
              subtitle: Text(server.name),
              onTap: () => Navigator.of(context).pop(ServerCardAction.edit),
            ),
            ListTile(
              leading: const Icon(Icons.copy_rounded),
              title: Text(context.l10n.duplicate),
              onTap: () =>
                  Navigator.of(context).pop(ServerCardAction.duplicate),
            ),
            ListTile(
              leading: Icon(
                Icons.delete_outline_rounded,
                color: Theme.of(context).colorScheme.error,
              ),
              title: Text(
                context.l10n.delete,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              onTap: () => Navigator.of(context).pop(ServerCardAction.delete),
            ),
          ],
        ),
      ),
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
    setState(() {
      _servers.removeAt(index);
      _error = null;
      if (id != null) {
        _pendingDeleteIds.add(id);
      }
    });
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
      setState(() {
        _servers.insert(
          index > _servers.length ? _servers.length : index,
          server,
        );
      });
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
      setState(() {
        _error = localizedError(context.l10n, failure!);
      });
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
        barrierColor: AppPalette.scrim,
        transitionDuration: const Duration(milliseconds: 220),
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
          final curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          );
          return SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(1, 0),
              end: Offset.zero,
            ).animate(curved),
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

    setState(() {
      _isLoading = true;
      _connectingServerKey = _serverKey(server);
      _error = null;
    });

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
      setState(() {
        final index = _servers.indexWhere((item) => item.id == server.id);
        if (index != -1) {
          _servers[index] = connectedServer;
        }
        _isLoading = false;
        _connectingServerKey = null;
      });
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
      setState(() {
        _error = localizedError(context.l10n, error);
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _connectingServerKey = null;
        });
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
        final trusted = await showGlassDialog<bool>(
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
    final result = await showGlassDialog<bool>(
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

  Widget _buildServerCard(int index) {
    final server = _servers[index];
    return ServerCard(
      server: server,
      isConnecting: _isLoading && _connectingServerKey == _serverKey(server),
      onTap: () => _connect(server),
      onLongPress: () => _showServerActions(index),
      onAction: (action) => _applyServerAction(server, action),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final wide = MediaQuery.sizeOf(context).width >= serverGridBreakpoint;

    return Scaffold(
      appBar: GlassAppBar(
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
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisAlignment: _isInitializing || _servers.isEmpty
                    ? MainAxisAlignment.center
                    : MainAxisAlignment.start,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_isInitializing)
                    const Center(child: CircularProgressIndicator())
                  else if (_servers.isEmpty)
                    Flexible(
                      child: Center(
                        child: SingleChildScrollView(
                          child: EmptyServers(onAdd: _openServerForm),
                        ),
                      ),
                    )
                  else
                    Flexible(
                      child: wide
                          ? SingleChildScrollView(
                              padding: const EdgeInsets.only(top: 8),
                              child: LayoutBuilder(
                                builder: (context, constraints) {
                                  final cellWidth =
                                      (constraints.maxWidth - 12) / 2;
                                  return Wrap(
                                    spacing: 12,
                                    runSpacing: 12,
                                    children: [
                                      for (var i = 0; i < _servers.length; i++)
                                        SizedBox(
                                          width: cellWidth,
                                          child: _buildServerCard(i),
                                        ),
                                    ],
                                  );
                                },
                              ),
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.only(top: 8),
                              shrinkWrap: true,
                              itemCount: _servers.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 12),
                              itemBuilder: (context, index) =>
                                  _buildServerCard(index),
                            ),
                    ),
                  if (_error != null) ...[
                    const SizedBox(height: 16),
                    InlineMessage(
                      icon: Icons.error_outline_rounded,
                      text: _error!,
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ],
                ],
              ),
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

    return AlertDialog(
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
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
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
