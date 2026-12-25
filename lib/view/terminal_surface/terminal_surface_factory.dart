import 'package:flutter/foundation.dart';
import 'package:pve_manager/view/terminal_surface/terminal_surface.dart';
import 'package:pve_manager/view/terminal_surface/termux_surface.dart';
import 'package:pve_manager/view/terminal_surface/xterm_surface.dart';

/// Android uses the Termux terminal view when the package is linked in
/// ([TermuxSurface.isAvailable]); everything else uses xterm.dart.
///
/// [sessionId] names the console: the Termux surface keeps its native session
/// under it while the view is rebuilt.
TerminalSurface createTerminalSurface({
  required int scrollback,
  String? sessionId,
}) {
  if (defaultTargetPlatform == TargetPlatform.android &&
      TermuxSurface.isAvailable) {
    return TermuxSurface.create(scrollback: scrollback, sessionId: sessionId);
  }
  return XtermSurface(scrollback: scrollback);
}
