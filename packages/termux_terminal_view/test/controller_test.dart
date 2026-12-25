import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:termux_terminal_view/termux_terminal_view.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<MethodCall> calls;
  late MethodChannel channel;
  late TermuxTerminalController controller;
  Object? Function(MethodCall)? reply;

  setUp(() {
    calls = [];
    reply = null;
    channel = const MethodChannel('test/termux_view_1');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return reply?.call(call);
        });
    controller = TermuxTerminalController();
  });

  tearDown(() {
    controller.dispose();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  Future<void> native(String method, Object? args) async {
    await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
          channel.name,
          channel.codec.encodeMethodCall(MethodCall(method, args)),
          (_) {},
        );
  }

  test('pending output before attach is capped, oldest dropped', () async {
    const cap = TermuxTerminalController.maxPendingBytes;
    controller.write(Uint8List(cap ~/ 2)..fillRange(0, cap ~/ 2, 1));
    controller.write(Uint8List(cap ~/ 2)..fillRange(0, cap ~/ 2, 2));
    controller.write(Uint8List.fromList([3, 3, 3]));
    controller.attachChannel(channel);
    await pumpEventQueue();
    final sent = calls.where((c) => c.method == 'write').toList();
    final total = sent.fold<int>(
      0,
      (n, c) => n + (c.arguments as Uint8List).length,
    );
    expect(total, cap);
    // The newest bytes survive, the oldest were cut.
    expect(sent.last.arguments, Uint8List.fromList([3, 3, 3]));
    expect((sent.first.arguments as Uint8List).first, 1);
    expect((sent.first.arguments as Uint8List).length, cap ~/ 2 - 3);
  });

  test('one chunk over the cap keeps only its tail', () async {
    const cap = TermuxTerminalController.maxPendingBytes;
    final big = Uint8List(cap + 10)..fillRange(0, cap + 10, 7);
    controller.write(big);
    controller.attachChannel(channel);
    await pumpEventQueue();
    expect((calls.single.arguments as Uint8List).length, cap);
  });

  test('with a session id, output while detached goes to the kept session', () async {
    final sessions = MethodChannel(
      '${TermuxTerminalController.viewType}/sessions',
    );
    final sessionCalls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(sessions, (call) async {
          sessionCalls.add(call);
          return true;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(sessions, null),
    );
    final kept = TermuxTerminalController(sessionId: 'console-1');
    kept.attachChannel(channel);
    kept.detachView();
    kept.write(Uint8List.fromList([1]));
    kept.write(Uint8List.fromList([2]));
    await pumpEventQueue();
    expect(sessionCalls.map((c) => c.method), ['write', 'write']);
    expect((sessionCalls.first.arguments as Map)['id'], 'console-1');
    // A new view takes over; later writes keep their order after the queued ones.
    kept.attachChannel(channel);
    kept.write(Uint8List.fromList([3]));
    await pumpEventQueue();
    expect(calls.where((c) => c.method == 'write').single.arguments,
        Uint8List.fromList([3]));
    kept.dispose();
    await pumpEventQueue();
    expect(sessionCalls.last.method, 'release');
  });

  test('without a session id, output while detached is buffered', () async {
    controller.attachChannel(channel);
    controller.detachView();
    controller.write(Uint8List.fromList([9]));
    expect(calls, isEmpty);
    controller.attachChannel(channel);
    await pumpEventQueue();
    expect(calls.single.arguments, Uint8List.fromList([9]));
  });

  test('write buffers until attached, then flushes in order', () async {
    controller.write(Uint8List.fromList([1, 2]));
    controller.write(Uint8List.fromList([3]));
    expect(calls, isEmpty);
    controller.attachChannel(channel);
    await pumpEventQueue();
    expect(calls.map((c) => c.method), ['write', 'write']);
    expect(calls[0].arguments, Uint8List.fromList([1, 2]));
    expect(calls[1].arguments, Uint8List.fromList([3]));
  });

  test('write after attach goes straight through; empty is ignored', () async {
    controller.attachChannel(channel);
    controller.write(Uint8List(0));
    controller.write(Uint8List.fromList([65]));
    await pumpEventQueue();
    expect(calls, hasLength(1));
    expect(calls.single.method, 'write');
  });

  test('native input, resize, selection and title reach the streams', () async {
    controller.attachChannel(channel);
    final input = <Uint8List>[];
    final sizes = <TermuxTerminalSize>[];
    final selection = <bool>[];
    final titles = <String?>[];
    controller.onInput.listen(input.add);
    controller.onResize.listen(sizes.add);
    controller.onSelectionChanged.listen(selection.add);
    controller.onTitleChanged.listen(titles.add);

    await native('input', Uint8List.fromList([0x6c, 0x73]));
    await native('resize', [100, 30]);
    await native('selection', true);
    await native('title', 'user@host');
    await pumpEventQueue();

    expect(input.single, Uint8List.fromList([0x6c, 0x73]));
    expect(sizes.single, const TermuxTerminalSize(100, 30));
    expect(controller.cols, 100);
    expect(controller.rows, 30);
    expect(selection, [true]);
    expect(controller.isSelecting, isTrue);
    expect(titles, ['user@host']);
  });

  test('sendKey passes the key name and modifiers', () async {
    controller.attachChannel(channel);
    reply = (_) => true;
    final ok = await controller.sendKey(
      TermuxKey.arrowUp,
      ctrl: true,
      alt: false,
    );
    expect(ok, isTrue);
    expect(calls.single.method, 'sendKey');
    expect(calls.single.arguments, {
      'key': 'arrowUp',
      'ctrl': true,
      'alt': false,
    });
  });

  test('updateConfig sends only what changed', () async {
    controller.attachChannel(channel);
    await controller.setFontSize(16);
    await controller.setTypeface('assets/fonts/UbuntuMono-Regular.ttf');
    await controller.setCursorStyle(TermuxCursorStyle.bar);
    await controller.setFontSize(16); // unchanged: no call
    expect(calls.map((c) => c.method), ['configure', 'configure', 'configure']);
    expect(calls[0].arguments, {'fontSize': 16.0});
    expect(calls[1].arguments, {
      'typeface': 'assets/fonts/UbuntuMono-Regular.ttf',
    });
    expect(calls[2].arguments, {'cursorStyle': 2});
  });

  test('config changed after creation but before attach is replayed', () async {
    controller.creationParams();
    await controller.setFontSize(18);
    await controller.updateConfig(
      controller.config.copyWith(scrollback: 9000),
    );
    expect(calls, isEmpty);
    controller.attachChannel(channel);
    await pumpEventQueue();
    expect(calls.map((c) => c.method), ['configure']);
    // Scrollback is creation-only and never sent.
    expect(calls.single.arguments, {'fontSize': 18.0});
  });

  test('nothing is replayed when the config did not change', () async {
    controller.creationParams();
    controller.attachChannel(channel);
    await pumpEventQueue();
    expect(calls, isEmpty);
  });

  test('input disabled before attach is replayed, and sent live', () async {
    await controller.setInputEnabled(false);
    controller.attachChannel(channel);
    await pumpEventQueue();
    expect(calls.map((c) => c.method), ['inputEnabled']);
    expect(calls.single.arguments, false);
    await controller.setInputEnabled(true);
    expect(calls.last.method, 'inputEnabled');
    expect(calls.last.arguments, true);
  });

  test('input stays enabled by default: no inputEnabled call on attach', () async {
    controller.attachChannel(channel);
    await pumpEventQueue();
    expect(calls, isEmpty);
  });

  test('colours are sent as ARGB ints', () async {
    controller.attachChannel(channel);
    final colors = TermuxTerminalColors(
      foreground: 0xFFD3D7CF,
      background: 0xFF000000,
      cursor: 0xFFD3D7CF,
      palette: List.generate(16, (i) => 0xFF000000 + i),
    );
    await controller.setColors(colors);
    final sent = (calls.single.arguments as Map)['colors'] as Map;
    expect(sent['background'], 0xFF000000);
    expect((sent['palette'] as List), hasLength(16));
  });

  test('pinch step is clamped, applied and reported', () async {
    controller.attachChannel(channel);
    final sizes = <double>[];
    controller.onFontSizeChanged.listen(sizes.add);
    await native('fontSizeStep', 14.0);
    await native('fontSizeStep', 99.0);
    await pumpEventQueue();
    expect(sizes, [14.0, 28.0]);
    expect(controller.config.fontSize, 28.0);
    expect(calls.where((c) => c.method == 'configure'), hasLength(2));
  });

  test('modifierUsed is reported', () async {
    controller.attachChannel(channel);
    final used = <TermuxModifierKey>[];
    controller.onModifierUsed.listen(used.add);
    await native('modifierUsed', 'ctrl');
    await native('modifierUsed', 'alt');
    await pumpEventQueue();
    expect(used, [TermuxModifierKey.ctrl, TermuxModifierKey.alt]);
  });

  test(
    'setModifiers sends the states; copySelection returns the text',
    () async {
      controller.attachChannel(channel);
      reply = (c) => c.method == 'copySelection' ? 'hello' : null;
      await controller.setModifiers(
        ctrl: TermuxModifier.once,
        alt: TermuxModifier.locked,
      );
      expect(calls.single.arguments, {'ctrl': 1, 'alt': 2});
      expect(await controller.copySelection(), 'hello');
    },
  );

  test('calls before attach and after dispose are no-ops', () async {
    expect(await controller.copySelection(), isNull);
    expect(await controller.sendKey(TermuxKey.tab), isFalse);
    controller.attachChannel(channel);
    controller.dispose();
    await controller.paste();
    expect(calls, isEmpty);
  });
}
