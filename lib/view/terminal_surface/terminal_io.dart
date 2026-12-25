import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:pve_manager/core/terminal/terminal_keys.dart';
import 'package:pve_manager/data/services/terminal_prompt.dart';
import 'package:pve_manager/view/terminal_surface/terminal_surface.dart';

/// Leaves alt screen, mouse tracking, application cursor and bracketed paste,
/// shows the cursor and resets colours. Written before a reconnect so a dead
/// session's modes do not carry over to the new shell.
const terminalModeReset =
    '\x1b[?1049l\x1b[?1000l\x1b[?1002l\x1b[?1003l\x1b[?1006l'
    '\x1b[?1l\x1b[?2004l\x1b[?25h\x1b[0m';

/// The data path between a termproxy websocket and a [TerminalSurface], with
/// no widgets and no socket of its own (so it can be tested with a fake
/// surface):
///
///   remote output -> [addOutputBytes]/[writeOutput] -> frame coalescing ->
///     one UTF-8 decode (for the prompt logic only) ->
///     [PromptSetupSuppressor] / [UbuntuPromptInjector] -> `surface.writeOutput`
///     (a [TerminalBytesSink] surface gets the raw bytes as well, so it does
///     not encode the text again)
///   `surface.input` -> sticky Ctrl/Alt -> batching -> [sendFrame]
///
/// [sendFrame] gets ready-to-send websocket frames (`0:<len>:<data>` input and
/// `1:<cols>:<rows>:` resize).
class TerminalIo {
  TerminalIo({
    required this.surface,
    required this.sendFrame,
    required this.isConnected,
    this.serial = false,
    this.onModifiersChanged,
    this.resizeDebounce = Duration.zero,
    this.outputFlushDelay = const Duration(milliseconds: 8),
    this.suppressTimeout = const Duration(milliseconds: 2500),
    this.promptCap = const Duration(seconds: 20),
    StickyModifier? ctrl,
    StickyModifier? alt,
  }) : ctrl = ctrl ?? StickyModifier(),
       alt = alt ?? StickyModifier() {
    _inputSub = surface.input.listen(_onSurfaceInput);
    _resizeSub = surface.resizes.listen(_onSurfaceResize);
  }

  final TerminalSurface surface;
  final void Function(String frame) sendFrame;
  final bool Function() isConnected;
  final bool serial;

  /// Called after Ctrl/Alt were consumed by a key (the bar redraws).
  final void Function()? onModifiersChanged;

  /// Trailing debounce of resize frames: a burst of grid changes (keyboard
  /// animation, pinch zoom) sends one frame with the final size.
  final Duration resizeDebounce;

  /// Output that arrives within this time (or up to [outputFlushBytes]) is
  /// handed to the surface in one write.
  final Duration outputFlushDelay;

  /// Size at which pending output is written at once, without waiting for the
  /// timer.
  static const int outputFlushBytes = 64 * 1024;
  final Duration suppressTimeout;
  final Duration promptCap;

  final StickyModifier ctrl;
  final StickyModifier alt;

  late final StreamSubscription<String> _inputSub;
  late final StreamSubscription<TerminalSurfaceSize> _resizeSub;

  bool _disposed = false;
  // True while a special key's bytes pass through [_onSurfaceInput]: the
  // modifiers were already applied to them.
  bool _inSpecialKey = false;

  UbuntuPromptInjector? _promptInjector;
  Timer? _promptCapTimer;
  final PromptSetupSuppressor suppressor = PromptSetupSuppressor();
  Timer? _suppressTimer;

  String _recentOutput = '';

  /// Last ~1 KiB drawn (used to tell if a shell prompt is showing).
  String get recentOutput => _recentOutput;

  final BytesBuilder _pendingOutput = BytesBuilder();
  // The start of a multi-byte character cut off at the end of a frame, held
  // back until the rest arrives (so text and bytes always break between
  // characters).
  Uint8List _carry = Uint8List(0);
  Timer? _outputFlushTimer;
  final StringBuffer _pendingInput = StringBuffer();
  bool _inputFlushScheduled = false;

  Timer? _resizeTimer;

