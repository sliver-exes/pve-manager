import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pve_manager/data/repositories/app_settings_repository.dart';
import 'package:pve_manager/data/services/terminal_prompt.dart';
import 'package:pve_manager/view/terminal_visuals.dart';

void main() {
  promptSuppressorTests();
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

    test('serial merges one stty and no clear', () {
      final c = ubuntuPromptCommand(rows: 24, cols: 80);
      expect(c, endsWith('; stty rows 24 cols 80 2>/dev/null\r'));
      expect(c.contains('clear'), isFalse);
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
      expect(ubuntuPromptLine, endsWith('}'));
      expect(ubuntuPromptLine.contains('clear'), isFalse);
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
      expect(out, endsWith('2>/dev/null\r'));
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

void promptSuppressorTests() {
  const green = '\x1b[01;32mroot@pve\x1b[00m:\x1b[01;34m~\x1b[00m# ';

  group('PromptSetupSuppressor', () {
    test('echo and blank line dropped, new prompt kept with colours', () {
      final s = PromptSetupSuppressor()..begin();
      expect(s.feed('[ -n "\$BASH_VERSION" ] && { export TERM=x; }'), isNull);
      expect(s.feed('\r\n'), isNull);
      expect(s.feed('\r\n'), isNull);
      expect(s.feed(green), green);
      expect(s.active, isFalse);
      // After release, output passes through untouched.
      expect(s.feed('ls\r\n'), 'ls\r\n');
    });

    test('prompt in the same chunk as the echo', () {
      final s = PromptSetupSuppressor()..begin();
      expect(s.feed('setup text\r\n$green'), green);
    });

    test('a redraw of the old prompt before the echo does not end it', () {
      final s = PromptSetupSuppressor()..begin();
      expect(s.feed('\r\x1b[Kroot@pve:~# '), isNull);
      expect(s.active, isTrue);
      expect(s.feed('setup text\r\n'), isNull);
      expect(s.feed(green), green);
    });

    test('timeout flush returns everything unchanged', () {
      final s = PromptSetupSuppressor()..begin();
      expect(s.feed('some output\r\nno prompt yet'), isNull);
      expect(s.flush(), 'some output\r\nno prompt yet');
      expect(s.active, isFalse);
    });

    test('64 KB cap flushes everything', () {
      final s = PromptSetupSuppressor()..begin();
      final big = 'x' * 70000;
      expect(s.feed(big), big);
      expect(s.active, isFalse);
    });

    test('the setup line no longer contains clear', () {
      expect(ubuntuPromptLine.contains('clear'), isFalse);
      expect(ubuntuPromptCommand().contains('clear'), isFalse);
    });
  });
}
