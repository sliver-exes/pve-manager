import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pve_manager/data/repositories/app_settings_repository.dart';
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

    test('Terminal (black): black, #D3D7CF text and cursor, 30% white selection',
        () {
      final t = buildTerminalThemeFor(TerminalThemeChoice.terminalBlack, scheme);
      expect(t.background, const Color(0xFF000000));
      expect(t.foreground, const Color(0xFFD3D7CF));
      expect(t.cursor, const Color(0xFFD3D7CF));
      expect(t.selection, const Color(0x4DFFFFFF));
      expect(t.green, const Color(0xFF4E9A06));
      expect(t.brightGreen, const Color(0xFF8AE234));
      expect(t.brightBlue, const Color(0xFF729FCF));
    });

    test('default is Terminal (black); unknown names fall back to it', () {
      expect(
        TerminalThemeChoice.fromName(null),
        TerminalThemeChoice.terminalBlack,
      );
      expect(
        TerminalThemeChoice.fromName('x'),
        TerminalThemeChoice.terminalBlack,
      );
      expect(TerminalThemeChoice.fromName('ubuntu'), TerminalThemeChoice.ubuntu);
      expect(TerminalThemeChoice.fromName('dark'), TerminalThemeChoice.dark);
      expect(TerminalThemeChoice.fromName('app'), TerminalThemeChoice.app);
    });
  });

  group('theme default and migration', () {
    Future<AppSettingsRepository> repo(Map<String, Object> values) async {
      SharedPreferences.setMockInitialValues(values);
      return AppSettingsRepository.instance;
    }

    test('new install gets black; bright bold defaults on', () async {
      final r = await repo({});
      expect(await r.getTerminalTheme(), TerminalThemeChoice.terminalBlack);
      expect(await r.getBrightBold(), isTrue);
    });

    test('old stored default "ubuntu" migrates to black once', () async {
      final r = await repo({'terminal_theme': 'ubuntu'});
      expect(await r.getTerminalTheme(), TerminalThemeChoice.terminalBlack);
      // A later explicit pick of Ubuntu is kept.
      await r.setTerminalTheme(TerminalThemeChoice.ubuntu);
      expect(await r.getTerminalTheme(), TerminalThemeChoice.ubuntu);
    });

    test('other stored choices are untouched', () async {
      final r = await repo({'terminal_theme': 'app'});
      expect(await r.getTerminalTheme(), TerminalThemeChoice.app);
    });
  });

  group('ubuntuPromptCommand', () {
    test('plain line for node and LXC', () {
      expect(ubuntuPromptCommand(), '$ubuntuPromptLine\r');
    });

    test('serial merges one stty before the single clear', () {
      final c = ubuntuPromptCommand(rows: 24, cols: 80);
      expect(c, contains('; stty rows 24 cols 80 2>/dev/null; clear\r'));
      expect('clear'.allMatches(c).length, 1);
      expect('history -d -1'.allMatches(c).length, 1);
      expect(c.endsWith('\r'), isTrue);
      expect(c.trimRight().contains('\n'), isFalse);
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

  group('prompt detection', () {
    test('fires on Debian/Ubuntu prompts, plain and coloured', () {
      expect(endsWithShellPrompt('Last login: x\r\nroot@node1:~# '), isTrue);
      expect(endsWithShellPrompt('user@vm:~\$ '), isTrue);
      expect(endsWithShellPrompt('\r\nuser@vm-1.lan:/etc/ssh\$'), isTrue);
      expect(
        endsWithShellPrompt(
          '\x1B[?2004h\x1B]0;user@vm: ~\x07'
          '\x1B[01;32muser@vm\x1B[00m:\x1B[01;34m~\x1B[00m\$ ',
        ),
        isTrue,
      );
      expect(
        endsWithShellPrompt('\x1B[01;32mroot@node1\x1B[0m:~# '),
        isTrue,
      );
    });

    test('does not fire on login, password or banner lines', () {
      expect(endsWithShellPrompt('vm login: '), isFalse);
      expect(endsWithShellPrompt('Password: '), isFalse);
      expect(endsWithShellPrompt('[sudo] password for user: '), isFalse);
      expect(endsWithShellPrompt('Ubuntu 24.04 LTS host ttyS0'), isFalse);
      expect(endsWithShellPrompt('Ubuntu 24.04 LTS host ttyS0\r\n\r\nhost login: '), isFalse);
      expect(endsWithShellPrompt('user@vm:~\$ ls\r\n'), isFalse);
    });
  });

  group('UbuntuPromptInjector', () {
    test('waits for the prompt, even split across chunks, and sends once', () {
      final i = UbuntuPromptInjector(enabled: true, serial: false);
      expect(i.onOutput('Welcome to Ubuntu\r\n'), isNull);
      expect(i.onOutput('root@no'), isNull);
      expect(i.onOutput('de1:~# '), '$ubuntuPromptLine\r');
      expect(i.done, isTrue);
      expect(i.onOutput('root@node1:~# '), isNull);
    });

    test('never answers a login or password prompt', () {
      final i = UbuntuPromptInjector(enabled: true, serial: true);
      expect(i.onOutput('host login: ', rows: 24, cols: 80), isNull);
      expect(i.onOutput('Password: ', rows: 24, cols: 80), isNull);
      expect(i.done, isFalse);
    });

    test('serial adds stty with the terminal size', () {
      final i = UbuntuPromptInjector(enabled: true, serial: true);
      final out = i.onOutput('user@vm:~\$ ', rows: 30, cols: 100);
      expect(out, contains('stty rows 30 cols 100'));
      expect(out, endsWith('; clear\r'));
    });

    test('non-serial sessions send no stty', () {
      final i = UbuntuPromptInjector(enabled: true, serial: false);
      expect(i.onOutput('user@vm:~\$ ', rows: 30, cols: 100), isNot(contains('stty')));
    });

    test('disabled or cancelled (20 s cap) sends nothing', () {
      expect(
        UbuntuPromptInjector(enabled: false, serial: false).onOutput('a@b:~\$ '),
        isNull,
      );
      final i = UbuntuPromptInjector(enabled: true, serial: false)..cancel();
      expect(i.onOutput('a@b:~\$ '), isNull);
    });
  });
}
