import 'package:pve_manager/view/terminal_surface/terminal_surface.dart';

/// TERMUX DROP-IN STUB. Not wired yet: [isAvailable] is false, so the selector
/// (`createTerminalSurface`) always picks `XtermSurface`.
///
/// To enable: add the `termux_terminal_view` package to pubspec.yaml, make
/// `TermuxSurface` `implements TerminalSurface` and fill it in, then flip
/// [isAvailable] to true. Mapping to the expected `TermuxTerminalController`:
///
///   writeOutput(text)      -> controller.write(utf8.encode(text))
///   input                  -> controller.onInput, utf8-decoded with a
///                             chunked decoder (keystrokes may split)
///   resizes / cols / rows  -> controller.onResize(cols, rows)
///   applyFont              -> setTypeface(font.family) + setFontSize(size)
///   applyTheme             -> setColors(buildTerminalThemeFor(...) colours;
///                             boldAsBright if the package exposes it)
///   applyCursor            -> setCursorStyle
///   sendSpecialKey         -> controller.sendKey(key, ctrl:, alt:)
///   paste / selectedText   -> paste / copySelection
///   scrollToBottom         -> scrollToBottom
///   applicationCursorKeys  -> DECCKM from the package (needed by the
///                             shortcut bar's arrows; false is wrong in vim)
///   handlesPinchZoom       -> true (the package zooms itself; then report
///                             size changes so the screen can persist them)
///   buildView              -> TermuxTerminalView(controller); ignore onKeyEvent
///   requestKeyboard / hideKeyboard / inputEnabled -> the view's focus API
class TermuxSurface {
  const TermuxSurface._();

  static const bool isAvailable = false;

  static TerminalSurface create({required int scrollback}) =>
      throw UnimplementedError('TermuxSurface is not implemented yet');
}
