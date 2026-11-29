import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:xterm/xterm.dart';

import 'package:pve_manager/core/l10n/l10n_extensions.dart';
import 'package:pve_manager/data/models/node_terminal_session.dart';
import 'package:pve_manager/data/models/pve_resource.dart';
import 'package:pve_manager/data/services/proxmox_client.dart';
import 'package:pve_manager/data/repositories/app_settings_repository.dart';
import 'package:pve_manager/core/settings/terminal_font.dart';
import 'package:pve_manager/core/terminal/pinch_zoom.dart';
import 'package:pve_manager/core/terminal/terminal_keys.dart';
import 'package:pve_manager/data/services/terminal_prompt.dart';
import 'package:pve_manager/view/terminal_visuals.dart';
import 'package:pve_manager/core/ui/glass_chrome.dart';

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
  late Terminal _terminal;
  late final GlobalKey<TerminalViewState> _terminalViewKey;
  late final TerminalController _controller;
  late final FocusNode _focusNode;
  late final StreamController<List<int>> _outputBytesController;
  late final StreamSubscription<String> _outputTextSubscription;

  ProxmoxTerminalConnection? _connection;
  StreamSubscription<dynamic>? _socketSubscription;
  Timer? _pingTimer;
  _TerminalConnectionState _connectionState =
      _TerminalConnectionState.connecting;
  String? _statusMessage;
  bool _disposed = false;
  bool _reconnectInFlight = false;
  final StickyModifier _ctrl = StickyModifier();
  final StickyModifier _alt = StickyModifier();
  int _toastRequestId = 0;
  TerminalThemeChoice _themeChoice = TerminalThemeChoice.terminalBlack;
  bool _ubuntuPrompt = true;
  bool _brightBold = true;
  UbuntuPromptInjector? _promptInjector;
  Timer? _promptCapTimer;
  TerminalFont _font = TerminalFont.defaultFont;
  double _fontSize = terminalFontSizeDefault;
  double _zoomStartSize = terminalFontSizeDefault;
  String _recentOutput = '';
  final StringBuffer _pendingOutput = StringBuffer();
  Timer? _outputFlushTimer;
  final PromptSetupSuppressor _suppressor = PromptSetupSuppressor();
  Timer? _suppressTimer;
  final StringBuffer _pendingInput = StringBuffer();
  bool _inputFlushScheduled = false;

  @override
  void initState() {
    super.initState();
    _terminalViewKey = GlobalKey<TerminalViewState>();
    _controller = TerminalController(
      pointerInputs: const PointerInputs({
        PointerInput.tap,
        PointerInput.scroll,
        PointerInput.drag,
        PointerInput.move,
      }),
    );
    _focusNode = FocusNode(skipTraversal: true, canRequestFocus: false);
    _terminal = _createTerminal(terminalScrollbackDefault);
    _outputBytesController = StreamController<List<int>>();
    _outputTextSubscription = _outputBytesController.stream
        .transform(const Utf8Decoder(allowMalformed: true))
        .listen(_writeOutput);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_disposed) {
        unawaited(_connect());
      }
    });
  }

  Terminal _createTerminal(int maxLines) => Terminal(
    maxLines: maxLines,
    platform: _terminalPlatform(),
    onOutput: _onTerminalOutput,
    onResize: _sendResize,
  );

  @override
  void dispose() {
    _disposed = true;
    _outputFlushTimer?.cancel();
    _suppressTimer?.cancel();
    _inputFlushScheduled = false;
    _hideKeyboard();
    _focusNode
      ..canRequestFocus = false
      ..unfocus();
    _pingTimer?.cancel();
    _promptCapTimer?.cancel();
    unawaited(_socketSubscription?.cancel());
    unawaited(_connection?.close());
    unawaited(_outputTextSubscription.cancel());
    _outputBytesController.close();
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _loadTerminalSettings() async {
    try {
      final settings = AppSettingsRepository.instance;
      final choice = await settings.getTerminalTheme();
      final prompt = await settings.getUbuntuPrompt();
      final brightBold = await settings.getBrightBold();
      final font = await settings.getTerminalFont();
      final fontSize = await settings.getTerminalFontSize();
      final scrollback = await settings.getTerminalScrollback();
      if (mounted) {
        setState(() {
          _themeChoice = choice;
          _ubuntuPrompt = prompt;
          _brightBold = brightBold;
          _font = font;
          _fontSize = fontSize;
          // Nothing has been written yet (still connecting), so the buffer
          // can be rebuilt with the chosen scrollback.
          if (scrollback != _terminal.maxLines) {
            _terminal = _createTerminal(scrollback);
          }
        });
      }
    } on Object {
      // Keep the defaults.
    }
  }

  /// Starts watching the output for the first shell prompt. The Ubuntu-style
  /// prompt is then typed once, for this session only; nothing changes on the
  /// server. Node and LXC shells give up after 20 s without a prompt, serial
  /// consoles keep waiting (the login can take longer).
  void _startPromptWatch() {
    _promptCapTimer?.cancel();
    final injector = UbuntuPromptInjector(
      enabled: _ubuntuPrompt,
      serial: widget.serialPort != null,
    );
    _promptInjector = injector;
    if (widget.serialPort == null) {
      _promptCapTimer = Timer(const Duration(seconds: 20), injector.cancel);
    }
  }

  /// All session output goes through here: draw it, and look for the prompt.
  void _writeOutput(String data) {
    _pendingOutput.write(data);
    if (_pendingOutput.length > 65536) {
      _flushOutput();
      return;
    }
    _outputFlushTimer ??= Timer(const Duration(milliseconds: 16), _flushOutput);
  }

  /// Hands everything received since the last frame to xterm in one write.
  void _flushOutput() {
    _outputFlushTimer?.cancel();
    _outputFlushTimer = null;
    if (_disposed || _pendingOutput.isEmpty) {
      _pendingOutput.clear();
      return;
    }
    final data = _pendingOutput.toString();
    _pendingOutput.clear();
    if (_suppressor.active) {
      final out = _suppressor.feed(data);
      if (out != null) {
        _suppressTimer?.cancel();
        _render(out);
      }
      return;
    }
    _render(data);
    final injector = _promptInjector;
    if (injector == null || injector.done) {
      return;
    }
    final input = injector.onOutput(
      data,
      rows: _terminal.viewHeight,
      cols: _terminal.viewWidth,
    );
    if (input != null) {
      _promptCapTimer?.cancel();
      // Erase the old plain prompt locally, hide the echo of the setup line
      // and show only the new prompt. Nothing is cleared on screen.
      _terminal.write('\r\x1b[2K');
      _suppressor.begin();
      _suppressTimer?.cancel();
      _suppressTimer = Timer(const Duration(seconds: 2), () {
        if (_suppressor.active && !_disposed) {
          _render(_suppressor.flush());
        }
      });
      _sendInput(input);
    }
  }

  void _render(String text) {
    if (text.isEmpty) {
      return;
    }
    _terminal.write(text);
    _recentOutput += text;
    if (_recentOutput.length > 1024) {
      _recentOutput = _recentOutput.substring(_recentOutput.length - 1024);
    }
  }

  Future<void> _connect() async {
    final l10n = context.l10n;
    _setConnectionState(
      _TerminalConnectionState.connecting,
      l10n.terminalConnecting,
    );
    await _loadTerminalSettings();
    if (_disposed) {
      return;
    }
    try {
      final apiPath = _terminalApiPath();
      final session = await _createSession();
      final connection = await widget.client.connectTerminalWebSocket(
        apiPath: apiPath,
        session: session,
      );

      if (_disposed) {
        await connection.close();
        return;
      }

      _connection = connection;
      _socketSubscription = connection.socket.listen(
        _handleSocketMessage,
        onDone: () {
          if (!_disposed) {
            _setConnectionState(
              _TerminalConnectionState.disconnected,
              l10n.terminalDisconnected,
            );
          }
        },
        onError: (Object error) {
          if (!_disposed) {
            _setConnectionState(
              _TerminalConnectionState.disconnected,
              localizedError(l10n, error),
            );
          }
        },
      );

      connection.socket.add('${session.user}:${session.ticket}\n');
      _startPing();
    } on Object catch (error) {
      if (!_disposed) {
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
      _sendCurrentSize();
      _wakeSerialConsole();
      _startPromptWatch();
      _requestKeyboardAfterFrame(clearSelection: false);
      final remaining = data.substring(2);
      if (remaining.isNotEmpty) {
        _writeOutput(remaining);
      }
      return;
    }

    if (_connectionState == _TerminalConnectionState.connected) {
      _writeOutput(data);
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
      _sendCurrentSize();
      _wakeSerialConsole();
      _startPromptWatch();
      _requestKeyboardAfterFrame(clearSelection: false);
      if (bytes.length > 2) {
        _outputBytesController.add(bytes.sublist(2));
      }
      return;
    }

    if (_connectionState == _TerminalConnectionState.connected) {
      _outputBytesController.add(bytes);
    }
  }

  /// Output of the xterm engine: hardware-key sequences and soft-keyboard
  /// text. A single typed character picks up the Ctrl/Alt of the extra-keys
  /// row here, which is what makes "Ctrl, then c" work from the soft keyboard.
  void _onTerminalOutput(String data) {
    if (data.runes.length == 1 && (_ctrl.active || _alt.active)) {
      final ctrl = _ctrl.consume();
      final alt = _alt.consume();
      if (mounted) {
        setState(() {});
      }
      _sendInput(applyModifiersToText(data, ctrl: ctrl, alt: alt));
      return;
    }
    _sendInput(data);
  }

  void _sendInput(String data) {
    if (_connectionState != _TerminalConnectionState.connected) {
      return;
    }

    // Several writes in the same event-loop turn (paste, key plus modifier)
    // become one websocket frame.
    _pendingInput.write(data);
    if (_pendingInput.length > 4096) {
      _flushInput();
      return;
    }
    if (!_inputFlushScheduled) {
      _inputFlushScheduled = true;
      scheduleMicrotask(_flushInput);
    }
  }

  void _flushInput() {
    _inputFlushScheduled = false;
    if (_pendingInput.isEmpty) {
      return;
    }
    final data = _pendingInput.toString();
    _pendingInput.clear();
    if (_connectionState != _TerminalConnectionState.connected || _disposed) {
      return;
    }
    _connection?.socket.add(terminalInputFrame(data));
  }

  void _sendResize(int columns, int rows, int pixelWidth, int pixelHeight) {
    if (_connectionState != _TerminalConnectionState.connected) {
      return;
    }
    _flushInput();
    _connection?.socket.add('1:$columns:$rows:');
  }

  /// A serial getty only prints its login prompt after receiving input.
  void _wakeSerialConsole() {
    if (widget.serialPort != null) {
      _sendInput('\r');
    }
  }

  /// Serial consoles get no resize events, so set the size with stty.
  void _fitSerialSize() {
    _sendInput(
      'stty rows ${_terminal.viewHeight} cols ${_terminal.viewWidth}\r',
    );
  }

  void _zoomStart() => _zoomStartSize = _fontSize;

  void _zoomUpdate(double scale) {
    final next = zoomedTerminalFontSize(_zoomStartSize, scale);
    if (next != _fontSize) {
      setState(() => _fontSize = next);
    }
  }

  /// Persists the new size. The view resizes itself and the resize frame is
  /// sent by [_sendResize]. A serial console has no resize frames, so its
  /// tty size is refreshed with stty, but only at a shell prompt.
  void _zoomEnd() {
    unawaited(
      AppSettingsRepository.instance
          .setTerminalFontSize(_fontSize)
          .catchError((Object _) {}),
    );
    if (widget.serialPort == null) {
      return;
    }
    Timer(const Duration(milliseconds: 300), () {
      if (_disposed ||
          !shouldSendSttyAfterZoom(serial: true, recentOutput: _recentOutput)) {
        return;
      }
      _sendInput(sttyCommand(_terminal.viewHeight, _terminal.viewWidth));
    });
  }

  void _sendCurrentSize() {
    _sendResize(_terminal.viewWidth, _terminal.viewHeight, 0, 0);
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
    _setConnectionState(
      _TerminalConnectionState.connecting,
      context.l10n.terminalReconnecting,
    );
    _pingTimer?.cancel();
    try {
      await _socketSubscription?.cancel();
      _socketSubscription = null;
      final connection = _connection;
      _connection = null;
      if (connection != null) {
        await connection.close();
      }
      _terminal.write('\r\n');
      await _connect();
    } finally {
      _reconnectInFlight = false;
      if (mounted) {
        setState(() {});
      }
    }
  }

  Future<void> _copySelection() async {
    final selection = _controller.selection;
    if (selection == null) {
      return;
    }

    final text = _terminal.buffer.getText(selection);
    if (text.isEmpty) {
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

  Future<void> _pasteClipboard() async {
    if (!_isInputEnabled) {
      return;
    }

    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (text == null || text.isEmpty) {
      return;
    }
    _terminal.paste(text);
    _controller.clearSelection();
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
    final ctrl = _ctrl.consume();
    final alt = _alt.consume();
    setState(() {});
    _sendInput(
      specialKeySequence(
        key,
        ctrl: ctrl,
        alt: alt,
        applicationCursor: _terminal.cursorKeysMode,
      ),
    );
    _focusKeyboard(clearSelection: false);
  }

  /// Extra-keys row: a typed character such as `|` or `/`.
  void _sendShortcutText(String text) {
    if (!_isInputEnabled) {
      return;
    }
    final ctrl = _ctrl.consume();
    final alt = _alt.consume();
    setState(() {});
    _sendInput(applyModifiersToText(text, ctrl: ctrl, alt: alt));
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
      _controller.clearSelection();
    }
    _terminalViewKey.currentState?.requestKeyboard();
  }

  void _hideKeyboard() {
    _terminalViewKey.currentState?.closeKeyboard();
    SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
  }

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
          _sendInput(String.fromCharCode(byte));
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

  bool get _hasSelection => _controller.selection != null;
  bool get _isInputEnabled =>
      _connectionState == _TerminalConnectionState.connected && !_disposed;

  void _syncFocusAvailability(_TerminalConnectionState state) {
    final canRequestFocus = state == _TerminalConnectionState.connected;
    _focusNode.canRequestFocus = canRequestFocus;
    if (!canRequestFocus) {
      _focusNode.unfocus();
      _hideKeyboard();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final backgroundColor = terminalScreenBackgroundColor(colorScheme);

    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: GlassAppBar(
        backgroundColor: backgroundColor,
        title: Text(widget.title),
        actions: [
          AnimatedBuilder(
            animation: _controller,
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
            onPressed:
                _connectionState == _TerminalConnectionState.connecting ||
                    _reconnectInFlight
                ? null
                : () => unawaited(_reconnect()),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Stack(
                children: [
                  IgnorePointer(
                    ignoring:
                        _connectionState == _TerminalConnectionState.connecting,
                    child: RepaintBoundary(
                      child: PinchZoomDetector(
                        onStart: _zoomStart,
                        onScale: _zoomUpdate,
                        onEnd: _zoomEnd,
                        child: TerminalView(
                          _terminal,
                          key: _terminalViewKey,
                          controller: _controller,
                          focusNode: _focusNode,
                          autofocus: _isInputEnabled,
                          theme: buildTerminalThemeFor(
                            _themeChoice,
                            colorScheme,
                          ),
                          boldAsBright: _brightBold,
                          textScaler: TextScaler.noScaling,
                          textStyle: TerminalStyle(
                            fontSize: _fontSize,
                            height: 1.18,
                            fontFamily: _font.family,
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          keyboardType: TextInputType.visiblePassword,
                          cursorType: TerminalCursorType.block,
                          alwaysShowCursor: true,
                          deleteDetection: true,
                          onKeyEvent: _handleTerminalKeyEvent,
                        ),
                      ),
                    ),
                  ),
                  if (_connectionState == _TerminalConnectionState.connecting)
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
            if (_connectionState != _TerminalConnectionState.connecting)
              AnimatedBuilder(
                animation: _controller,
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
          ],
        ),
      ),
    );
  }

  static TerminalTargetPlatform _terminalPlatform() {
    return TerminalTargetPlatform.android;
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