  void _onSurfaceResize(TerminalSurfaceSize size) {
    if (resizeDebounce == Duration.zero) {
      sendResize(size.cols, size.rows);
      return;
    }
    _resizeTimer?.cancel();
    _resizeTimer = Timer(resizeDebounce, () {
      if (!_disposed) {
        sendResize(surface.cols, surface.rows);
      }
    });
  }

  void dispose() {
    _disposed = true;
    _resizeTimer?.cancel();
    _outputFlushTimer?.cancel();
    _suppressTimer?.cancel();
    _promptCapTimer?.cancel();
    _inputFlushScheduled = false;
    unawaited(_inputSub.cancel());
    unawaited(_resizeSub.cancel());
    _pendingOutput.clear();
  }

  // ---- output ----

  /// Raw websocket bytes (UTF-8, possibly split mid-character).
  void addOutputBytes(List<int> bytes) {
    if (_disposed || bytes.isEmpty) {
      return;
    }
    _pendingOutput.add(bytes);
    if (_pendingOutput.length >= outputFlushBytes) {
      _flushOutput();
      return;
    }
    _outputFlushTimer ??= Timer(outputFlushDelay, _flushOutput);
  }

  /// Starts watching the output for the first shell prompt. The Ubuntu-style
  /// prompt is then typed once, for this session only; nothing changes on the
  /// server. Node and LXC shells give up after [promptCap] without a prompt,
  /// serial consoles keep waiting (the login can take longer).
  void startPromptWatch({required bool enabled}) {
    _promptCapTimer?.cancel();
    final injector = UbuntuPromptInjector(enabled: enabled, serial: serial);
    _promptInjector = injector;
    if (!serial) {
      _promptCapTimer = Timer(promptCap, injector.cancel);
    }
  }

  /// All session output goes through here: draw it, and look for the prompt.
  void writeOutput(String data) => addOutputBytes(utf8.encode(data));

  /// Hands everything received since the last frame to the surface in one write.
  void _flushOutput() {
    _outputFlushTimer?.cancel();
    _outputFlushTimer = null;
    if (_disposed || _pendingOutput.isEmpty) {
      _pendingOutput.clear();
      return;
    }
    var bytes = _pendingOutput.takeBytes();
    if (_carry.isNotEmpty) {
      bytes =
          (BytesBuilder(copy: false)
                ..add(_carry)
                ..add(bytes))
              .takeBytes();
    }
    final cut = incompleteUtf8Tail(bytes);
    _carry = cut == 0
        ? Uint8List(0)
        : Uint8List.fromList(bytes.sublist(bytes.length - cut));
    if (cut > 0) {
      bytes = Uint8List.sublistView(bytes, 0, bytes.length - cut);
    }
    if (bytes.isEmpty) {
      return;
    }
    // The one decode: the text is only for the prompt logic and the recent
    // output; a bytes surface draws from the bytes.
    final data = utf8.decode(bytes, allowMalformed: true);
    if (suppressor.active) {
      final out = suppressor.feed(data);
      if (out != null) {
        _suppressTimer?.cancel();
        _render(out, bytes: out == data ? bytes : null);
      }
      return;
    }
    _render(data, bytes: bytes);
    final injector = _promptInjector;
    if (injector == null) {
      return;
    }
    final input = injector.onOutput(
      data,
      rows: surface.rows,
      cols: surface.cols,
    );
    if (input != null) {
      _promptCapTimer?.cancel();
      // Erase the old plain prompt locally, hide the echo of the setup line
      // and show only the new prompt. Nothing is cleared on screen.
      surface.writeOutput('\r\x1b[2K');
      suppressor.begin();
      _suppressTimer?.cancel();
      _suppressTimer = Timer(suppressTimeout, () {
        if (suppressor.active && !_disposed) {
          _render(suppressor.flush());
        }
      });
      sendInput(input);
    }
  }

  void _render(String text, {Uint8List? bytes}) {
    if (text.isEmpty) {
      return;
    }
    final Object sink = surface;
    if (bytes != null && sink is TerminalBytesSink) {
      sink.writeOutputBytes(bytes, text);
    } else {
      surface.writeOutput(text);
    }
    _recentOutput += text.length > 1024
        ? text.substring(text.length - 1024)
        : text;
    if (_recentOutput.length > 1024) {
      _recentOutput = _recentOutput.substring(_recentOutput.length - 1024);
    }
  }

