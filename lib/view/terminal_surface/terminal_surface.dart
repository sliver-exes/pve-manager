import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import 'package:pve_manager/core/settings/terminal_font.dart';
import 'package:pve_manager/core/terminal/terminal_keys.dart';
import 'package:pve_manager/view/terminal_visuals.dart';

/// Drops ESC and C1 control characters from text about to be pasted, so it
/// cannot end a bracketed paste early (`ESC [ 2 0 1 ~`) and run as typed input.
String sanitizePaste(String text) =>
    text.replaceAll(RegExp('[\u001B\u0080-\u009F]'), '');

/// Cursor shapes a surface may draw. The app only uses [block] today.
enum TerminalSurfaceCursor { block, underline, bar }

/// Grid size in character cells.
class TerminalSurfaceSize {
  const TerminalSurfaceSize(this.cols, this.rows);

  final int cols;
  final int rows;

  @override
  bool operator ==(Object other) =>
      other is TerminalSurfaceSize && other.cols == cols && other.rows == rows;

  @override
  int get hashCode => Object.hash(cols, rows);

  @override
  String toString() => 'TerminalSurfaceSize($cols x $rows)';
}

/// A surface whose renderer takes UTF-8 bytes (the Termux emulator): the
/// session hands it the bytes it already has, so the text is not encoded again.
abstract interface class TerminalBytesSink {
  /// Draws [bytes], the UTF-8 form of [text]. [text] is for the surface's own
  /// bookkeeping (mode tracking); [bytes] is not modified afterwards.
  void writeOutputBytes(Uint8List bytes, String text);
}

/// The terminal renderer behind the terminal screen: emulator state, the view
/// widget, selection, focus and the soft keyboard. The screen talks to the
/// session only through this interface, so xterm.dart ([XtermSurface]) and the
/// Termux terminal view (`TermuxSurface`) are interchangeable.
///
/// Contract for implementations:
///  * [writeOutput] draws remote output (already decoded text, already passed
///    through the prompt injector and suppressor).
///  * [input] emits what the user typed or pasted, as text. Sticky Ctrl/Alt of
///    the shortcut bar are applied by the session (`TerminalIo`), not here.
///  * [resizes] fires whenever the cell grid changes size.
abstract class TerminalSurface {
  /// Draws [text] (VT100/xterm escape sequences included).
  void writeOutput(String text);

  /// Keystrokes and pastes, to be sent to the remote.
  Stream<String> get input;

  /// Grid size changes.
  Stream<TerminalSurfaceSize> get resizes;

  int get cols;
  int get rows;

  /// DECCKM: true when the remote app asked for application cursor keys
  /// (`ESC [ ? 1 h`), so arrows are `ESC O A` instead of `ESC [ A`.
  bool get applicationCursorKeys;

  /// Scrollback lines. [XtermSurface] applies it at any time and keeps the
  /// lines already written; the Termux view reads it once, at creation.
  void setScrollback(int lines);

  void applyFont(TerminalFont font, double size);

  /// [choice] is the settings theme (black/Tango, ...).
  void applyTheme(TerminalThemeChoice choice, {required bool boldAsBright});

  void applyCursor(TerminalSurfaceCursor cursor);

  /// What BEL does: a short flash (and a vibration when [vibrate]). Surfaces
  /// without a bell ignore it.
  void applyBell({required bool vibrate});

  /// Emits the bytes of [key] on [input]. Synchronous: listeners run before
  /// this returns.
  void sendSpecialKey(
    TerminalSpecialKey key, {
    bool ctrl = false,
    bool alt = false,
  });

  /// Pastes [text] (bracketed paste when the remote enabled it) into [input].
  void paste(String text);

  /// Selected text, or null when nothing is selected or the surface only
  /// hands it over asynchronously (see [copySelection]).
  String? get selectedText;
  bool get hasSelection;

  /// The selected text, or null when nothing is selected. A surface whose
  /// selection lives in a native view copies it to the clipboard and ends the
  /// selection here.
  Future<String?> copySelection();
  void clearSelection();

  /// Notifies when the selection changes (drives the copy button).
  Listenable get selectionChanges;

  void scrollToBottom();

  /// New font sizes after a pinch the surface handled itself (see
  /// [handlesPinchZoom]), so the screen can keep and persist them.
  Stream<double> get fontSizeChanges => const Stream<double>.empty();

  /// Whether the surface zooms by itself (pinch). When false the screen wraps
  /// the view in its own pinch detector and calls [applyFont].
  bool get handlesPinchZoom;

  // Focus and soft keyboard.
  void requestKeyboard();
  void hideKeyboard();

  /// Allows or forbids focus (false while connecting or disconnected: the
  /// keyboard is hidden too).
  set inputEnabled(bool value);

  /// The terminal widget. [onKeyEvent] is the hardware-key hook of the screen
  /// (copy/paste chords, Ctrl+punctuation); surfaces with their own key
  /// handling may ignore it.
  Widget buildView(
    BuildContext context, {
    required bool autofocus,
    KeyEventResult Function(FocusNode node, KeyEvent event)? onKeyEvent,
  });

  void dispose();
}
