import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/data/models/proxmox_auth_mode.dart';
import 'package:pve_manager/data/models/pve_resource.dart';
import 'package:pve_manager/data/services/proxmox_client.dart';

class RealHttp extends HttpOverrides {}

class Call {
  Call(this.method, this.path, this.body, [this.query = const {}]);

  final String method;
  final String path;
  final Map<String, String> body;
  final Map<String, String> query;
}

Future<(ProxmoxClient, List<Call>)> fixture(
  Future<(int, Object?)> Function(Call call) reply,
) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  addTearDown(() => server.close(force: true));
  final calls = <Call>[];
  server.listen((request) async {
    final raw = await utf8.decoder.bind(request).join();
    final call = Call(
      request.method,
      request.uri.path,
      raw.isEmpty ? {} : Uri.splitQueryString(raw),
      request.uri.queryParameters,
    );
    calls.add(call);
    final (status, data) = await reply(call);
    request.response.statusCode = status;
    request.response.headers.contentType = ContentType.json;
    request.response.write(
      jsonEncode(status == 200 ? {'data': data} : {'message': '$data'}),
    );
    await request.response.close();
  });
  final client = HttpOverrides.runWithHttpOverrides(
    () => ProxmoxClient(
      origin: 'http://${server.address.address}:${server.port}',
      username: 'root',
      password: '',
      authMode: ProxmoxAuthMode.apiToken,
      apiTokenId: 'root@pam!t',
      apiTokenSecret: 's',
    ),
    RealHttp(),
  );
  addTearDown(client.close);
  return (client, calls);
}

PveResource guest(String type, {String? pool}) => PveResource(
  id: '$type/101',
  type: type,
  name: 'g101',
  node: 'pve1',
  status: 'running',
  vmid: 101,
  cpu: 0,
  memoryUsed: 0,
  memoryTotal: 0,
  diskUsed: 0,
  diskTotal: 0,
  pool: pool,
);


PveResource guestFromJson(Map<String, dynamic> json) =>
    PveResource.fromJson(json);

PveResource guestFromCache(PveResource r) =>
    PveResource.fromCacheJson(r.toCacheJson());
