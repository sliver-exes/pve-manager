import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/core/settings/terminal_font.dart';
import 'package:pve_manager/core/terminal/terminal_keys.dart';
import 'package:pve_manager/data/services/terminal_prompt.dart';
import 'package:pve_manager/view/terminal_surface/terminal_io.dart';
import 'package:pve_manager/view/terminal_surface/terminal_surface.dart';
import 'package:pve_manager/view/terminal_visuals.dart';

/// Records what the session draws and lets a test type into it.
class FakeSurface implements TerminalSurface {
  final written = <String>[];
  final _input = StreamController<String>.broadcast(sync: true);
  final _resizes = StreamController<TerminalSurfaceSize>.broadcast(sync: true);
  @override
  bool applicationCursorKeys = false;
  @override
  int cols = 80;
  @override
  int rows = 24;

  void type(String text) => _input.add(text);
  void resize(int c, int r) {
    cols = c;
    rows = r;
    _resizes.add(TerminalSurfaceSize(c, r));
  }

  @override
  void writeOutput(String text) => written.add(text);
  @override
  Stream<String> get input => _input.stream;
  @override
  Stream<TerminalSurfaceSize> get resizes => _resizes.stream;
  @override
  void sendSpecialKey(
    TerminalSpecialKey key, {
    bool ctrl = false,
    bool alt = false,
  }) => _input.add(
    specialKeySequence(
      key,
      ctrl: ctrl,
      alt: alt,
      applicationCursor: applicationCursorKeys,
    ),
  );

  @override
  void setScrollback(int lines) {}
  @override
  void applyFont(TerminalFont font, double size) {}
  @override
  void applyTheme(TerminalThemeChoice choice, {required bool boldAsBright}) {}
  @override
  void applyCursor(TerminalSurfaceCursor cursor) {}
  @override
  void applyBell({required bool vibrate}) {}
  @override
  void paste(String text) => _input.add(text);
  @override
  String? get selectedText => null;
  @override
  bool get hasSelection => false;
  @override
  Future<String?> copySelection() async => null;
  @override
  void clearSelection() {}
  @override
  Listenable get selectionChanges => ValueNotifier<int>(0);
  @override
  void scrollToBottom() {}
  @override
  bool get handlesPinchZoom => false;
  @override
  Stream<double> get fontSizeChanges => const Stream<double>.empty();
  @override
  void requestKeyboard() {}
  @override
  void hideKeyboard() {}
  @override
  set inputEnabled(bool value) {}
  @override
  Widget buildView(
    BuildContext context, {
    required bool autofocus,
    KeyEventResult Function(FocusNode node, KeyEvent event)? onKeyEvent,
  }) => const SizedBox();
  @override
  void dispose() {}
}

/// A surface that takes the bytes itself, like the Termux one.
class BytesSurface extends FakeSurface implements TerminalBytesSink {
  final byteWrites = <List<int>>[];
  final byteTexts = <String>[];

  @override
  void writeOutputBytes(Uint8List bytes, String text) {
    byteWrites.add(bytes);
    byteTexts.add(text);
  }
}

Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 40));

Future<void> quick() => Future<void>.delayed(const Duration(milliseconds: 8));

