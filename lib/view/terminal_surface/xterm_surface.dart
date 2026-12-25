import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pve_manager/core/settings/terminal_font.dart';
import 'package:pve_manager/core/terminal/terminal_keys.dart';
import 'package:pve_manager/view/terminal_surface/terminal_surface.dart';
import 'package:pve_manager/view/terminal_visuals.dart';
import 'package:xterm/xterm.dart';

/// The xterm.dart renderer: exactly what the terminal screen used before the
/// [TerminalSurface] split (same Terminal, TerminalView and parameters).
class XtermSurface implements TerminalSurface {
  XtermSurface({int scrollback = terminalScrollbackDefault}) {
    _terminal = _createTerminal(scrollback);
  }

  late Terminal _terminal;
  final GlobalKey<TerminalViewState> _viewKey = GlobalKey<TerminalViewState>();
  final TerminalController _controller = TerminalController(
    pointerInputs: const PointerInputs({
      PointerInput.tap,
      PointerInput.scroll,
      PointerInput.drag,
      PointerInput.move,
    }),
  );
  final FocusNode _focusNode = FocusNode(
    skipTraversal: true,
    canRequestFocus: false,
  );
  // Sync so a special key's bytes reach listeners before sendSpecialKey returns.
  final StreamController<String> _input = StreamController<String>.broadcast(
    sync: true,
  );
  final StreamController<TerminalSurfaceSize> _resizes =
      StreamController<TerminalSurfaceSize>.broadcast(sync: true);

  TerminalFont _font = TerminalFont.defaultFont;
  double _fontSize = terminalFontSizeDefault;
  TerminalThemeChoice _themeChoice = TerminalThemeChoice.terminalBlack;
  bool _boldAsBright = true;
  TerminalSurfaceCursor _cursor = TerminalSurfaceCursor.block;

  Terminal _createTerminal(int maxLines) => Terminal(
    maxLines: maxLines,
    platform: TerminalTargetPlatform.android,
    onOutput: _input.add,
    onResize: (cols, rows, _, _) =>
        _resizes.add(TerminalSurfaceSize(cols, rows)),
  );

  @override
  void writeOutput(String text) => _terminal.write(text);

  @override
  Stream<String> get input => _input.stream;

  @override
  Stream<TerminalSurfaceSize> get resizes => _resizes.stream;

  @override
  int get cols => _terminal.viewWidth;

  @override
  int get rows => _terminal.viewHeight;

  @override
  bool get applicationCursorKeys => _terminal.cursorKeysMode;

  @override
  void setScrollback(int lines) {
    // Changes the limit in place (vendored xterm patch), so output already
    // written and the Terminal the mounted view draws are kept.
    _terminal.maxLines = lines;
  }

  @override
  void applyFont(TerminalFont font, double size) {
    _font = font;
    _fontSize = size;
  }

  @override
  void applyTheme(TerminalThemeChoice choice, {required bool boldAsBright}) {
    _themeChoice = choice;
    _boldAsBright = boldAsBright;
  }

  @override
  void applyCursor(TerminalSurfaceCursor cursor) => _cursor = cursor;

  @override
  void sendSpecialKey(
    TerminalSpecialKey key, {
    bool ctrl = false,
    bool alt = false,
  }) {
    _input.add(
      specialKeySequence(
        key,
        ctrl: ctrl,
        alt: alt,
        applicationCursor: _terminal.cursorKeysMode,
      ),
    );
  }

  @override
  void paste(String text) => _terminal.paste(sanitizePaste(text));

  @override
  String? get selectedText {
    final selection = _controller.selection;
    return selection == null ? null : _terminal.buffer.getText(selection);
  }

  @override
  bool get hasSelection => _controller.selection != null;

  @override
  Future<String?> copySelection() async => selectedText;

  // xterm.dart has no bell.
  @override
  void applyBell({required bool vibrate}) {}

  @override
  void clearSelection() => _controller.clearSelection();

  @override
  Listenable get selectionChanges => _controller;

  // xterm follows the output on its own; nothing to do.
  @override
  void scrollToBottom() {}

  @override
  bool get handlesPinchZoom => false;

  @override
  Stream<double> get fontSizeChanges => const Stream<double>.empty();

  @override
  void requestKeyboard() => _viewKey.currentState?.requestKeyboard();

  @override
  void hideKeyboard() {
    _viewKey.currentState?.closeKeyboard();
    SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
  }

  @override
  set inputEnabled(bool value) {
    _focusNode.canRequestFocus = value;
    if (!value) {
      _focusNode.unfocus();
      hideKeyboard();
    }
  }

  @override
  Widget buildView(
    BuildContext context, {
    required bool autofocus,
    KeyEventResult Function(FocusNode node, KeyEvent event)? onKeyEvent,
  }) {
    return TerminalView(
      _terminal,
      key: _viewKey,
      controller: _controller,
      focusNode: _focusNode,
      autofocus: autofocus,
      theme: buildTerminalThemeFor(_themeChoice, Theme.of(context).colorScheme),
      boldAsBright: _boldAsBright,
      textScaler: TextScaler.noScaling,
      textStyle: TerminalStyle(
        fontSize: _fontSize,
        height: 1.18,
        fontFamily: _font.family,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      keyboardType: TextInputType.visiblePassword,
      cursorType: switch (_cursor) {
        TerminalSurfaceCursor.block => TerminalCursorType.block,
        TerminalSurfaceCursor.underline => TerminalCursorType.underline,
        TerminalSurfaceCursor.bar => TerminalCursorType.verticalBar,
      },
      alwaysShowCursor: true,
      deleteDetection: true,
      onKeyEvent: onKeyEvent,
    );
  }

  @override
  void dispose() {
    _focusNode
      ..canRequestFocus = false
      ..unfocus();
    _focusNode.dispose();
    _controller.dispose();
    unawaited(_input.close());
    unawaited(_resizes.close());
  }
}
