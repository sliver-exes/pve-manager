import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/data/services/terminal_prompt.dart';
import 'package:pve_manager/view/terminal_visuals.dart';

void main() {
  final scheme = ColorScheme.fromSeed(seedColor: Colors.teal);

  group('palettes', () {
    test('Ubuntu: aubergine background, white text, Tango colours', () {
      final t = buildTerminalThemeFor(TerminalThemeChoice.ubuntu, scheme);
      expect(t.background, const Color(0xFF300A24));
      expect(t.foreground, const Color(0xFFFFFFFF));
      expect(t.cursor, const Color(0xFFFFFFFF));
      expect(t.green, const Color(0xFF4E9A06));
      expect(t.brightGreen, const Color(0xFF8AE234));
      expect(t.blue, const Color(0xFF3465A4));
      expect(t.brightBlue, const Color(0xFF729FCF));
      expect(t.black, const Color(0xFF2E3436));
      expect(t.brightWhite, const Color(0xFFEEEEEC));
    });

    test('Dark: black background, light grey text, same Tango colours', () {
      final t = buildTerminalThemeFor(TerminalThemeChoice.dark, scheme);
      expect(t.background, const Color(0xFF000000));
      expect(t.foreground, const Color(0xFFD3D7CF));
      expect(t.red, const Color(0xFFCC0000));
      expect(t.brightRed, const Color(0xFFEF2929));
    });

    test('App theme follows the colour scheme', () {
      final t = buildTerminalThemeFor(TerminalThemeChoice.app, scheme);
      expect(t.background, scheme.surfaceContainerLowest);
      expect(t.foreground, scheme.onSurface);
    });

    test('default is Ubuntu; unknown names fall back to it', () {
      expect(TerminalThemeChoice.fromName(null), TerminalThemeChoice.ubuntu);
      expect(TerminalThemeChoice.fromName('x'), TerminalThemeChoice.ubuntu);
      expect(TerminalThemeChoice.fromName('dark'), TerminalThemeChoice.dark);
      expect(TerminalThemeChoice.fromName('app'), TerminalThemeChoice.app);
    });
  });

  group('ubuntuPromptInput', () {
    String? input({
      bool enabled = true,
      bool isNode = false,
      String? guestType,
      String? serialPort,
    }) => ubuntuPromptInput(
      enabled: enabled,
      isNode: isNode,
      guestType: guestType,
      serialPort: serialPort,
    );

    test('sent for node and LXC shells when enabled', () {
      expect(input(isNode: true), '$ubuntuPromptLine\r');
      expect(input(guestType: 'lxc'), '$ubuntuPromptLine\r');
    });

    test('not sent when disabled', () {
      expect(input(enabled: false, isNode: true), isNull);
      expect(input(enabled: false, guestType: 'lxc'), isNull);
    });

    test('never sent for serial sessions or plain QEMU', () {
      expect(input(guestType: 'qemu', serialPort: 'serial0'), isNull);
      expect(input(guestType: 'lxc', serialPort: 'serial0'), isNull);
      expect(input(guestType: 'qemu'), isNull);
    });

    test('line is the exact constant and cleans its own history entry', () {
      expect(
        ubuntuPromptLine,
        startsWith(r'[ -n "$BASH_VERSION" ] && { export TERM=xterm-256color; '),
      );
      expect(ubuntuPromptLine, contains(r"PS1='\[\e[01;32m\]\u@\h\[\e[00m\]:"));
      expect(ubuntuPromptLine, contains('history -d -1 2>/dev/null'));
      expect(ubuntuPromptLine.contains('HISTCMD'), isFalse);
      expect(ubuntuPromptLine, endsWith('}; clear'));
      expect(ubuntuPromptLine.contains('\n'), isFalse);
    });
  });
}
