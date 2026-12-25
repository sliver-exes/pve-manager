import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pve_manager/core/l10n/l10n_extensions.dart';
import 'package:pve_manager/core/settings/terminal_font.dart';
import 'package:pve_manager/core/terminal/debounced_save.dart';
import 'package:pve_manager/core/terminal/extra_keys_mode.dart';
import 'package:pve_manager/core/terminal/pinch_zoom.dart';
import 'package:pve_manager/core/terminal/terminal_keys.dart';
import 'package:pve_manager/core/widgets/menu_row.dart';
import 'package:pve_manager/data/models/node_terminal_session.dart';
import 'package:pve_manager/data/models/pve_resource.dart';
import 'package:pve_manager/data/repositories/app_settings_repository.dart';
import 'package:pve_manager/data/services/proxmox_client.dart';
import 'package:pve_manager/ui/b_theme_extensions.dart';
import 'package:pve_manager/ui/tokens.dart';
import 'package:pve_manager/ui/widgets/b_app_bar.dart';
import 'package:pve_manager/ui/widgets/b_progress.dart';
import 'package:pve_manager/ui/widgets/b_status_dot.dart';
import 'package:pve_manager/view/terminal_surface/settled_keyboard_inset.dart';
import 'package:pve_manager/view/terminal_surface/terminal_io.dart';
import 'package:pve_manager/view/terminal_surface/terminal_surface.dart';
import 'package:pve_manager/view/terminal_surface/terminal_surface_factory.dart';
import 'package:pve_manager/view/terminal_visuals.dart';

/// Read-only starter commands for the terminal menu. Inserted without Enter.
const List<String> kTerminalQuickCommands = [
  'pveversion',
  'qm list',
  'pct list',
  'df -h',
  'journalctl -u pveproxy -n 50',
];

class LocalTerminalScreen extends StatefulWidget {
  const LocalTerminalScreen.node({
    required this.title,
    required this.client,
    required String node,
    super.key,
  }) : _node = node,
       _guest = null,
       serialPort = null;

  const LocalTerminalScreen.guest({
    required this.title,
    required this.client,
    required PveResource guest,
    this.serialPort,
    super.key,
  }) : _node = null,
       _guest = guest;

  final String title;
  final ProxmoxClient client;
  final String? _node;
  final PveResource? _guest;

  /// Serial port (for example `serial0`) when attaching to a QEMU VM console.
  final String? serialPort;

  @override
  State<LocalTerminalScreen> createState() => _LocalTerminalScreenState();
}

class _LocalTerminalScreenState extends State<LocalTerminalScreen> {
  late final TerminalSurface _surface;
  late final TerminalIo _io;

  static int _consoleCounter = 0;

  /// Console id of this screen: what it connects to plus a counter, so a
  /// second screen on the same guest never shares an emulator with this one
  /// (each connection is its own shell).
  String _consoleId() {
    final target = widget._guest?.id ?? widget._node ?? 'console';
    final serial = widget.serialPort ?? '';
    return 'console:$target:$serial:${_consoleCounter++}';
  }

  ProxmoxTerminalConnection? _connection;
  StreamSubscription<dynamic>? _socketSubscription;
  Timer? _pingTimer;
  Timer? _sttyTimer;
  TerminalSurfaceSize? _lastStty;
  // Connection state, status text, in-flight reconnect and the Ctrl/Alt
  // arming live in notifiers so only the widgets that show them rebuild.
  final ValueNotifier<_TerminalStatus> _status = ValueNotifier(
    const _TerminalStatus(_TerminalConnectionState.connecting, null),
  );
  final ValueNotifier<bool> _reconnecting = ValueNotifier(false);
  final ValueNotifier<(StickyState, StickyState)> _modifiers = ValueNotifier((
    StickyState.off,
    StickyState.off,
  ));
  _TerminalConnectionState get _connectionState => _status.value.state;
  bool _disposed = false;
  bool get _reconnectInFlight => _reconnecting.value;
  set _reconnectInFlight(bool value) {
    if (!_disposed) {
      _reconnecting.value = value;
    }
  }

