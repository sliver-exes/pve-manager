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
import 'package:pve_manager/core/ui/glass_chrome.dart';
import 'package:pve_manager/core/widgets/menu_row.dart';
import 'package:pve_manager/data/models/node_terminal_session.dart';
import 'package:pve_manager/data/models/pve_resource.dart';
import 'package:pve_manager/data/repositories/app_settings_repository.dart';
import 'package:pve_manager/data/services/proxmox_client.dart';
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
  _TerminalConnectionState _connectionState =
      _TerminalConnectionState.connecting;
  String? _statusMessage;
  bool _disposed = false;
  bool _reconnectInFlight = false;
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
      if (mounted && size != _fontSize) {
        setState(() => _fontSize = size);
      }
      _zoomEnd();
    });
    _io = TerminalIo(
      surface: _surface,
      serial: widget.serialPort != null,
      resizeDebounce: const Duration(milliseconds: 120),
      isConnected: () => _connectionState == _TerminalConnectionState.connected,
      sendFrame: (frame) => _connection?.socket.add(frame),
      onModifiersChanged: () {
        if (mounted) {
          setState(() {});
        }
      },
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
      setState(() => _fontSize = next);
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
      if (mounted) {
        setState(() {});
      }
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
    setState(() {});
    _focusKeyboard(clearSelection: false);
  }

  /// Extra-keys row: a typed character such as `|` or `/`.
  void _sendShortcutText(String text) {
    if (!_isInputEnabled) {
      return;
    }
    _io.sendShortcutText(text);
    setState(() {});
    _focusKeyboard(clearSelection: false);
  }

  void _tapCtrl() {
    if (!_isInputEnabled) {
      return;
    }
    setState(_ctrl.tap);
    _focusKeyboard(clearSelection: false);
  }

  void _tapAlt() {
    if (!_isInputEnabled) {
      return;
    }
    setState(_alt.tap);
    _focusKeyboard(clearSelection: false);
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
    if (!mounted) {
      return;
    }
    _syncFocusAvailability(state);
    setState(() {
      _connectionState = state;
      _statusMessage = message;
    });
  }

  bool get _hasSelection => _surface.hasSelection;
  bool get _isInputEnabled =>
      _connectionState == _TerminalConnectionState.connected && !_disposed;

  void _syncFocusAvailability(_TerminalConnectionState state) {
    _surface.inputEnabled = state == _TerminalConnectionState.connected;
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
      appBar: GlassAppBar(
        backgroundColor: backgroundColor,
        title: Text(widget.title),
        actions: [
          PopupMenuButton<String>(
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
            IconButton(
              tooltip: context.l10n.fitSize,
              onPressed: _connectionState == _TerminalConnectionState.connected
                  ? _fitSerialSize
                  : null,
              icon: const Icon(Icons.fit_screen_rounded),
            ),
          IconButton(
            tooltip: context.l10n.reconnect,
            // Stays enabled while connecting so a stalled attempt can be
            // retried; only an in-flight reconnect locks it.
            onPressed: _reconnectInFlight
                ? null
                : () => unawaited(_reconnect()),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SettledKeyboardInset(
        builder: (context, raw, settled) {
          final navPad = MediaQuery.viewPaddingOf(context).bottom;
          const barRows = 2 * terminalShortcutCellExtent;
          // The terminal is sized from the settled inset (one resize); the
          // bar follows the live inset so it rides the keyboard animation.
          final terminalBottom =
              math.max(settled, navPad) +
              (_connectionState != _TerminalConnectionState.connecting &&
                      _extraKeysMode.visibleFor(settled)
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
                        ignoring:
                            _connectionState ==
                            _TerminalConnectionState.connecting,
                        child: RepaintBoundary(
                          child: _settingsLoaded
                              ? _withPinchZoom(
                                  _surface.buildView(
                                    context,
                                    autofocus: _isInputEnabled,
                                    onKeyEvent: _handleTerminalKeyEvent,
                                  ),
                                )
                              : const SizedBox.expand(),
                        ),
                      ),
                      if (_connectionState ==
                          _TerminalConnectionState.connecting)
                        Positioned.fill(
                          child: _TerminalLoadingView(
                            label: context.l10n.terminalConnecting,
                          ),
                        )
                      else if (_statusMessage != null)
                        Positioned(
                          left: 12,
                          right: 12,
                          top: 12,
                          child: _TerminalStatusBanner(
                            state: _connectionState,
                            message: _statusMessage!,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (_connectionState != _TerminalConnectionState.connecting)
                Positioned(
                  left: 0,
                  right: 0,
                  // On the keyboard while it is up, above the navigation bar
                  // otherwise (Termux adjustResize).
                  bottom: math.max(raw, navPad),
                  child: ExtraKeysBarGate(
                    mode: _extraKeysMode,
                    keyboardInset: raw,
                    child: AnimatedBuilder(
                      animation: _surface.selectionChanges,
                      builder: (context, _) {
                        return TerminalExtraKeysBar(
                          ctrl: _ctrl.state,
                          alt: _alt.state,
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
      ),
    );
  }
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
          child: SizedBox.square(
            dimension: 48,
            child: CircularProgressIndicator(
              strokeWidth: 4,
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
    final colorScheme = Theme.of(context).colorScheme;
    final accent = switch (state) {
      _TerminalConnectionState.connecting => colorScheme.tertiary,
      _TerminalConnectionState.connected => colorScheme.primary,
      _TerminalConnectionState.disconnected => colorScheme.error,
    };
    final foreground = switch (state) {
      _TerminalConnectionState.connecting => colorScheme.onTertiaryContainer,
      _TerminalConnectionState.connected => colorScheme.onPrimaryContainer,
      _TerminalConnectionState.disconnected => colorScheme.onErrorContainer,
    };
    final container = switch (state) {
      _TerminalConnectionState.connecting => colorScheme.tertiaryContainer,
      _TerminalConnectionState.connected => colorScheme.primaryContainer,
      _TerminalConnectionState.disconnected => colorScheme.errorContainer,
    };
    final background = Color.alphaBlend(
      container.withValues(alpha: 0.72),
      colorScheme.surfaceContainerHighest,
    );

    return Material(
      color: Colors.transparent,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: accent.withValues(alpha: 0.16)),
          boxShadow: [
            BoxShadow(
              color: colorScheme.shadow.withValues(alpha: 0.08),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 14, 10),
              child: Row(
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.14),
                      shape: BoxShape.circle,
                    ),
                    child: SizedBox.square(
                      dimension: 32,
                      child: Center(
                        child: state == _TerminalConnectionState.connecting
                            ? SizedBox.square(
                                dimension: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.4,
                                  strokeCap: StrokeCap.round,
                                  color: accent,
                                ),
                              )
                            : Icon(
                                state == _TerminalConnectionState.connected
                                    ? Icons.check_rounded
                                    : Icons.priority_high_rounded,
                                size: 19,
                                color: accent,
                              ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      message,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: foreground,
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
              LinearProgressIndicator(
                minHeight: 3,
                color: accent,
                backgroundColor: accent.withValues(alpha: 0.12),
                borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(20),
                ),
              ),
          ],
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

    Widget key(String label, TerminalSpecialKey k) =>
        TerminalShortcutTile.button(
          key: Key('extraKey_$label'),
          label: label,
          onPressed: () => onKey(k),
        );
    Widget text(String label) => TerminalShortcutTile.button(
      key: Key('extraKey_$label'),
      label: label,
      onPressed: () => onText(label),
    );
    Widget sticky(String label, StickyState state, VoidCallback onTap) =>
        TerminalShortcutTile.button(
          key: Key('extraKey_$label'),
          label: label,
          active: state != StickyState.off,
          onPressed: onTap,
        );

    return ColoredBox(
      color: terminalShortcutBarBackgroundColor(colorScheme),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _TerminalShortcutRow(
              children: [
                key('ESC', TerminalSpecialKey.escape),
                text('/'),
                text('|'),
                key('HOME', TerminalSpecialKey.home),
                key('↑', TerminalSpecialKey.arrowUp),
                key('END', TerminalSpecialKey.end),
                key('PGUP', TerminalSpecialKey.pageUp),
                TerminalShortcutTile.button(
                  label: 'FN',
                  onPressed: onFocusKeyboard,
                ),
              ],
            ),
            _TerminalShortcutRow(
              children: [
                key('TAB', TerminalSpecialKey.tab),
                sticky('CTRL', ctrl, onToggleCtrl),
                sticky('ALT', alt, onToggleAlt),
                key('←', TerminalSpecialKey.arrowLeft),
                key('↓', TerminalSpecialKey.arrowDown),
                key('→', TerminalSpecialKey.arrowRight),
                key('PGDN', TerminalSpecialKey.pageDown),
                TerminalShortcutTile.icon(
                  icon: Icons.keyboard_alt_rounded,
                  onPressed: onToggleKeyboard,
                ),
              ],
            ),
          ],
        ),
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
