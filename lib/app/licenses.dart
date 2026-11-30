import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;

/// Bundled third-party licence texts: (package label, asset path). Pub
/// packages (including the vendored xterm and termux_terminal_view) get their
/// own LICENSE file listed by Flutter automatically; these are the texts that
/// have no pub package to carry them.
const List<(String, String)> kBundledLicenses = [
  (
    'Termux terminal-emulator and terminal-view',
    'assets/licenses/LICENSE-Termux-Apache-2.0.txt',
  ),
  ('Inter (UI font)', 'assets/licenses/LICENSE-Inter-OFL-1.1.txt'),
];

bool _registered = false;

/// Registers [kBundledLicenses] with Flutter's [LicenseRegistry] so they show
/// up on the page opened by `showLicensePage`. Idempotent.
void registerBundledLicenses([Future<String> Function(String path)? load]) {
  if (_registered && load == null) {
    return;
  }
  _registered = true;
  final loader = load ?? rootBundle.loadString;
  for (final (name, path) in kBundledLicenses) {
    LicenseRegistry.addLicense(() async* {
      yield LicenseEntryWithLineBreaks([name], await loader(path));
    });
  }
}