void main() {
  late FakeSurface surface;
  late List<String> frames;
  late TerminalIo io;
  var connected = true;
  var modifierNotifications = 0;

  TerminalIo make({bool serial = false}) => TerminalIo(
    surface: surface,
    serial: serial,
    isConnected: () => connected,
    sendFrame: frames.add,
    onModifiersChanged: () => modifierNotifications++,
    outputFlushDelay: const Duration(milliseconds: 1),
    suppressTimeout: const Duration(milliseconds: 150),
    promptCap: const Duration(milliseconds: 20),
  );

  setUp(() {
    surface = FakeSurface();
    frames = [];
    connected = true;
    modifierNotifications = 0;
    io = make();
  });
  tearDown(() => io.dispose());

  test('output bytes reach the surface, split UTF-8 stays intact', () async {
    final bytes = utf8.encode('héllo');
    io.addOutputBytes(bytes.sublist(0, 2)); // splits the two-byte e-acute
    io.addOutputBytes(bytes.sublist(2));
    await settle();
    expect(surface.written.join(), 'héllo');
  });

  test('a bytes surface gets the raw bytes once, not the text', () async {
    final bytesSurface = BytesSurface();
    final bytesIo = TerminalIo(
      surface: bytesSurface,
      isConnected: () => true,
      sendFrame: frames.add,
      outputFlushDelay: const Duration(milliseconds: 1),
    );
    addTearDown(bytesIo.dispose);
    bytesIo.addOutputBytes(utf8.encode('héllo '));
    bytesIo.writeOutput('wörld');
    await settle();
    expect(bytesSurface.written, isEmpty);
    expect(bytesSurface.byteWrites, hasLength(1));
    expect(utf8.decode(bytesSurface.byteWrites.single), 'héllo wörld');
    expect(bytesSurface.byteTexts.single, 'héllo wörld');
    expect(bytesIo.recentOutput, 'héllo wörld');
  });

  test('a character cut between frames is held back, never split', () async {
    final bytesSurface = BytesSurface();
    final bytesIo = TerminalIo(
      surface: bytesSurface,
      isConnected: () => true,
      sendFrame: frames.add,
      outputFlushDelay: const Duration(milliseconds: 1),
    );
    addTearDown(bytesIo.dispose);
    final bytes = utf8.encode('a€b'); // the euro sign is three bytes
    bytesIo.addOutputBytes(bytes.sublist(0, 2)); // a + first byte of the euro
    await settle();
    bytesIo.addOutputBytes(bytes.sublist(2));
    await settle();
    expect(bytesSurface.byteWrites.map(utf8.decode).toList(), ['a', '€b']);
    expect(bytesSurface.byteTexts, ['a', '€b']);
  });

  test('a surface without bytes support still gets the text', () async {
    io.addOutputBytes(utf8.encode('plain'));
    await settle();
    expect(surface.written, ['plain']);
  });

  test('output of 64 KiB is written at once, before the timer', () async {
    final slow = TerminalIo(
      surface: surface,
      isConnected: () => true,
      sendFrame: frames.add,
      outputFlushDelay: const Duration(seconds: 5),
    );
    addTearDown(slow.dispose);
    slow.addOutputBytes(List<int>.filled(TerminalIo.outputFlushBytes, 0x61));
    expect(surface.written, hasLength(1));
    expect(surface.written.single.length, TerminalIo.outputFlushBytes);
  });

  test('incompleteUtf8Tail counts only a cut character', () {
    int tail(List<int> b) => incompleteUtf8Tail(Uint8List.fromList(b));
    expect(tail([]), 0);
    expect(tail([0x61]), 0);
    expect(tail(utf8.encode('é')), 0);
    expect(tail([0x61, 0xC3]), 1);
    expect(tail([0xE2, 0x82]), 2);
    expect(tail([0xF0, 0x9F, 0x98]), 3);
    expect(tail(utf8.encode('😀')), 0);
    expect(tail([0x80, 0x80, 0x80, 0x80]), 0); // stray continuation bytes
  });

  test('chunks in one frame are written to the surface once', () async {
    io.writeOutput('a');
    io.writeOutput('b');
    await settle();
    expect(surface.written, ['ab']);
  });

  test('typed text becomes one length-prefixed frame', () async {
    surface
      ..type('l')
      ..type('s');
    await Future<void>.delayed(Duration.zero);
    expect(frames, [terminalInputFrame('ls')]);
  });

  test('input is dropped while not connected', () async {
    connected = false;
    surface.type('x');
    await settle();
    expect(frames, isEmpty);
  });

  test('a large paste goes out as frames of at most 64 KiB', () {
    final paste = 'x' * 150000;
    io.sendInput(paste);
    io.flushInput();
    expect(frames.length, 3);
    expect(frames, [
      for (final part in splitTerminalInput(paste)) terminalInputFrame(part),
    ]);
  });

  test('resize events become resize frames, size is read from surface', () {
    surface.resize(100, 30);
    expect(frames, ['1:100:30:']);
    io.sendCurrentSize();
    expect(frames.last, '1:100:30:');
  });

  group('resetSession (reconnect)', () {
    test(
      'drops a cut-off character and pending output of the old session',
      () async {
        final bytes = utf8.encode('é');
        io.addOutputBytes([...utf8.encode('a'), bytes.first]);
        await settle();
        expect(surface.written.join(), 'a'); // lead byte carried
        io.addOutputBytes(utf8.encode('stale'));
        io.resetSession();
        await settle();
        io.addOutputBytes(utf8.encode('new'));
        await settle();
        expect(surface.written.join(), 'anew');
      },
    );

    test('an active suppressor does not swallow the new session', () async {
      io.startPromptWatch(enabled: true);
      io.writeOutput('root@pve:~# ');
      await settle();
      expect(io.suppressor.active, isTrue);
      io.resetSession();
      expect(io.suppressor.active, isFalse);
      surface.written.clear();
      io.writeOutput('fresh login\r\n');
      await settle();
      expect(surface.written.join(), 'fresh login\r\n');
    });
  });

  group('prompt injector and suppressor', () {
    test(
      'first shell prompt types the setup line and hides its echo',
      () async {
        io.startPromptWatch(enabled: true);
        io.writeOutput('Welcome\r\nroot@pve:~# ');
        await settle();
        expect(surface.written.first, 'Welcome\r\nroot@pve:~# ');
        expect(surface.written[1], '\r\x1b[2K');
        expect(frames.single, terminalInputFrame(ubuntuPromptCommand()));
        // Echo of the setup line and the new prompt arrive.
        io.writeOutput('echo-of-setup-line\r\n');
        await settle();
        io.writeOutput('\r\n$promptReadyMarker\x1b[01;32mroot@pve\x1b[00m:~# ');
        await settle();
        final drawn = surface.written.join();
        expect(drawn.contains('echo-of-setup-line'), isFalse);
        expect(drawn.endsWith('root@pve\x1b[00m:~# '), isTrue);
      },
    );

    test(
      'old-prompt redraw, echo, new prompt: only the new prompt shows',
      () async {
        io.startPromptWatch(enabled: true);
        io.writeOutput('root@pve:~# ');
        await settle();
        surface.written.clear();
        // The shell repaints the old prompt (resize), then echoes the setup
        // line, then prints the new prompt.
        io.writeOutput('\r\x1b[Kroot@pve:~# ');
        await quick();
        io.writeOutput('SETUP-LINE-ECHO \r');
        await quick();
        io.writeOutput('\r\n$promptReadyMarker');
        await quick();
        io.writeOutput('\x1b[01;32mroot@pve\x1b[00m:~# ');
        await quick();
        expect(surface.written, ['\x1b[01;32mroot@pve\x1b[00m:~# ']);
      },
    );

    test('suppressed output is released unchanged on timeout', () async {
      io.startPromptWatch(enabled: true);
      io.writeOutput('root@pve:~# ');
      await settle();
      io.writeOutput('real output without a prompt\r\n');
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(surface.written.join(), contains('real output without a prompt'));
      expect(io.suppressor.active, isFalse);
    });

    test(
      'random chunkings: echo never drawn, marker never drawn, prompt kept',
      () async {
        const green = '\x1b[01;32mroot@pve\x1b[00m:~# ';
        const echo =
            'ECHO-SETUP-LINE \\[\\e]0;\\u@\\h alias ls=x; history -d -1';
        final rnd = math.Random(7);
        for (var n = 0; n < 40; n++) {
          surface.written.clear();
          io.dispose();
          io = make();
          io.startPromptWatch(enabled: true);
          final eol = n.isEven ? '\r\n' : '\n';
          final stream = '$echo$eol$promptReadyMarker$green';
          // Optional old-prompt redraw before the echo.
          final full = (n % 3 == 0 ? '\r\x1b[Kroot@pve:~# ' : '') + stream;
          io.writeOutput('Welcome\r\nroot@pve:~# ');
          await settle();
          surface.written.clear();
          var i = 0;
          while (i < full.length) {
            final len = 1 + rnd.nextInt(12);
            io.writeOutput(full.substring(i, math.min(full.length, i + len)));
            i += len;
            if (rnd.nextInt(3) == 0) {
              await quick();
            }
          }
          await settle();
          final drawn = surface.written.join();
          expect(drawn.contains('ECHO-SETUP'), isFalse, reason: 'n=$n');
          expect(drawn.contains('pvem-ready'), isFalse, reason: 'n=$n');
          expect(drawn.endsWith(green), isTrue, reason: 'n=$n');
          expect(io.suppressor.active, isFalse);
        }
      },
    );

    test(
      'late or missing marker: timeout releases, input never stuck',
      () async {
        io.startPromptWatch(enabled: true);
        io.writeOutput('root@pve:~# ');
        await settle();
        io.writeOutput('echo-line\r\n');
        await Future<void>.delayed(const Duration(milliseconds: 300));
        expect(io.suppressor.active, isFalse);
        expect(surface.written.join(), contains('echo-line'));
        io.writeOutput('later\r\n');
        await settle();
        expect(surface.written.join(), contains('later'));
      },
    );

    test('disabled injector never types anything', () async {
      io.startPromptWatch(enabled: false);
      io.writeOutput('root@pve:~# ');
      await settle();
      expect(frames, isEmpty);
      expect(surface.written, ['root@pve:~# ']);
    });
  });

  group('sticky modifiers', () {
    test(
      'Ctrl armed, then a typed character, sends the control byte',
      () async {
        io.ctrl.tap();
        surface.type('c');
        await Future<void>.delayed(Duration.zero);
        expect(frames, [terminalInputFrame('\x03')]);
        expect(io.ctrl.active, isFalse);
        expect(modifierNotifications, 1);
      },
    );

    test('Alt armed prefixes ESC; locked Ctrl stays on', () async {
      io.alt.tap();
      surface.type('x');
      await Future<void>.delayed(Duration.zero);
      expect(frames.last, terminalInputFrame('\x1bx'));
      io.ctrl
        ..tap()
        ..tap(); // double tap locks
      expect(io.ctrl.state, StickyState.locked);
      surface.type('d');
      await Future<void>.delayed(Duration.zero);
      expect(frames.last, terminalInputFrame('\x04'));
      expect(io.ctrl.state, StickyState.locked);
    });

    test('shortcut text applies Ctrl', () async {
      io.ctrl.tap();
      io.sendShortcutText('l');
      await Future<void>.delayed(Duration.zero);
      expect(frames, [terminalInputFrame('\x0c')]);
    });

    test('special key uses application cursor mode and modifiers', () async {
      io.sendSpecialKey(TerminalSpecialKey.arrowUp);
      await Future<void>.delayed(Duration.zero);
      expect(frames.last, terminalInputFrame('\x1b[A'));
      surface.applicationCursorKeys = true;
      io.sendSpecialKey(TerminalSpecialKey.arrowUp);
      await Future<void>.delayed(Duration.zero);
      expect(frames.last, terminalInputFrame('\x1bOA'));
      io.ctrl.tap();
      io.sendSpecialKey(TerminalSpecialKey.arrowLeft);
      await Future<void>.delayed(Duration.zero);
      expect(frames.last, terminalInputFrame('\x1b[1;5D'));
      expect(io.ctrl.active, isFalse);
    });

    test('Esc with locked Ctrl is not modified twice', () async {
      io.ctrl
        ..tap()
        ..tap();
      io.sendSpecialKey(TerminalSpecialKey.escape);
      await Future<void>.delayed(Duration.zero);
      expect(frames.last, terminalInputFrame('\x1b'));
    });
  });

  group('paste and mode reset', () {
    test('sanitizePaste removes ESC and C1 characters', () {
      expect(sanitizePaste('a\x1b[201~rm -rf /\n'), 'a[201~rm -rf /\n');
      expect(sanitizePaste('x\u0090y\u009bz'), 'xyz');
      expect(sanitizePaste('plain text'), 'plain text');
    });

    test('terminalModeReset leaves alt screen, mouse and paste modes', () {
      for (final mode in [
        '1049',
        '1000',
        '1002',
        '1003',
        '1006',
        '1',
        '2004',
      ]) {
        expect(terminalModeReset, contains('\x1b[?${mode}l'));
      }
      expect(terminalModeReset, contains('\x1b[?25h'));
    });
  });
}