  int _connectGeneration = 0;
  Timer? _handshakeTimer;
  int _toastRequestId = 0;
  bool _ubuntuPrompt = true;
  // The native Termux view reads scrollback only once, at creation, so the
  // view is not built before the saved settings are applied.
  bool _settingsLoaded = false;
  ExtraKeysBarMode _extraKeysMode = ExtraKeysBarMode.always;
  double _fontSize = terminalFontSizeDefault;
  StreamSubscription<double>? _fontSizeSub;
  // Trailing debounce (400 ms) of the stored font size; flushed in dispose.
  final DebouncedSave<double> _fontSizeSave = DebouncedSave<double>(
    save: AppSettingsRepository.instance.setTerminalFontSize,
  );
  double _zoomStartSize = terminalFontSizeDefault;
  TerminalFont _font = TerminalFont.defaultFont;

  StickyModifier get _ctrl => _io.ctrl;
  StickyModifier get _alt => _io.alt;

  @override
  void initState() {
    super.initState();
    _surface = createTerminalSurface(
      scrollback: terminalScrollbackDefault,
      sessionId: _consoleId(),
    );
    // A surface that zooms by itself (Termux) reports the new size here.
    _fontSizeSub = _surface.fontSizeChanges.listen((size) {
      if (mounted) {
        _fontSize = size;
      }
      _zoomEnd();
    });
    _io = TerminalIo(
      surface: _surface,
      serial: widget.serialPort != null,
      resizeDebounce: const Duration(milliseconds: 120),
      isConnected: () => _connectionState == _TerminalConnectionState.connected,
      sendFrame: (frame) => _connection?.socket.add(frame),
      onModifiersChanged: _syncModifiers,
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_disposed) {
        unawaited(_connect());
      }
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _surface.inputEnabled = false; // also hides the keyboard
    _pingTimer?.cancel();
    _sttyTimer?.cancel();
    unawaited(_fontSizeSub?.cancel());
    _fontSizeSave.dispose();
    _handshakeTimer?.cancel();
    unawaited(_socketSubscription?.cancel());
    unawaited(_connection?.close());
    _io.dispose();
    _surface.dispose();
    super.dispose();
    _status.dispose();
    _reconnecting.dispose();
    _modifiers.dispose();
  }

  Future<void> _loadTerminalSettings() async {
    try {
      final settings = AppSettingsRepository.instance;
      final choice = await settings.getTerminalTheme();
      final prompt = await settings.getUbuntuPrompt();
      final brightBold = await settings.getBrightBold();
      final extraKeysMode = await settings.getExtraKeysBarMode();
      final font = await settings.getTerminalFont();
      final fontSize = await settings.getTerminalFontSize();
      final scrollback = await settings.getTerminalScrollback();
      final bellVibrate = await settings.getBellVibrate();
      if (mounted) {
        setState(() {
          _surface
            ..applyTheme(choice, boldAsBright: brightBold)
            ..applyFont(font, fontSize)
            ..applyBell(vibrate: bellVibrate)
            // Nothing has been written yet (still connecting), so the buffer
            // can be rebuilt with the chosen scrollback.
            ..setScrollback(scrollback);
          _ubuntuPrompt = prompt;
          _extraKeysMode = extraKeysMode;
          _font = font;
          _fontSize = fontSize;
        });
      }
    } on Object {
      // Keep the defaults.
    }
    if (mounted && !_settingsLoaded) {
      setState(() => _settingsLoaded = true);
    }
  }

  /// Starts watching the output for the first shell prompt (see [TerminalIo]).
  void _startPromptWatch() => _io.startPromptWatch(enabled: _ubuntuPrompt);

  static const Duration _handshakeTimeout = Duration(seconds: 15);

