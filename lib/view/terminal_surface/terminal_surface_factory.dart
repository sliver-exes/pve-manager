import 'package:flutter/foundation.dart';

import 'package:pve_manager/view/terminal_surface/termux_surface.dart';
import 'package:pve_manager/view/terminal_surface/terminal_surface.dart';
import 'package:pve_manager/view/terminal_surface/xterm_surface.dart';

/// Android uses the Termux terminal view when the package is linked in
/// ([TermuxSurface.isAvailable]); everything else uses xterm.dart.
TerminalSurface createTerminalSurface({required int scrollback}) {
  if (defaultTargetPlatform == TargetPlatform.android &&
      TermuxSurface.isAvailable) {
    return TermuxSurface.create(scrollback: scrollback);
  }
  return XtermSurface(scrollback: scrollback);
}
