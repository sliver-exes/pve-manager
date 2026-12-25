import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/data/models/proxmox_auth_mode.dart';
import 'package:pve_manager/data/services/proxmox_client.dart';

void main() {
  test('journal cursors page backwards with endcursor', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    final queries = <Map<String, String>>[];
    server.listen((request) async {
      request.response.headers.contentType = ContentType.json;
      if (request.uri.path == '/api2/json/access/permissions') {
        request.response.write(jsonEncode({'data': {}}));
      } else if (request.uri.path == '/api2/json/nodes/pve/journal') {
        queries.add(request.uri.queryParameters);
        final end = request.uri.queryParameters['endcursor'];
        // [firstCursor, lines..., lastCursor]
        request.response.write(
          jsonEncode({
            'data': end == null
                ? ['c3', 'l3', 'l4', 'c4']
                : ['c1', 'l1', 'c2'],
            'success': 1,
          }),
        );
      } else {
        request.response.statusCode = HttpStatus.notFound;
        request.response.write(jsonEncode({'message': 'not found'}));
      }
      await request.response.close();
    });
    final client = ProxmoxClient(
      origin: 'http://${server.address.address}:${server.port}',
      username: '',
      password: '',
      authMode: ProxmoxAuthMode.apiToken,
      apiTokenId: 'root@pam!mobile',
      apiTokenSecret: 'token-secret',
    );
    addTearDown(client.close);
    await client.login();

    final first = await client.getNodeJournal('pve', limit: 2);
    expect(queries.single, {'lastentries': '2'});
    expect(first.items.map((e) => e.text), ['l4', 'l3']);
    expect(first.hasMore, isTrue);
    expect(first.nextCursor, 'c3');

    final older = await client.getNodeJournal(
      'pve',
      endCursor: first.nextCursor,
      limit: 2,
    );
    expect(queries.last, {'lastentries': '2', 'endcursor': 'c3'});
    expect(older.items.map((e) => e.text), ['l1']);
    expect(older.hasMore, isFalse); // short page: start of the journal
    expect(older.nextCursor, isNull);
  });
}