  /// Forgets everything of the previous session, before a reconnect: bytes
  /// still waiting for a frame, a cut-off multi-byte character, the prompt
  /// setup suppressor and its timers. Without it a dead socket's tail is
  /// glued to the new shell's first output.
  void resetSession() {
    _outputFlushTimer?.cancel();
    _outputFlushTimer = null;
    _suppressTimer?.cancel();
    _suppressTimer = null;
    _promptCapTimer?.cancel();
    _promptCapTimer = null;
    _promptInjector = null;
    _pendingOutput.clear();
    _carry = Uint8List(0);
    suppressor.flush();
    _recentOutput = '';
    _pendingInput.clear();
    _inputFlushScheduled = false;
  }

  /// Local text for the display only (for example a line break on reconnect).
  void writeLocal(String text) => surface.writeOutput(text);

  // ---- input ----

  /// Output of the surface: hardware-key sequences and soft-keyboard text. A
  /// single typed character picks up the Ctrl/Alt of the extra-keys row here,
  /// which is what makes "Ctrl, then c" work from the soft keyboard.
  void _onSurfaceInput(String data) {
    if (!_inSpecialKey &&
        data.runes.length == 1 &&
        (ctrl.active || alt.active)) {
      final c = ctrl.consume();
      final a = alt.consume();
      onModifiersChanged?.call();
      sendInput(applyModifiersToText(data, ctrl: c, alt: a));
      return;
    }
    sendInput(data);
  }

  void sendInput(String data) {
    if (!isConnected()) {
      return;
    }
    // Several writes in the same event-loop turn (paste, key plus modifier)
    // become one websocket frame.
    _pendingInput.write(data);
    if (_pendingInput.length > 4096) {
      flushInput();
      return;
    }
    if (!_inputFlushScheduled) {
      _inputFlushScheduled = true;
      scheduleMicrotask(flushInput);
    }
  }

  void flushInput() {
    _inputFlushScheduled = false;
    if (_pendingInput.isEmpty) {
      return;
    }
    final data = _pendingInput.toString();
    _pendingInput.clear();
    if (!isConnected() || _disposed) {
      return;
    }
    for (final chunk in splitTerminalInput(data)) {
      sendFrame(terminalInputFrame(chunk));
    }
  }

  void sendResize(int columns, int rows) {
    if (!isConnected()) {
      return;
    }
    flushInput();
    sendFrame('1:$columns:$rows:');
  }

  void sendCurrentSize() => sendResize(surface.cols, surface.rows);

  /// Extra-keys row: a special key. Uses the application cursor mode (DECCKM)
  /// of the surface and the armed Ctrl/Alt.
  void sendSpecialKey(TerminalSpecialKey key) {
    final c = ctrl.consume();
    final a = alt.consume();
    _inSpecialKey = true;
    try {
      surface.sendSpecialKey(key, ctrl: c, alt: a);
    } finally {
      _inSpecialKey = false;
    }
  }

  /// Extra-keys row: a typed character such as `|` or `/`.
  void sendShortcutText(String text) {
    final c = ctrl.consume();
    final a = alt.consume();
    sendInput(applyModifiersToText(text, ctrl: c, alt: a));
  }
}

/// How many bytes at the end of [bytes] are the start of a UTF-8 character
/// whose remaining bytes have not arrived (0 when the data ends on a character
/// boundary or in bytes that can never complete).
@visibleForTesting
int incompleteUtf8Tail(Uint8List bytes) {
  final n = bytes.length;
  for (var i = 1; i <= 3 && i <= n; i++) {
    final b = bytes[n - i];
    if ((b & 0xC0) == 0x80) {
      continue; // continuation byte: look for its lead
    }
    if (b < 0xC0) {
      return 0; // ASCII
    }
    final needed = b >= 0xF0
        ? 4
        : b >= 0xE0
        ? 3
        : 2;
    return needed > i ? i : 0;
  }
  return 0;
}
