import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:pve_manager/core/settings/terminal_font.dart';
import 'package:pve_manager/core/terminal/terminal_keys.dart';
import 'package:pve_manager/view/terminal_surface/terminal_surface.dart';
import 'package:pve_manager/view/terminal_visuals.dart';
import 'package:termux_terminal_view/termux_terminal_view.dart';
import 'package:xterm/xterm.dart' show TerminalTheme;

/// Android renderer: Termux's own terminal emulator and TerminalView
/// (`packages/termux_terminal_view`, Apache-2.0, see its NOTICE), fed with the
/// remote's bytes. Every other platform uses `XtermSurface`.
///
/// Reference: Termiux's `lib/terminal/termux_glue.dart` (same package, same
/// font and colour mapping).
class TermuxSurface implements TerminalSurface, TerminalBytesSink {
  TermuxSurface({int scrollback = terminalScrollbackDefault, String? sessionId})
    : _controller = TermuxTerminalController(
        // The native emulator is kept per console id, so building the view
        // again (remount, re-parenting) re-attaches it instead of starting an
        // empty one. Released in dispose.
        sessionId: sessionId,
        // BEL flashes the view; vibration is opt-in (applyBell).
        config: TermuxTerminalConfig(
          scrollback: scrollback,
          bell: TermuxBell.visual,
        ),
      ) {
    _subs.add(_controller.onInput.listen(_decoder.add));
    _subs.add(
      _controller.onResize.listen(
        (s) => _resizes.add(TerminalSurfaceSize(s.cols, s.rows)),
      ),
    );
    _subs.add(_controller.onFontSizeChanged.listen(_fontSizes.add));
    _subs.add(
      _controller.onSelectionChanged.listen((_) => _selection.changed()),
    );
  }

  /// The platform view only exists on Android.
  static bool get isAvailable => !kIsWeb && Platform.isAndroid;

  static TerminalSurface create({required int scrollback, String? sessionId}) =>
      TermuxSurface(scrollback: scrollback, sessionId: sessionId);

  final TermuxTerminalController _controller;
  final List<StreamSubscription<Object?>> _subs = [];

  final StreamController<String> _input = StreamController<String>.broadcast(
    sync: true,
  );
  final StreamController<TerminalSurfaceSize> _resizes =
      StreamController<TerminalSurfaceSize>.broadcast(sync: true);
  final StreamController<double> _fontSizes =
      StreamController<double>.broadcast(sync: true);
  final _SelectionNotifier _selection = _SelectionNotifier();

  /// The native side sends UTF-8 bytes in arbitrary chunks (a multi-byte
  /// character can be split between two events), so decode as a stream.
  late final ByteConversionSink _decoder = const Utf8Decoder(
    allowMalformed: true,
  ).startChunkedConversion(_input);

  TerminalThemeChoice _themeChoice = TerminalThemeChoice.terminalBlack;
  bool _applicationCursor = false;
  bool _bracketedPaste = false;
  // From the last ESC of the previous chunk (at most 64 chars): the start of a
  // sequence that may continue in the next chunk. Empty when there is none.
  String _scanTail = '';

  // Private-mode sets/resets (`ESC [ ? Pm h|l`), e.g. `ESC [ ? 1 h`.
  static final RegExp _privateMode = RegExp('\x1b\\[\\?([0-9;]+)([hl])|\x1bc|\x1b\\[!p');

  /// The package keeps DECCKM inside the native emulator and does not report
  /// it, so it is tracked here from the output stream. A tail of the previous
  /// chunk is rescanned so a sequence split between two chunks still counts.
  void _trackModes(String text) {
    // Bulk output (cat, logs) has no escape sequences: skip the scan.
    if (_scanTail.isEmpty && !text.contains('\x1b')) {
      return;
    }
    final window = _scanTail + text;
    // RIS (`ESC c`) and DECSTR (`ESC [ ! p`) reset both modes natively.
    final reset = math.max(window.lastIndexOf('\x1bc'), window.lastIndexOf('\x1b[!p'));
    if (reset >= 0) {
      _applicationCursor = false;
      _bracketedPaste = false;
    }
    for (final m in _privateMode.allMatches(window)) {
      // The reset sequences themselves have no parameter group.
      if (m.start < reset || m.group(1) == null) continue;
      final on = m.group(2) == 'h';
      for (final p in m.group(1)!.split(';')) {
        if (p == '1') {
          _applicationCursor = on;
        } else if (p == '2004') {
          _bracketedPaste = on;
        }
      }
    }
    // Only a sequence that began near the end can still be incomplete.
    final lastEsc = window.lastIndexOf('\x1b');
    _scanTail = lastEsc >= 0 && window.length - lastEsc <= 64
        ? window.substring(lastEsc)
        : '';
  }

  @override
  void writeOutput(String text) {
    _trackModes(text);
    // utf8.encode already returns a fresh Uint8List: no second copy.
    _controller.write(utf8.encode(text));
  }

  @override
  void writeOutputBytes(Uint8List bytes, String text) {
    _trackModes(text);
    _controller.write(bytes);
  }

  @override
  Stream<String> get input => _input.stream;

  @override
  Stream<TerminalSurfaceSize> get resizes => _resizes.stream;