  Future<void> _connect() async {
    final l10n = context.l10n;
    final generation = ++_connectGeneration;
    _handshakeTimer?.cancel();
    _setConnectionState(
      _TerminalConnectionState.connecting,
      l10n.terminalConnecting,
    );
    await _loadTerminalSettings();
    if (_disposed || generation != _connectGeneration) {
      return;
    }
    try {
      final apiPath = _terminalApiPath();
      final session = await _createSession();
      final connection = await widget.client.connectTerminalWebSocket(
        apiPath: apiPath,
        session: session,
      );

      if (_disposed || generation != _connectGeneration) {
        // Superseded by a newer connect (or the screen is gone).
        unawaited(connection.close());
        return;
      }

      _connection = connection;
      _socketSubscription = connection.socket.listen(
        _handleSocketMessage,
        onDone: () {
          if (!_disposed &&
              _connectionState != _TerminalConnectionState.disconnected) {
            _setConnectionState(
              _TerminalConnectionState.disconnected,
              l10n.terminalDisconnected,
            );
          }
        },
        onError: (Object error) {
          if (!_disposed &&
              _connectionState != _TerminalConnectionState.disconnected) {
            _setConnectionState(
              _TerminalConnectionState.disconnected,
              localizedError(l10n, error),
            );
          }
        },
      );

      connection.socket.add('${session.user}:${session.ticket}\n');
      _startPing();
      // The server must answer "OK" soon; otherwise the screen would stay in
      // "connecting" forever with the controls locked.
      _handshakeTimer = Timer(_handshakeTimeout, () {
        if (_disposed ||
            generation != _connectGeneration ||
            _connectionState != _TerminalConnectionState.connecting) {
          return;
        }
        unawaited(_connection?.close());
        _setConnectionState(
          _TerminalConnectionState.disconnected,
          l10n.terminalDisconnected,
        );
      });
    } on Object catch (error) {
      if (!_disposed && generation == _connectGeneration) {
        _setConnectionState(
          _TerminalConnectionState.disconnected,
          localizedError(l10n, error),
        );
      }
    }
  }

  String _terminalApiPath() {
    final guest = widget._guest;
    if (guest != null) {
      return widget.client.guestTerminalApiPath(guest);
    }
    return widget.client.nodeTerminalApiPath(widget._node!);
  }

  Future<NodeTerminalSession> _createSession() {
    final guest = widget._guest;
    if (guest != null) {
      return widget.client.createGuestTerminalSession(
        guest,
        serial: widget.serialPort,
      );
    }
    return widget.client.createNodeTerminalSession(widget._node!);
  }

  void _handleSocketMessage(dynamic message) {
    if (_disposed) {
      return;
    }

    if (message is String) {
      _handleSocketText(message);
      return;
    }

    if (message is Uint8List) {
      _handleSocketBytes(message);
      return;
    }

    if (message is List<int>) {
      _handleSocketBytes(Uint8List.fromList(message));
    }
  }

  void _handleSocketText(String data) {
    if (_connectionState == _TerminalConnectionState.connecting) {
      if (!data.startsWith('OK')) {
        unawaited(_connection?.close());
        _setConnectionState(
          _TerminalConnectionState.disconnected,
          context.l10n.terminalAuthenticationFailed,
        );
        return;
      }

      _setConnectionState(_TerminalConnectionState.connected, null);
      _io.sendCurrentSize();
      _wakeSerialConsole();
      _startPromptWatch();
      _requestKeyboardAfterFrame(clearSelection: false);
      final remaining = data.substring(2);
      if (remaining.isNotEmpty) {
        _io.writeOutput(remaining);
      }
      return;
    }

    if (_connectionState == _TerminalConnectionState.connected) {
      _io.writeOutput(data);
    }
  }

  void _handleSocketBytes(Uint8List bytes) {
    if (_connectionState == _TerminalConnectionState.connecting) {
      if (bytes.length < 2 || bytes[0] != 0x4f || bytes[1] != 0x4b) {
        unawaited(_connection?.close());
        _setConnectionState(
          _TerminalConnectionState.disconnected,
          context.l10n.terminalAuthenticationFailed,
        );
        return;
      }

      _setConnectionState(_TerminalConnectionState.connected, null);
      _io.sendCurrentSize();
      _wakeSerialConsole();
      _startPromptWatch();
      _requestKeyboardAfterFrame(clearSelection: false);
      if (bytes.length > 2) {
        _io.addOutputBytes(bytes.sublist(2));
      }
      return;
    }

    if (_connectionState == _TerminalConnectionState.connected) {
      _io.addOutputBytes(bytes);
    }
  }

  /// A serial getty only prints its login prompt after receiving input.
  void _wakeSerialConsole() {
    if (widget.serialPort != null) {
      _io.sendInput('\r');
    }
  }

  /// Serial consoles get no resize events, so set the size with stty.
  void _fitSerialSize() {
    _io.sendInput('stty rows ${_surface.rows} cols ${_surface.cols}\r');
  }

  void _zoomStart() => _zoomStartSize = _fontSize;

  void _zoomUpdate(double scale) {
    final next = zoomedTerminalFontSize(_zoomStartSize, scale);
    if (next != _fontSize) {
      _surface.applyFont(_font, next);
      _fontSize = next;
    }
  }

