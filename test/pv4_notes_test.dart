import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/data/models/proxmox_auth_mode.dart';
import 'package:pve_manager/data/models/pve_resource.dart';
import 'package:pve_manager/data/services/proxmox_client.dart';

void main() {
  test('getGuestNotes reads the description of the guest config', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    final paths = <String>[];
    server.listen((request) async {
      paths.add(request.uri.path);
      request.response.headers.contentType = ContentType.json;
      request.response.write(
        jsonEncode({
          'data': request.uri.path.endsWith('/config')
              ? {'name': 'web', 'description': '  Runs the shop\nowner: ann  '}
              : {},
        }),
      );
      await request.response.close();
    });
    final client = ProxmoxClient(
      origin: 'http://${server.address.address}:${server.port}',
      username: 'alice',
      password: '',
      realm: 'pve',
      authMode: ProxmoxAuthMode.apiToken,
      apiTokenId: 'alice@pve!mobile',
      apiTokenSecret: 's',
    );
    addTearDown(client.close);
    final guest = PveResource.fromJson({
      'type': 'qemu',
      'vmid': 101,
      'node': 'pve',
      'name': 'web',
    });
    expect(await client.getGuestNotes(guest), 'Runs the shop\nowner: ann');
    expect(paths.single, '/api2/json/nodes/pve/qemu/101/config');
  });
}