  /// A pinch inside the view changed the font size (already applied there);
  /// the screen persists it.
  @override
  Stream<double> get fontSizeChanges => _fontSizes.stream;

  @override
  int get cols => _controller.cols;

  @override
  int get rows => _controller.rows;

  @override
  bool get applicationCursorKeys => _applicationCursor;

  @override
  void setScrollback(int lines) => unawaited(
    _controller.updateConfig(_controller.config.copyWith(scrollback: lines)),
  );

  @override
  void applyFont(TerminalFont font, double size) {
    final asset = _typefaceAsset(font);
    unawaited(
      _controller.updateConfig(
        _controller.config.copyWith(
          // null (system monospace) keeps the current face: the package has no
          // way to clear it, and a screen applies its font once at start.
          typefaceAsset: asset,
          fontSize: clampTerminalFontSize(size),
        ),
      ),
    );
  }

  @override
  void applyTheme(TerminalThemeChoice choice, {required bool boldAsBright}) {
    _themeChoice = choice;
    unawaited(_controller.setBoldAsBright(boldAsBright));
    // The colours need the app's ColorScheme (App theme); see buildView.
  }

  @override
  void applyBell({required bool vibrate}) => unawaited(
    _controller.setBell(vibrate ? TermuxBell.vibrate : TermuxBell.visual),
  );

  @override
  void applyCursor(TerminalSurfaceCursor cursor) => unawaited(
    _controller.setCursorStyle(TermuxCursorStyle.values.byName(cursor.name)),
  );

  /// Encoded by Termux's KeyHandler (so DECCKM and the xterm modifier forms
  /// are right) and delivered on [input] a moment later, not synchronously.
  @override
  void sendSpecialKey(
    TerminalSpecialKey key, {
    bool ctrl = false,
    bool alt = false,
  }) => unawaited(
    _controller.sendKey(
      TermuxKey.values.byName(key.name),
      ctrl: ctrl,
      alt: alt,
    ),
  );

  /// The screen reads the clipboard and passes the text in; the controller's
  /// own `paste()` would read the clipboard a second time.
  @override
  void paste(String text) {
    final normalized = sanitizePaste(
      text,
    ).replaceAll(RegExp(r'\r\n|\r|\n'), '\r');
    _input.add(_bracketedPaste ? '\x1b[200~$normalized\x1b[201~' : normalized);
  }

  // The selection lives in the native view, so its text is only available
  // asynchronously, through [copySelection].
  @override
  String? get selectedText => null;

  @override
  bool get hasSelection => _controller.isSelecting;

  @override
  Future<String?> copySelection() => _controller.copySelection();

  @override
  void clearSelection() => unawaited(_controller.clearSelection());

  @override
  Listenable get selectionChanges => _selection;

  @override
  void scrollToBottom() => unawaited(_controller.scrollToBottom());

  @override
  bool get handlesPinchZoom => true;

  @override
  void requestKeyboard() => unawaited(_controller.showKeyboard());

  @override
  void hideKeyboard() => unawaited(_controller.hideKeyboard());

  @override
  set inputEnabled(bool value) =>
      unawaited(_controller.setInputEnabled(value));

  @override
  Widget buildView(
    BuildContext context, {
    required bool autofocus,
    KeyEventResult Function(FocusNode node, KeyEvent event)? onKeyEvent,
  }) {
    // Only the changed settings reach the native view, so this is cheap.
    unawaited(
      _controller.setColors(
        _colorsFromTheme(
          buildTerminalThemeFor(_themeChoice, Theme.of(context).colorScheme),
        ),
      ),
    );
    return TermuxTerminalView(controller: _controller);
  }

  @override
  void dispose() {
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    _decoder.close();
    _controller.dispose();
    _selection.dispose();
    unawaited(_input.close());
    unawaited(_resizes.close());
    unawaited(_fontSizes.close());
  }
}

class _SelectionNotifier extends ChangeNotifier {
  void changed() => notifyListeners();
}

/// Flutter asset key of [font]'s regular face, or null for the system
/// monospace font.
String? _typefaceAsset(TerminalFont font) => switch (font) {
  TerminalFont.ubuntuMono => 'assets/fonts/UbuntuMono-Regular.ttf',
  TerminalFont.jetBrainsMono => 'assets/fonts/JetBrainsMono-Regular.ttf',
  TerminalFont.firaCode => 'assets/fonts/FiraCode-Regular.ttf',
  TerminalFont.sourceCodePro => 'assets/fonts/SourceCodePro-Regular.ttf',
  TerminalFont.system => null,
};

TermuxTerminalColors _colorsFromTheme(TerminalTheme t) => TermuxTerminalColors(
  foreground: t.foreground.toARGB32(),
  background: t.background.toARGB32(),
  cursor: t.cursor.toARGB32(),
  palette: [
    for (final c in [
      t.black,
      t.red,
      t.green,
      t.yellow,
      t.blue,
      t.magenta,
      t.cyan,
      t.white,
      t.brightBlack,
      t.brightRed,
      t.brightGreen,
      t.brightYellow,
      t.brightBlue,
      t.brightMagenta,
      t.brightCyan,
      t.brightWhite,
    ])
      c.toARGB32(),
  ],
);
