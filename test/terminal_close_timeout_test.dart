import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/data/services/proxmox_client.dart';

void main() {
  setUpAll(() => HttpOverrides.global = null);

  test('close() returns even when the peer never answers the close frame',
      () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    // Upgrade, then stop reading: the close frame is never answered.
    server.listen((request) async {
      final ws = await WebSocketTransformer.upgrade(request);
      ws.listen((_) {}).pause();
    });

    final client = HttpClient();
    final socket = await WebSocket.connect(
      'ws://${server.address.address}:${server.port}/',
      customClient: client,
    );
    final connection = ProxmoxTerminalConnection(
      socket,
      client,
      closeTimeout: const Duration(milliseconds: 200),
    );
    await connection.close().timeout(const Duration(seconds: 5));
  });
}
