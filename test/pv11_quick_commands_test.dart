import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/view/local_terminal_screen.dart';

void main() {
  test('quick commands are single-line, read-only starters', () {
    expect(kTerminalQuickCommands, containsAll(['pveversion', 'qm list', 'pct list', 'df -h']));
    for (final c in kTerminalQuickCommands) {
      expect(c.contains('\n') || c.contains('\r'), isFalse, reason: c);
      expect(RegExp(r'[;&|>]|\brm\b|\breboot\b|\bshutdown\b').hasMatch(c), isFalse, reason: c);
    }
  });
}