  /// Persists the new size. The view resizes itself and the resize frame is
  /// sent by [_sendResize]. A serial console has no resize frames, so its
  /// tty size is refreshed with stty, but only at a shell prompt.
  void _zoomEnd() {
    // A pinch reports every step; the size is stored once, after it settles.
    _fontSizeSave.schedule(_fontSize);
    if (widget.serialPort == null) {
      return;
    }
    _sttyTimer?.cancel();
    _sttyTimer = Timer(const Duration(milliseconds: 300), () {
      final size = TerminalSurfaceSize(_surface.cols, _surface.rows);
      if (_disposed ||
          size == _lastStty ||
          !shouldSendSttyAfterZoom(
            serial: true,
            recentOutput: _io.recentOutput,
          )) {
        return;
      }
      _lastStty = size;
      _io.sendInput(sttyCommand(size.rows, size.cols));
    });
  }

  void _startPing() {
    _pingTimer?.cancel();
    _pingTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (_connectionState == _TerminalConnectionState.connected) {
        _connection?.socket.add('2');
      }
    });
  }

  Future<void> _reconnect() async {
    if (_reconnectInFlight || _disposed) {
      return;
    }

    _reconnectInFlight = true;
    final l10n = context.l10n;
    _handshakeTimer?.cancel();
    _setConnectionState(
      _TerminalConnectionState.connecting,
      l10n.terminalReconnecting,
    );
    _pingTimer?.cancel();
    try {
      // Close the old session first. Every step is bounded and failures are
      // ignored, so a dead link can never leave the button locked.
      final subscription = _socketSubscription;
      _socketSubscription = null;
      final connection = _connection;
      _connection = null;
      try {
        await subscription?.cancel().timeout(const Duration(seconds: 2));
      } on Object {
        // Ignore: the socket is being dropped anyway.
      }
      try {
        await connection?.close().timeout(const Duration(seconds: 5));
      } on Object {
        // Ignore: close() force-closes the client on its own.
      }
      if (_disposed) {
        return;
      }
      _lastStty = null;
      _io.resetSession();
      _io.writeLocal(terminalModeReset);
      _io.writeLocal('\r\n');
      await _connect();
    } on Object catch (error) {
      if (!_disposed) {
        _setConnectionState(
          _TerminalConnectionState.disconnected,
          localizedError(l10n, error),
        );
      }
    } finally {
      _reconnectInFlight = false;
    }
  }

  Future<void> _copySelection() async {
    final text = await _surface.copySelection();
    if (text == null || text.isEmpty) {
      return;
    }

    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) {
      return;
    }
    await _showNativeToast(context.l10n.terminalCopied);
  }

  Future<void> _showNativeToast(
    String message, {
    Duration delay = Duration.zero,
  }) async {
    if (defaultTargetPlatform != TargetPlatform.android) {
      return;
    }
    final requestId = ++_toastRequestId;
    if (delay > Duration.zero) {
      await Future<void>.delayed(delay);
      if (!mounted || requestId != _toastRequestId) {
        return;
      }
    }
    const channel = MethodChannel('pve_manager/toast');
    await channel.invokeMethod<void>('show', <String, String>{
      'message': message,
    });
  }

  /// Types a starter command without Enter, so the user can read or edit it.
  void _insertQuickCommand(String command) {
    if (!_isInputEnabled) {
      return;
    }
    _surface.paste(command);
    _surface.clearSelection();
    _focusKeyboard(clearSelection: false);
  }

  Future<void> _pasteClipboard() async {
    if (!_isInputEnabled) {
      return;
    }

    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (text == null || text.isEmpty) {
      return;
    }
    _surface.paste(text);
    _surface.clearSelection();
    _focusKeyboard(clearSelection: false);
    if (!mounted) {
      return;
    }
    // Android 13+ shows its own clipboard access overlay first. Delay the
    // requested native toast so it is not hidden behind that system overlay.
    await _showNativeToast(
      context.l10n.terminalPasted,
      delay: const Duration(seconds: 6),
    );
  }

  /// Extra-keys row: a special key (arrows, Esc, Tab, Home, ...). Uses the
  /// terminal's application cursor mode (DECCKM) and the armed Ctrl/Alt.
  void _sendSpecialKey(TerminalSpecialKey key) {
    if (!_isInputEnabled) {
      return;
    }
    _io.sendSpecialKey(key);
    _syncModifiers();
    _focusKeyboard(clearSelection: false);
  }

  /// Extra-keys row: a typed character such as `|` or `/`.
  void _sendShortcutText(String text) {
    if (!_isInputEnabled) {
      return;
    }
    _io.sendShortcutText(text);
    _syncModifiers();
    _focusKeyboard(clearSelection: false);
  }

  void _tapCtrl() {
    if (!_isInputEnabled) {
      return;
    }
    _ctrl.tap();
    _syncModifiers();
    _focusKeyboard(clearSelection: false);
  }

  void _tapAlt() {
    if (!_isInputEnabled) {
      return;
    }
    _alt.tap();
    _syncModifiers();
    _focusKeyboard(clearSelection: false);
  }

  void _syncModifiers() {
    if (_disposed) {
      return;
    }
    final next = (_ctrl.state, _alt.state);
    if (next != _modifiers.value) {
      _modifiers.value = next;
    }
  }

  void _focusKeyboard({bool clearSelection = true}) {
    if (!_isInputEnabled) {
      return;
    }

    if (clearSelection) {
      _surface.clearSelection();
    }
    _surface.requestKeyboard();
  }

  void _hideKeyboard() => _surface.hideKeyboard();

  void _toggleKeyboard() {
    if (!_isInputEnabled) {
      _hideKeyboard();
      return;
    }

    if (MediaQuery.viewInsetsOf(context).bottom > 0) {
      _hideKeyboard();
      return;
    }
    _focusKeyboard(clearSelection: false);
  }

  void _requestKeyboardAfterFrame({bool clearSelection = true}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_disposed && mounted && _isInputEnabled) {
        _focusKeyboard(clearSelection: clearSelection);
      }
    });
  }

  KeyEventResult _handleTerminalKeyEvent(FocusNode focusNode, KeyEvent event) {
    if (event is KeyUpEvent) {
      return KeyEventResult.ignored;
    }

    final keyboard = HardwareKeyboard.instance;
    final ctrlShift = keyboard.isControlPressed && keyboard.isShiftPressed;
    if (event.logicalKey == LogicalKeyboardKey.keyC && _hasSelection) {
      if (ctrlShift || keyboard.isMetaPressed) {
        unawaited(_copySelection());
        return KeyEventResult.handled;
      }
    }

    // Plain Ctrl+V stays ^V (literal next) for the shell; paste is
    // Ctrl+Shift+V or Meta+V.
    if (event.logicalKey == LogicalKeyboardKey.keyV &&
        (ctrlShift || keyboard.isMetaPressed)) {
      unawaited(_pasteClipboard());
      return KeyEventResult.handled;
    }

    // xterm maps Ctrl+a..z itself; add Ctrl with [ \ ] ^ _ and space, which
    // it does not, so those combinations reach the shell too.
    if (keyboard.isControlPressed &&
        !keyboard.isShiftPressed &&
        !keyboard.isAltPressed &&
        !keyboard.isMetaPressed) {
      final label = event.logicalKey.keyLabel;
      final isLetter =
          label.length == 1 && RegExp(r'^[A-Za-z]$').hasMatch(label);
      final char = event.character ?? (label.length == 1 ? label : null);
      if (!isLetter && char != null && char.runes.length == 1) {
        final byte = controlByte(char.runes.single);
        if (byte != null) {
          _io.sendInput(String.fromCharCode(byte));
          return KeyEventResult.handled;
        }
      }
    }

    return KeyEventResult.ignored;
  }

  void _setConnectionState(_TerminalConnectionState state, String? message) {
    if (!mounted || _disposed) {
      return;
    }
    _syncFocusAvailability(state);
    _status.value = _TerminalStatus(state, message);
  }

  bool get _hasSelection => _surface.hasSelection;
  bool get _isInputEnabled =>
      _connectionState == _TerminalConnectionState.connected && !_disposed;

  void _syncFocusAvailability(_TerminalConnectionState state) {
    _surface.inputEnabled = state == _TerminalConnectionState.connected;
  }

  /// Below this width the app bar keeps only Reconnect and one overflow menu:
  /// five 48 dp actions left a serial console's title about 32 dp.
  static const double _narrowAppBarWidth = 400;

  List<Widget> _wideActions() {
    return [
      ValueListenableBuilder<_TerminalStatus>(
        valueListenable: _status,
        builder: (context, _, _) => PopupMenuButton<String>(
          key: const Key('terminalQuickCommands'),
          tooltip: context.l10n.quickCommands,
          enabled: _isInputEnabled,
          icon: const Icon(Icons.bolt_rounded),
          onSelected: _insertQuickCommand,
          itemBuilder: (_) => [
            for (final command in kTerminalQuickCommands)
              PopupMenuItem<String>(
                value: command,
                child: MenuRow(
                  icon: Icons.chevron_right_rounded,
                  label: command,
                ),
              ),
          ],
        ),
      ),
      AnimatedBuilder(
        animation: _surface.selectionChanges,
        builder: (context, _) {
          return IconButton(
            tooltip: MaterialLocalizations.of(context).copyButtonLabel,
            onPressed: _hasSelection ? _copySelection : null,
            icon: const Icon(Icons.copy_rounded),
          );
        },
      ),
      IconButton(
        tooltip: MaterialLocalizations.of(context).pasteButtonLabel,
        onPressed: _pasteClipboard,
        icon: const Icon(Icons.content_paste_rounded),
      ),
      if (widget.serialPort != null)
        ValueListenableBuilder<_TerminalStatus>(
          valueListenable: _status,
          builder: (context, status, _) => IconButton(
            tooltip: context.l10n.fitSize,
            onPressed: status.state == _TerminalConnectionState.connected
                ? _fitSerialSize
                : null,
            icon: const Icon(Icons.fit_screen_rounded),
          ),
        ),
    ];
  }

  Widget _reconnectAction() {
    return ValueListenableBuilder<bool>(
      valueListenable: _reconnecting,
      builder: (context, inFlight, _) => IconButton(
        tooltip: context.l10n.reconnect,
        // Stays enabled while connecting so a stalled attempt can be
        // retried; only an in-flight reconnect locks it.
        onPressed: inFlight ? null : () => unawaited(_reconnect()),
        icon: const Icon(Icons.refresh_rounded),
      ),
    );
  }

  /// Copy, paste, fit and the quick commands in one menu.
  List<Widget> _narrowActions() {
    return [
      ValueListenableBuilder<_TerminalStatus>(
        valueListenable: _status,
        builder: (context, status, _) => AnimatedBuilder(
          animation: _surface.selectionChanges,
          builder: (context, _) {
            final l10n = context.l10n;
            final material = MaterialLocalizations.of(context);
            final connected =
                status.state == _TerminalConnectionState.connected;
            return PopupMenuButton<String>(
              key: const Key('terminalOverflow'),
              tooltip: l10n.terminalMoreActions,
              icon: const Icon(Icons.more_vert_rounded),
              onSelected: (value) {
                switch (value) {
                  case '_copy':
                    unawaited(_copySelection());
                  case '_paste':
                    unawaited(_pasteClipboard());
                  case '_fit':
                    _fitSerialSize();
                  default:
                    _insertQuickCommand(value);
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem<String>(
                  value: '_copy',
                  enabled: _hasSelection,
                  child: MenuRow(
                    icon: Icons.copy_rounded,
                    label: material.copyButtonLabel,
                  ),
                ),
                PopupMenuItem<String>(
                  value: '_paste',
                  child: MenuRow(
                    icon: Icons.content_paste_rounded,
                    label: material.pasteButtonLabel,
                  ),
                ),
                if (widget.serialPort != null)
                  PopupMenuItem<String>(
                    value: '_fit',
                    enabled: connected,
                    child: MenuRow(
                      icon: Icons.fit_screen_rounded,
                      label: l10n.fitSize,
                    ),
                  ),
                const PopupMenuDivider(),
                for (final command in kTerminalQuickCommands)
                  PopupMenuItem<String>(
                    value: command,
                    enabled: _isInputEnabled,
                    child: MenuRow(
                      icon: Icons.chevron_right_rounded,
                      label: command,
                    ),
                  ),
              ],
            );
          },
        ),
      ),
      _reconnectAction(),
    ];
  }

  /// xterm has no pinch zoom of its own; a surface that does opts out.
  Widget _withPinchZoom(Widget view) => _surface.handlesPinchZoom
      ? view
      : PinchZoomDetector(
          onStart: _zoomStart,
          onScale: _zoomUpdate,
          onEnd: _zoomEnd,
          child: view,
        );

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final backgroundColor = terminalScreenBackgroundColor(colorScheme);

    return Scaffold(
      backgroundColor: backgroundColor,
      // The terminal and the bar follow the keyboard themselves (see
      // SettledKeyboardInset): one resize, not one per animation frame.
      resizeToAvoidBottomInset: false,
      appBar: BAppBar(
        backgroundColor: backgroundColor,
        title: Text(widget.title),
        actions: MediaQuery.sizeOf(context).width < _narrowAppBarWidth
            ? _narrowActions()
            : [..._wideActions(), _reconnectAction()],
      ),
      body: SettledKeyboardInset(
        builder: (context, raw, settled) {
          final navPad = MediaQuery.viewPaddingOf(context).bottom;
          const barRows = 2 * terminalShortcutCellExtent;
          // The terminal is sized from the settled inset (one resize); the
          // bar follows the live inset so it rides the keyboard animation.
          return ValueListenableBuilder<_TerminalStatus>(
            valueListenable: _status,
            builder: (context, status, _) {
              final state = status.state;
              final connecting = state == _TerminalConnectionState.connecting;
              final inputEnabled =
                  state == _TerminalConnectionState.connected && !_disposed;
              final terminalBottom =
                  math.max(settled, navPad) +
                  (!connecting && _extraKeysMode.visibleFor(settled)
                      ? barRows
                      : 0);
              return Stack(
                children: [
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 0,
                    bottom: terminalBottom,
                    child: SafeArea(
                      bottom: false,
                      child: Stack(
                        children: [
                          IgnorePointer(
                            ignoring: connecting,
                            child: RepaintBoundary(
                              child: _settingsLoaded
                                  ? _withPinchZoom(
                                      _surface.buildView(
                                        context,
                                        autofocus: inputEnabled,
                                        onKeyEvent: _handleTerminalKeyEvent,
                                      ),
                                    )
                                  : const SizedBox.expand(),
                            ),
                          ),
                          if (connecting)
                            Positioned.fill(
                              child: _TerminalLoadingView(
                                label: context.l10n.terminalConnecting,
                              ),
                            )
                          else if (status.message != null)
                            Positioned(
                              left: 12,
                              right: 12,
                              top: 12,
                              child: _TerminalStatusBanner(
                                state: state,
                                message: status.message!,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (!connecting)
                    Positioned(
                      left: 0,
                      right: 0,
                      // On the keyboard while it is up, above the navigation
                      // bar otherwise (Termux adjustResize).
                      bottom: math.max(raw, navPad),
                      child: ExtraKeysBarGate(
                        mode: _extraKeysMode,
                        keyboardInset: raw,
                        child:
                            ValueListenableBuilder<(StickyState, StickyState)>(
                              valueListenable: _modifiers,
                              builder: (context, mods, _) {
                                return TerminalExtraKeysBar(
                                  ctrl: mods.$1,
                                  alt: mods.$2,
                                  onKey: _sendSpecialKey,
                                  onText: _sendShortcutText,
                                  onToggleCtrl: _tapCtrl,
                                  onToggleAlt: _tapAlt,
                                  onFocusKeyboard: _focusKeyboard,
                                  onToggleKeyboard: _toggleKeyboard,
                                );
                              },
                            ),
                      ),
                    ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

/// Connection state and the text shown with it, replaced as one value.
@immutable
class _TerminalStatus {
  const _TerminalStatus(this.state, this.message);

  final _TerminalConnectionState state;
  final String? message;

  @override
  bool operator ==(Object other) =>
      other is _TerminalStatus &&
      other.state == state &&
      other.message == message;

  @override
  int get hashCode => Object.hash(state, message);
}

enum _TerminalConnectionState { connecting, connected, disconnected }

class _TerminalLoadingView extends StatelessWidget {
  const _TerminalLoadingView({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return ColoredBox(
      color: terminalScreenBackgroundColor(colorScheme),
      child: Center(
        child: Semantics(
          label: label,
          liveRegion: true,
          child: SizedBox.square(
            dimension: 36,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              strokeCap: StrokeCap.round,
              color: colorScheme.primary,
            ),
          ),
        ),
      ),
    );
  }
}

class _TerminalStatusBanner extends StatelessWidget {
  const _TerminalStatusBanner({required this.state, required this.message});

  final _TerminalConnectionState state;
  final String message;

  @override
  Widget build(BuildContext context) {
    final b = context.b;
    final status = context.statusColors;
    final dot = switch (state) {
      _TerminalConnectionState.connecting => b.accent,
      _TerminalConnectionState.connected => status.ok,
      _TerminalConnectionState.disconnected => status.bad,
    };

    // Flat panel: surface fill, 1 px hairline, no shadow. The state is carried
    // by the message text as well as the dot.
    return Semantics(
      liveRegion: true,
      container: true,
      child: Material(
        color: Colors.transparent,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: b.surf,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: b.line),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 14, 10),
                child: Row(
                  children: [
                    BStatusDot(color: dot, glow: true),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        message,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: b.fg,
                          fontWeight: FontWeight.w600,
                          height: 1.2,
                        ),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              if (state == _TerminalConnectionState.connecting)
                const BProgress.indeterminate(height: 2),
            ],
          ),
        ),
      ),
    );
  }
}

/// The original two-row shortcut bar. Ctrl and Alt are sticky for the next
/// key, from this bar or the soft keyboard.
class TerminalExtraKeysBar extends StatelessWidget {
  const TerminalExtraKeysBar({
    super.key,
    required this.ctrl,
    required this.alt,
    required this.onKey,
    required this.onText,
    required this.onToggleCtrl,
    required this.onToggleAlt,
    required this.onFocusKeyboard,
    required this.onToggleKeyboard,
  });

  final StickyState ctrl;
  final StickyState alt;
  final ValueChanged<TerminalSpecialKey> onKey;
  final ValueChanged<String> onText;
  final VoidCallback onToggleCtrl;
  final VoidCallback onToggleAlt;
  final VoidCallback onFocusKeyboard;
  final VoidCallback onToggleKeyboard;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    final l10n = context.l10n;
    Widget key(String label, TerminalSpecialKey k, [String? spoken]) =>
        TerminalShortcutTile.button(
          key: Key('extraKey_$label'),
          label: label,
          semanticLabel: spoken,
          onPressed: () => onKey(k),
        );
    Widget text(String label, [String? spoken]) => TerminalShortcutTile.button(
      key: Key('extraKey_$label'),
      label: label,
      semanticLabel: spoken,
      onPressed: () => onText(label),
    );
    Widget sticky(String label, StickyState state, VoidCallback onTap) =>
        TerminalShortcutTile.button(
          key: Key('extraKey_$label'),
          label: label,
          active: state != StickyState.off,
          toggle: true,
          onPressed: onTap,
        );

    return DecoratedBox(
      decoration: BoxDecoration(
        color: terminalShortcutBarBackgroundColor(colorScheme),
        border: Border(top: BorderSide(color: context.b.line)),
      ),
      // No SafeArea: the screen already seats the bar above the navigation
      // bar (Positioned bottom = max(keyboard, nav inset)); padding again
      // here doubled the inset.
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _TerminalShortcutRow(
            children: [
              key('ESC', TerminalSpecialKey.escape),
              text('/', l10n.terminalKeySlash),
              text('|', l10n.terminalKeyPipe),
              key('HOME', TerminalSpecialKey.home, l10n.terminalKeyHome),
              key('↑', TerminalSpecialKey.arrowUp, l10n.terminalKeyUp),
              key('END', TerminalSpecialKey.end, l10n.terminalKeyEnd),
              key('PGUP', TerminalSpecialKey.pageUp, l10n.terminalKeyPageUp),
              TerminalShortcutTile.button(
                label: 'FN',
                semanticLabel: l10n.terminalKeyFocusKeyboard,
                onPressed: onFocusKeyboard,
              ),
            ],
          ),
          _TerminalShortcutRow(
            children: [
              key('TAB', TerminalSpecialKey.tab),
              sticky('CTRL', ctrl, onToggleCtrl),
              sticky('ALT', alt, onToggleAlt),
              key('←', TerminalSpecialKey.arrowLeft, l10n.terminalKeyLeft),
              key('↓', TerminalSpecialKey.arrowDown, l10n.terminalKeyDown),
              key('→', TerminalSpecialKey.arrowRight, l10n.terminalKeyRight),
              key(
                'PGDN',
                TerminalSpecialKey.pageDown,
                l10n.terminalKeyPageDown,
              ),
              TerminalShortcutTile.icon(
                icon: Icons.keyboard_alt_rounded,
                semanticLabel: l10n.terminalKeyToggleKeyboard,
                onPressed: onToggleKeyboard,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TerminalShortcutRow extends StatelessWidget {
  const _TerminalShortcutRow({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: terminalShortcutCellExtent,
      child: Row(
        children: [for (final child in children) Expanded(child: child)],
      ),
    );
  }
}
