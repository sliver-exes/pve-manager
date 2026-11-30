import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/data/models/proxmox_auth_mode.dart';
import 'package:pve_manager/data/services/proxmox_client.dart';

void main() {
  test('getNodeTasks sends the vmid filter', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    Map<String, String>? query;
    server.listen((request) async {
      query = request.uri.queryParameters;
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode({'data': []}));
      await request.response.close();
    });
    final client = ProxmoxClient(
      origin: 'http://${server.address.address}:${server.port}',
      username: 'alice',
      password: '',
      realm: 'pve',
      authMode: ProxmoxAuthMode.apiToken,
      apiTokenId: 'alice@pve!m',
      apiTokenSecret: 's',
    );
    addTearDown(client.close);
    await client.getNodeTasks('pve', vmid: 101);
    expect(query?['vmid'], '101');
  });
}
