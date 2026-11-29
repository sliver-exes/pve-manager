import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/data/models/guest_terminal_info.dart';
import 'package:pve_manager/data/models/proxmox_auth_mode.dart';
import 'package:pve_manager/data/models/pve_resource.dart';
import 'package:pve_manager/data/repositories/app_settings_repository.dart';
import 'package:pve_manager/data/services/proxmox_client.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';
import 'package:pve_manager/view/guest/guest_console_card.dart';

const _vm = PveResource(
  id: 'qemu/100',
  type: 'qemu',
  name: 'vm',
  node: 'pve',
  status: 'running',
  cpu: 0,
  memoryUsed: 0,
  memoryTotal: 0,
  diskUsed: 0,
  diskTotal: 0,
  vmid: 100,
);

ProxmoxClient _client(HttpServer server) => ProxmoxClient(
  origin: 'http://${server.address.address}:${server.port}',
  username: 'alice',
  password: '',
  realm: 'pve',
  authMode: ProxmoxAuthMode.apiToken,
  apiTokenId: 'alice@pve!mobile',
  apiTokenSecret: 'secret',
);

void main() {
  // flutter_test mocks HTTP (400) once a widget binding exists; use real sockets.
  setUpAll(() => HttpOverrides.global = null);

  test('qemu guests get a termproxy path', () {
    final client = ProxmoxClient(
      origin: 'http://localhost',
      username: 'a',
      password: '',
    );
    addTearDown(client.close);
    expect(client.guestTerminalApiPath(_vm), '/nodes/pve/qemu/100');
  });

  test('serial selection prefers serial0 and returns null when absent', () {
    expect(
      GuestTerminalInfo.fromConfig({
        'serial1': 'socket',
        'serial0': 'socket',
      }).serialPort,
      'serial0',
    );
    expect(
      GuestTerminalInfo.fromConfig({
        'serial2': 'socket',
        'serial3': 'socket',
      }).serialPort,
      'serial2',
    );
    expect(GuestTerminalInfo.fromConfig({'vga': 'std'}).serialPort, isNull);
    expect(
      GuestTerminalInfo.fromConfig({'vga': 'serial0'}).hasNoGraphics,
      true,
    );
    expect(GuestTerminalInfo.fromConfig({'vga': 'std'}).hasNoGraphics, false);
  });

  test('prefer display key uses server origin and vmid', () {
    expect(
      AppSettingsRepository.preferDisplayKey('https://h:8006', 100),
      'prefer_display:https://h:8006:100',
    );
  });

  test('termproxy sends serial as form parameter for qemu only', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    final seen = <String>[];
    server.listen((request) async {
      final body = await utf8.decoder.bind(request).join();
      seen.add('${request.method} ${request.uri.path} $body');
      request.response.headers.contentType = ContentType.json;
      request.response.write(
        jsonEncode({
          'data': {'user': 'u', 'ticket': 't', 'port': 5900},
        }),
      );
      await request.response.close();
    });
    final client = _client(server);
    addTearDown(client.close);

    await client.login();
    seen.clear();
    await client.createGuestTerminalSession(_vm, serial: 'serial0');
    expect(
      seen.single,
      'POST /api2/json/nodes/pve/qemu/100/termproxy serial=serial0',
    );
  });

  test('getGuestTerminalInfo reads serial and vga from the config', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    server.listen((request) async {
      if (request.uri.path.endsWith('/access/permissions')) {
        request.response.headers.contentType = ContentType.json;
        request.response.write(jsonEncode({'data': {}}));
        await request.response.close();
        return;
      }
      expect(request.uri.path, '/api2/json/nodes/pve/qemu/100/config');
      request.response.headers.contentType = ContentType.json;
      request.response.write(
        jsonEncode({
          'data': {'serial0': 'socket', 'vga': 'serial0'},
        }),
      );
      await request.response.close();
    });
    final client = _client(server);
    addTearDown(client.close);

    await client.login();
    final info = await client.getGuestTerminalInfo(_vm);
    expect(info.serialPort, 'serial0');
    expect(info.hasNoGraphics, isTrue);
  });

  group('GuestConsoleCard', () {
    Future<void> pump(
      WidgetTester tester, {
      GuestTerminalInfo? info,
      bool prefer = false,
    }) {
      return tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: Scaffold(
            body: SingleChildScrollView(
              child: GuestConsoleCard(
                vmid: 100,
                info: info,
                isLoading: false,
                preferDisplay: prefer,
                onPreferDisplayChanged: (_) {},
                onOpenTerminal: () {},
                onOpenDisplay: () {},
              ),
            ),
          ),
        ),
      );
    }

    double top(WidgetTester tester, String key) =>
        tester.getTopLeft(find.byKey(ValueKey(key))).dy;

    testWidgets('serial VM: Terminal first, Display second', (tester) async {
      await pump(tester, info: const GuestTerminalInfo(serialPort: 'serial0'));
      expect(
        top(tester, 'console-terminal'),
        lessThan(top(tester, 'console-display')),
      );
    });

    testWidgets('has desktop: Display first', (tester) async {
      await pump(
        tester,
        info: const GuestTerminalInfo(serialPort: 'serial0'),
        prefer: true,
      );
      expect(
        top(tester, 'console-display'),
        lessThan(top(tester, 'console-terminal')),
      );
    });

    testWidgets('no serial: Display plus setup hint with vmid', (tester) async {
      await pump(tester, info: const GuestTerminalInfo());
      expect(find.byKey(const ValueKey('console-terminal')), findsNothing);
      expect(find.byKey(const ValueKey('console-display')), findsOneWidget);
      expect(find.text('qm set 100 -serial0 socket'), findsOneWidget);
    });

    testWidgets('vga serial hides Display', (tester) async {
      await pump(
        tester,
        info: const GuestTerminalInfo(serialPort: 'serial0', vga: 'serial0'),
      );
      expect(find.byKey(const ValueKey('console-display')), findsNothing);
      expect(find.byKey(const ValueKey('console-terminal')), findsOneWidget);
    });
  });
}
