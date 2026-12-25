import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/data/models/guest_config.dart';
import 'package:pve_manager/data/models/node_power_action.dart';
import 'package:pve_manager/data/models/proxmox_auth_mode.dart';
import 'package:pve_manager/data/models/pve_resource.dart';
import 'package:pve_manager/data/services/proxmox_api_exception.dart';
import 'package:pve_manager/data/services/proxmox_client.dart';

void main() {
  test(
    'api token login uses authorization header without ticket or csrf',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);

      var requestCount = 0;
      server.listen((request) async {
        requestCount += 1;
        expect(
          request.headers.value(HttpHeaders.authorizationHeader),
          'PVEAPIToken=alice@pve!mobile=token-secret',
        );
        expect(request.headers.value(HttpHeaders.cookieHeader), isNull);
        expect(request.headers.value('CSRFPreventionToken'), isNull);

        if (requestCount == 1) {
          expect(request.method, 'GET');
          expect(request.uri.path, '/api2/json/access/permissions');
        } else {
          expect(request.method, 'POST');
          expect(request.uri.path, '/api2/json/nodes/pve/status');
          final body = await utf8.decoder.bind(request).join();
          expect(Uri.splitQueryString(body)['command'], 'reboot');
        }

        request.response.headers.contentType = ContentType.json;
        request.response.write(jsonEncode({'data': {}}));
        await request.response.close();
      });

      final client = ProxmoxClient(
        origin: 'http://${server.address.address}:${server.port}',
        username: 'alice',
        password: '',
        realm: 'pve',
        authMode: ProxmoxAuthMode.apiToken,
        apiTokenId: 'alice@pve!mobile',
        apiTokenSecret: 'token-secret',
      );
      addTearDown(client.close);

      await client.login();
      expect(client.hasActiveSession, isTrue);
      expect(client.usesApiToken, isTrue);

      await client.executeNodePowerAction('pve', NodePowerAction.reboot);
      expect(requestCount, 2);
    },
  );

  test('requests after close() fail with sessionExpired, not StateError', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    server.listen((request) async {
      await request.response.close();
    });

    final client = ProxmoxClient(
      origin: 'http://${server.address.address}:${server.port}',
      username: 'root',
      password: 'secret',
    );
    client.close();

    await expectLater(
      client.getResources(),
      throwsA(
        isA<ProxmoxApiException>().having(
          (error) => error.code,
          'code',
          ProxmoxErrorCode.sessionExpired,
        ),
      ),
    );
  });

  test('reports an expired session for a 401 with a non-JSON body', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);

    var requestCount = 0;
    server.listen((request) async {
      requestCount += 1;
      if (requestCount == 1) {
        request.response.headers.contentType = ContentType.json;
        request.response.write(
          jsonEncode({
            'data': {'ticket': 'ticket', 'CSRFPreventionToken': 'csrf'},
          }),
        );
      } else {
        request.response.statusCode = HttpStatus.unauthorized;
        request.response.headers.contentType = ContentType.html;
        request.response.write('<html>401 Unauthorized</html>');
      }
      await request.response.close();
    });

    final client = ProxmoxClient(
      origin: 'http://${server.address.address}:${server.port}',
      username: 'root',
      password: 'secret',
    );
    addTearDown(client.close);

    await client.login();
    expect(client.hasActiveSession, isTrue);

    await expectLater(
      client.getResources(),
      throwsA(
        isA<ProxmoxApiException>().having(
          (error) => error.code,
          'code',
          ProxmoxErrorCode.sessionExpired,
        ),
      ),
    );
    expect(client.hasActiveSession, isFalse);
  });

  test(
    'clears an expired password session after an authenticated 401',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);

      var requestCount = 0;
      server.listen((request) async {
        requestCount += 1;
        request.response.headers.contentType = ContentType.json;
        if (requestCount == 1) {
          request.response.write(
            jsonEncode({
              'data': {'ticket': 'ticket', 'CSRFPreventionToken': 'csrf'},
            }),
          );
        } else {
          request.response.statusCode = HttpStatus.unauthorized;
          request.response.write(jsonEncode({'message': 'expired'}));
        }
        await request.response.close();
      });

      final client = ProxmoxClient(
        origin: 'http://${server.address.address}:${server.port}',
        username: 'root',
        password: 'secret',
      );
      addTearDown(client.close);

      await client.login();
      expect(client.hasActiveSession, isTrue);

      await expectLater(
        client.getResources(),
        throwsA(
          isA<ProxmoxApiException>().having(
            (error) => error.code,
            'code',
            ProxmoxErrorCode.sessionExpired,
          ),
        ),
      );
      expect(client.hasActiveSession, isFalse);
    },
  );

  group('ticket renewal', () {
    late HttpServer server;
    late List<String> calls;
    late Map<String, String> lastBody;
    late String? resourcesTicket;
    var validTicket = 'ticket-1';
    var renewable = true;
    var loginNeedsTfa = false;
    var loginChallenge = false;
    var rejectAll = false;

    setUp(() async {
      loginChallenge = false;
      rejectAll = false;
      calls = [];
      lastBody = {};
      validTicket = 'ticket-1';
      renewable = true;
      loginNeedsTfa = false;
      resourcesTicket = null;
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        calls.add('${request.method} ${request.uri.path}');
        request.response.headers.contentType = ContentType.json;
        if (request.uri.path == '/api2/json/access/ticket') {
          lastBody = Uri.splitQueryString(
            await utf8.decoder.bind(request).join(),
          );
          final renewing = lastBody['password']!.startsWith('ticket-');
          if (loginChallenge && !renewing) {
            request.response.write(
              jsonEncode({
                'data': {'NeedTFA': 1, 'ticket': 'PVE:root@pam:1:!tfa!{}'},
              }),
            );
          } else if (loginNeedsTfa || (renewing && !renewable)) {
            request.response.statusCode = HttpStatus.unauthorized;
            request.response.write(jsonEncode({'message': 'no'}));
          } else {
            validTicket = 'ticket-${calls.length}';
            request.response.write(
              jsonEncode({
                'data': {
                  'ticket': validTicket,
                  'CSRFPreventionToken': 'csrf',
                },
              }),
            );
          }
        } else {
          final cookie = request.headers.value(HttpHeaders.cookieHeader);
          resourcesTicket = cookie?.replaceFirst('PVEAuthCookie=', '');
          if (rejectAll || resourcesTicket != validTicket) {
            request.response.statusCode = HttpStatus.unauthorized;
          }
          request.response.write(jsonEncode({'data': []}));
        }
        await request.response.close();
      });
    });

    tearDown(() => server.close(force: true));

    ProxmoxClient newClient({
      Duration renewAfter = const Duration(minutes: 90),
      DateTime Function()? now,
    }) => ProxmoxClient(
      now: now,
      origin: 'http://${server.address.address}:${server.port}',
      username: 'root',
      password: 'secret',
      ticketRenewAfter: renewAfter,
    );

    test('renews an old ticket before the next request', () async {
      final client = newClient(renewAfter: Duration.zero);
      addTearDown(client.close);
      await client.login();
      await client.getResources();

      expect(calls, [
        'POST /api2/json/access/ticket',
        'POST /api2/json/access/ticket',
        'GET /api2/json/cluster/resources',
      ]);
      expect(lastBody['password'], 'ticket-1');
      expect(resourcesTicket, validTicket);
    });

    test('renews with the ticket after a 401 and retries once', () async {
      final client = newClient();
      addTearDown(client.close);
      await client.login();
      validTicket = 'ticket-server-side';

      await client.getResources();

      expect(calls, [
        'POST /api2/json/access/ticket',
        'GET /api2/json/cluster/resources',
        'POST /api2/json/access/ticket',
        'GET /api2/json/cluster/resources',
      ]);
      expect(client.hasActiveSession, isTrue);
    });

    test('falls back to the stored password when renewal is refused', () async {
      final client = newClient();
      addTearDown(client.close);
      await client.login();
      validTicket = 'ticket-server-side';
      renewable = false;

      await client.getResources();

      expect(lastBody['password'], 'secret');
      expect(client.hasActiveSession, isTrue);
    });

    test('clears a ticket that is rejected again after a renewal', () async {
      final client = newClient();
      addTearDown(client.close);
      await client.login();
      rejectAll = true;

      await expectLater(
        client.getResources(),
        throwsA(
          isA<ProxmoxApiException>().having(
            (error) => error.code,
            'code',
            ProxmoxErrorCode.sessionExpired,
          ),
        ),
      );
      expect(client.hasActiveSession, isFalse);
    });

    test('waits 30 s after a failed renewal before logging in again', () async {
      var clock = DateTime(2026);
      final client = newClient(renewAfter: Duration.zero, now: () => clock);
      addTearDown(client.close);
      await client.login();
      loginNeedsTfa = true;

      await client.getResources();
      expect(calls.where((call) => call.startsWith('POST')).length, 3);

      calls.clear();
      await client.getResources();
      expect(calls, ['GET /api2/json/cluster/resources']);

      clock = clock.add(const Duration(seconds: 31));
      calls.clear();
      await client.getResources();
      expect(calls.where((call) => call.startsWith('POST')), isNotEmpty);
    });

    test('a TFA challenge during renewal reaches the caller', () async {
      final client = newClient();
      addTearDown(client.close);
      await client.login();
      validTicket = 'ticket-server-side';
      renewable = false;
      loginChallenge = true;
      final signals = <void>[];
      final subscription = client.reauthRequests.listen(signals.add);
      addTearDown(subscription.cancel);

      await expectLater(
        client.getResources(),
        throwsA(isA<ProxmoxTfaRequiredException>()),
      );
      await Future<void>.delayed(Duration.zero);
      expect(client.reauthRequired, isTrue);
      expect(signals, hasLength(1));
    });

    test('console headers carry a renewed ticket', () async {
      final client = newClient(renewAfter: Duration.zero);
      addTearDown(client.close);
      await client.login();
      final before = client.consoleAuthenticationHeaders['Cookie'];

      final headers = await client.consoleAuthenticationHeadersRenewed();

      expect(headers['Cookie'], isNot(before));
      expect(headers['Cookie'], 'PVEAuthCookie=$validTicket');
    });

    test('accounts that need a second factor end in sessionExpired', () async {
      final client = newClient();
      addTearDown(client.close);
      await client.login();
      validTicket = 'ticket-server-side';
      loginNeedsTfa = true;

      await expectLater(
        client.getResources(),
        throwsA(
          isA<ProxmoxApiException>().having(
            (error) => error.code,
            'code',
            ProxmoxErrorCode.sessionExpired,
          ),
        ),
      );
      expect(client.hasActiveSession, isFalse);

      calls.clear();
      await expectLater(
        client.getResources(),
        throwsA(isA<ProxmoxApiException>()),
      );
      expect(calls, isEmpty);
    });
  });

  test('api token loads disk temperatures through PVE disk APIs', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);

    final requestedPaths = <String>[];
    server.listen((request) async {
      requestedPaths.add(request.uri.path);
      expect(
        request.headers.value(HttpHeaders.authorizationHeader),
        'PVEAPIToken=root@pam!mobile=token-secret',
      );
      request.response.headers.contentType = ContentType.json;

      switch (request.uri.path) {
        case '/api2/json/access/permissions':
          request.response.write(jsonEncode({'data': {}}));
        case '/api2/json/nodes/pve/status':
          request.response.write(
            jsonEncode({
              'data': {
                'thermalstate': {
                  'Package id 0': {'temp1_input': 48},
                },
              },
            }),
          );
        case '/api2/json/nodes/pve/disks/list':
          request.response.write(
            jsonEncode({
              'data': [
                {
                  'devpath': '/dev/nvme0n1',
                  'model': 'HYV1TBX3_Pro_',
                  'type': 'nvme',
                },
                {
                  'devpath': '/dev/sda',
                  'model': 'WDC_WDS120G2G0A-00JH30',
                  'type': 'ssd',
                },
              ],
            }),
          );
        case '/api2/json/nodes/pve/disks/smart':
          final disk = request.uri.queryParameters['disk'];
          if (disk == '/dev/nvme0n1') {
            request.response.write(
              jsonEncode({
                'data': {'type': 'text', 'text': 'Temperature: 40 Celsius'},
              }),
            );
          } else {
            request.response.write(
              jsonEncode({
                'data': {
                  'type': 'ata',
                  'attributes': [
                    {
                      'id': '194',
                      'name': 'Temperature_Celsius',
                      'raw': '33 (Min/Max 5/53)',
                    },
                  ],
                },
              }),
            );
          }
        default:
          request.response.statusCode = HttpStatus.notFound;
          request.response.write(jsonEncode({'message': 'not found'}));
      }
      await request.response.close();
    });

    final client = ProxmoxClient(
      origin: 'http://${server.address.address}:${server.port}',
      username: 'root',
      password: '',
      authMode: ProxmoxAuthMode.apiToken,
      apiTokenId: 'mobile',
      apiTokenSecret: 'token-secret',
    );
    addTearDown(client.close);

    await client.login();
    final thermalState = await client.getNodeThermalState('pve');

    expect(thermalState.cpuPackageSensor?.celsius, 48);
    expect(thermalState.diskTemperatures, hasLength(2));
    expect(thermalState.diskTemperatures.map((disk) => disk.model), [
      'HYV1TBX3 Pro',
      'WDC WDS120G2G0A-00JH30',
    ]);
    expect(thermalState.diskTemperatures.map((disk) => disk.celsius), [40, 33]);
    expect(requestedPaths, isNot(contains(contains('termproxy'))));
  });

  test(
    'password login loads disk temperatures through PVE disk APIs',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);

      final requestedPaths = <String>[];
      server.listen((request) async {
        requestedPaths.add(request.uri.path);
        request.response.headers.contentType = ContentType.json;

        switch (request.uri.path) {
          case '/api2/json/access/ticket':
            request.response.write(
              jsonEncode({
                'data': {
                  'ticket': 'PVE:root@pam:test',
                  'CSRFPreventionToken': 'csrf-token',
                },
              }),
            );
          case '/api2/json/nodes/pve/status':
            expect(
              request.headers.value(HttpHeaders.cookieHeader),
              'PVEAuthCookie=PVE:root@pam:test',
            );
            request.response.write(jsonEncode({'data': {}}));
          case '/api2/json/nodes/pve/disks/list':
            expect(
              request.headers.value(HttpHeaders.cookieHeader),
              'PVEAuthCookie=PVE:root@pam:test',
            );
            request.response.write(
              jsonEncode({
                'data': [
                  {'devpath': '/dev/sda', 'model': 'Test_SSD', 'type': 'ssd'},
                ],
              }),
            );
          case '/api2/json/nodes/pve/disks/smart':
            expect(request.uri.queryParameters['disk'], '/dev/sda');
            expect(
              request.headers.value(HttpHeaders.cookieHeader),
              'PVEAuthCookie=PVE:root@pam:test',
            );
            request.response.write(
              jsonEncode({
                'data': {
                  'type': 'ata',
                  'attributes': [
                    {'id': '194', 'name': 'Temperature_Celsius', 'raw': '36'},
                  ],
                },
              }),
            );
          default:
            request.response.statusCode = HttpStatus.notFound;
            request.response.write(jsonEncode({'message': 'not found'}));
        }
        await request.response.close();
      });

      final client = ProxmoxClient(
        origin: 'http://${server.address.address}:${server.port}',
        username: 'root',
        password: 'secret',
      );
      addTearDown(client.close);

      await client.login();
      final thermalState = await client.getNodeThermalState('pve');

      expect(thermalState.diskTemperatures.single.model, 'Test SSD');
      expect(thermalState.diskTemperatures.single.celsius, 36);
      expect(requestedPaths, contains('/api2/json/nodes/pve/disks/list'));
      expect(requestedPaths, contains('/api2/json/nodes/pve/disks/smart'));
      expect(requestedPaths, isNot(contains(contains('termproxy'))));
    },
  );

  test(
    'login throws when Proxmox requires two-factor authentication',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);

      server.listen((request) async {
        expect(request.method, 'POST');
        expect(request.uri.path, '/api2/json/access/ticket');

        final body = await utf8.decoder.bind(request).join();
        final form = Uri.splitQueryString(body);
        expect(form['username'], 'root@pam');
        expect(form['password'], 'secret');
        expect(form.containsKey('tfa-challenge'), isFalse);

        request.response.headers.contentType = ContentType.json;
        request.response.write(
          jsonEncode({
            'data': {'NeedTFA': 1, 'ticket': 'PVE:tfa-challenge'},
          }),
        );
        await request.response.close();
      });

      final client = ProxmoxClient(
        origin: 'http://${server.address.address}:${server.port}',
        username: 'root',
        password: 'secret',
      );
      addTearDown(client.close);

      final matcher = throwsA(
        isA<ProxmoxTfaRequiredException>().having(
          (error) => error.ticket,
          'ticket',
          'PVE:tfa-challenge',
        ),
      );
      await expectLater(client.login(), matcher);
    },
  );

  test('login detects a ticket challenge even without NeedTFA', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);

    server.listen((request) async {
      request.response.headers.contentType = ContentType.json;
      request.response.write(
        jsonEncode({
          'data': {
            'ticket': 'PVE:!tfa!challenge',
            'CSRFPreventionToken': 'temporary-token',
          },
        }),
      );
      await request.response.close();
    });

    final client = ProxmoxClient(
      origin: 'http://${server.address.address}:${server.port}',
      username: 'root',
      password: 'secret',
    );
    addTearDown(client.close);

    await expectLater(
      client.login(),
      throwsA(
        isA<ProxmoxTfaRequiredException>().having(
          (error) => error.usesTicketChallenge,
          'usesTicketChallenge',
          isTrue,
        ),
      ),
    );
  });

  test(
    'login answers a tfa challenge and stores the authenticated ticket',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);

      server.listen((request) async {
        expect(request.method, 'POST');
        expect(request.uri.path, '/api2/json/access/ticket');

        final body = await utf8.decoder.bind(request).join();
        final form = Uri.splitQueryString(body);
        expect(form['username'], 'alice@pve');
        expect(form['password'], 'totp:123456');
        expect(form['tfa-challenge'], 'PVE:tfa-challenge');

        request.response.headers.contentType = ContentType.json;
        request.response.write(
          jsonEncode({
            'data': {
              'ticket': 'PVE:alice@pve:test',
              'CSRFPreventionToken': 'token',
            },
          }),
        );
        await request.response.close();
      });

      final client = ProxmoxClient(
        origin: 'http://${server.address.address}:${server.port}',
        username: 'alice',
        password: 'secret',
        realm: 'pve',
      );
      addTearDown(client.close);

      await client.login(
        tfaChallenge: ' PVE:tfa-challenge ',
        tfaResponse: ' 123456 ',
      );

      expect(client.hasActiveSession, isTrue);
      expect(client.authCookieValue, 'PVE:alice@pve:test');
    },
  );

  test('login sends prefixed recovery responses unchanged', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);

    server.listen((request) async {
      final body = await utf8.decoder.bind(request).join();
      final form = Uri.splitQueryString(body);
      expect(form['password'], 'recovery:abcd-efgh');
      expect(form['tfa-challenge'], 'PVE:tfa-challenge');

      request.response.headers.contentType = ContentType.json;
      request.response.write(
        jsonEncode({
          'data': {
            'ticket': 'PVE:alice@pve:test',
            'CSRFPreventionToken': 'token',
          },
        }),
      );
      await request.response.close();
    });

    final client = ProxmoxClient(
      origin: 'http://${server.address.address}:${server.port}',
      username: 'alice',
      password: 'secret',
      realm: 'pve',
    );
    addTearDown(client.close);

    await client.login(
      tfaChallenge: 'PVE:tfa-challenge',
      tfaResponse: 'recovery:abcd-efgh',
    );

    expect(client.hasActiveSession, isTrue);
  });

  test(
    'completeTwoFactor answers ticket challenges through access ticket',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);

      var requestCount = 0;
      server.listen((request) async {
        requestCount += 1;
        expect(request.method, 'POST');
        expect(request.uri.path, '/api2/json/access/ticket');

        final body = await utf8.decoder.bind(request).join();
        final form = Uri.splitQueryString(body);

        if (requestCount == 1) {
          expect(form['username'], 'root@pam');
          expect(form['password'], 'secret');
          request.response.headers.contentType = ContentType.json;
          request.response.write(
            jsonEncode({
              'data': {
                'NeedTFA': 1,
                'ticket': 'PVE:!tfa!challenge',
                'CSRFPreventionToken': 'temporary-token',
              },
            }),
          );
        } else {
          expect(form['username'], 'root@pam');
          expect(form['password'], 'totp:123456');
          expect(form['tfa-challenge'], 'PVE:!tfa!challenge');
          request.response.headers.contentType = ContentType.json;
          request.response.write(
            jsonEncode({
              'data': {
                'ticket': 'PVE:root@pam:authenticated',
                'CSRFPreventionToken': 'token',
              },
            }),
          );
        }

        await request.response.close();
      });

      final client = ProxmoxClient(
        origin: 'http://${server.address.address}:${server.port}',
        username: 'root',
        password: 'secret',
      );
      addTearDown(client.close);

      try {
        await client.login();
        fail('Expected ProxmoxTfaRequiredException.');
      } on ProxmoxTfaRequiredException catch (challenge) {
        await client.completeTwoFactor(challenge, '123456');
      }

      expect(requestCount, 2);
      expect(client.hasActiveSession, isTrue);
      expect(client.authCookieValue, 'PVE:root@pam:authenticated');
    },
  );

  test(
    'completeTwoFactor uses legacy access tfa with temporary auth',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);

      var requestCount = 0;
      server.listen((request) async {
        requestCount += 1;

        if (requestCount == 1) {
          expect(request.method, 'POST');
          expect(request.uri.path, '/api2/json/access/ticket');
          final body = await utf8.decoder.bind(request).join();
          final form = Uri.splitQueryString(body);
          expect(form['password'], 'secret');

          request.response.headers.contentType = ContentType.json;
          request.response.write(
            jsonEncode({
              'data': {
                'NeedTFA': 1,
                'ticket': 'PVE:temporary-ticket',
                'CSRFPreventionToken': 'temporary-csrf',
              },
            }),
          );
        } else {
          expect(request.method, 'POST');
          expect(request.uri.path, '/api2/json/access/tfa');
          expect(
            request.headers.value(HttpHeaders.cookieHeader),
            'PVEAuthCookie=PVE:temporary-ticket',
          );
          expect(
            request.headers.value('CSRFPreventionToken'),
            'temporary-csrf',
          );

          final body = await utf8.decoder.bind(request).join();
          final form = Uri.splitQueryString(body);
          expect(form['response'], '123456');

          request.response.headers.contentType = ContentType.json;
          request.response.write(
            jsonEncode({
              'data': {'ticket': 'PVE:root@pam:authenticated'},
            }),
          );
        }

        await request.response.close();
      });

      final client = ProxmoxClient(
        origin: 'http://${server.address.address}:${server.port}',
        username: 'root',
        password: 'secret',
      );
      addTearDown(client.close);

      try {
        await client.login();
        fail('Expected ProxmoxTfaRequiredException.');
      } on ProxmoxTfaRequiredException catch (challenge) {
        expect(challenge.usesTicketChallenge, isFalse);
        await client.completeTwoFactor(challenge, ' 123456 ');
      }

      expect(requestCount, 2);
      expect(client.hasActiveSession, isTrue);
      expect(client.authCookieValue, 'PVE:root@pam:authenticated');
    },
  );

  test('qemu current status uses guest agent fsinfo for disk usage', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);

    server.listen((request) async {
      request.response.headers.contentType = ContentType.json;

      switch (request.uri.path) {
        case '/api2/json/access/ticket':
          request.response.write(
            jsonEncode({
              'data': {
                'ticket': 'PVE:root@pam:test',
                'CSRFPreventionToken': 'token',
              },
            }),
          );
        case '/api2/json/nodes/pve/qemu/100/status/current':
          request.response.write(
            jsonEncode({
              'data': {
                'status': 'running',
                'disk': 0,
                'maxdisk': 64 * 1024 * 1024 * 1024,
              },
            }),
          );
        case '/api2/json/nodes/pve/qemu/100/agent/get-fsinfo':
          request.response.write(
            jsonEncode({
              'data': {
                'result': [
                  {
                    'name': '/dev/sda1',
                    'mountpoint': '/',
                    'type': 'ext4',
                    'used-bytes': 12 * 1024 * 1024 * 1024,
                    'total-bytes': 32 * 1024 * 1024 * 1024,
                  },
                  {
                    'name': '/dev/sdb1',
                    'mountpoint': '/data',
                    'type': 'xfs',
                    'used-bytes': 6 * 1024 * 1024 * 1024,
                    'total-bytes': 20 * 1024 * 1024 * 1024,
                  },
                  {
                    'name': 'tmpfs',
                    'mountpoint': '/run',
                    'type': 'tmpfs',
                    'used-bytes': 4 * 1024 * 1024 * 1024,
                    'total-bytes': 4 * 1024 * 1024 * 1024,
                  },
                ],
              },
            }),
          );
        default:
          request.response.statusCode = HttpStatus.notFound;
          request.response.write(jsonEncode({'message': 'not found'}));
      }

      await request.response.close();
    });

    final client = ProxmoxClient(
      origin: 'http://${server.address.address}:${server.port}',
      username: 'root',
      password: 'secret',
    );
    addTearDown(client.close);

    await client.login();
    final guest = await client.getGuestCurrentStatus(_qemuGuest());

    expect(guest.diskUsed, 18 * 1024 * 1024 * 1024);
    expect(guest.diskTotal, 52 * 1024 * 1024 * 1024);
  });

  test('a guest without a working agent is not retried right away', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);

    var fsInfoRequestCount = 0;
    server.listen((request) async {
      request.response.headers.contentType = ContentType.json;
      if (request.uri.path == '/api2/json/access/ticket') {
        request.response.write(
          jsonEncode({
            'data': {
              'ticket': 'PVE:root@pam:test',
              'CSRFPreventionToken': 'token',
            },
          }),
        );
      } else {
        fsInfoRequestCount += 1;
        request.response.statusCode = HttpStatus.internalServerError;
        request.response.write(jsonEncode({'message': 'agent not running'}));
      }
      await request.response.close();
    });

    final client = ProxmoxClient(
      origin: 'http://${server.address.address}:${server.port}',
      username: 'root',
      password: 'secret',
    );
    addTearDown(client.close);

    await client.login();
    await client.preloadGuestDiskUsage([_qemuGuest()]);
    await client.preloadGuestDiskUsage([_qemuGuest()]);

    expect(fsInfoRequestCount, 1);
  });

  test('preloads qemu guest disk usage and applies cached value', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);

    var fsInfoRequestCount = 0;
    server.listen((request) async {
      request.response.headers.contentType = ContentType.json;

      switch (request.uri.path) {
        case '/api2/json/access/ticket':
          request.response.write(
            jsonEncode({
              'data': {
                'ticket': 'PVE:root@pam:test',
                'CSRFPreventionToken': 'token',
              },
            }),
          );
        case '/api2/json/nodes/pve/qemu/100/agent/get-fsinfo':
          fsInfoRequestCount += 1;
          request.response.write(
            jsonEncode({
              'data': {
                'result': [
                  {
                    'name': '/dev/sda1',
                    'mountpoint': '/',
                    'type': 'ext4',
                    'used-bytes': 8 * 1024 * 1024 * 1024,
                    'total-bytes': 24 * 1024 * 1024 * 1024,
                  },
                ],
              },
            }),
          );
        default:
          request.response.statusCode = HttpStatus.notFound;
          request.response.write(jsonEncode({'message': 'not found'}));
      }

      await request.response.close();
    });

    final client = ProxmoxClient(
      origin: 'http://${server.address.address}:${server.port}',
      username: 'root',
      password: 'secret',
    );
    addTearDown(client.close);

    await client.login();
    await client.preloadGuestDiskUsage([_qemuGuest()]);
    await client.preloadGuestDiskUsage([_qemuGuest()]);

    final guest = client.applyCachedGuestDiskUsage(_qemuGuest());

    expect(fsInfoRequestCount, 1);
    expect(guest.diskUsed, 8 * 1024 * 1024 * 1024);
    expect(guest.diskTotal, 24 * 1024 * 1024 * 1024);
  });

  test('refetches qemu guest disk usage once the cache has expired', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);

    var fsInfoRequestCount = 0;
    server.listen((request) async {
      request.response.headers.contentType = ContentType.json;

      switch (request.uri.path) {
        case '/api2/json/access/ticket':
          request.response.write(
            jsonEncode({
              'data': {
                'ticket': 'PVE:root@pam:test',
                'CSRFPreventionToken': 'token',
              },
            }),
          );
        case '/api2/json/nodes/pve/qemu/100/agent/get-fsinfo':
          fsInfoRequestCount += 1;
          request.response.write(
            jsonEncode({
              'data': {
                'result': [
                  {
                    'name': '/dev/sda1',
                    'mountpoint': '/',
                    'type': 'ext4',
                    'used-bytes': 8 * 1024 * 1024 * 1024,
                    'total-bytes': 24 * 1024 * 1024 * 1024,
                  },
                ],
              },
            }),
          );
        default:
          request.response.statusCode = HttpStatus.notFound;
          request.response.write(jsonEncode({'message': 'not found'}));
      }

      await request.response.close();
    });

    final client = ProxmoxClient(
      origin: 'http://${server.address.address}:${server.port}',
      username: 'root',
      password: 'secret',
      telemetryCacheDuration: Duration.zero,
    );
    addTearDown(client.close);

    await client.login();
    await client.preloadGuestDiskUsage([_qemuGuest()]);
    await client.preloadGuestDiskUsage([_qemuGuest()]);

    final guest = client.applyCachedGuestDiskUsage(_qemuGuest());

    expect(fsInfoRequestCount, 2);
    expect(guest.diskUsed, 8 * 1024 * 1024 * 1024);
    expect(guest.diskTotal, 24 * 1024 * 1024 * 1024);
  });

  test('does not probe a failing guest agent again within the retry window',
      () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));

    var active = 0;
    var peak = 0;
    final probed = <String>[];
    server.listen((request) async {
      request.response.headers.contentType = ContentType.json;
      if (request.uri.path == '/api2/json/access/ticket') {
        request.response.write(
          jsonEncode({
            'data': {'ticket': 'PVE:root@pam:test', 'CSRFPreventionToken': 't'},
          }),
        );
      } else {
        probed.add(request.uri.path);
        active += 1;
        if (active > peak) {
          peak = active;
        }
        await Future<void>.delayed(const Duration(milliseconds: 40));
        active -= 1;
        request.response.statusCode = HttpStatus.internalServerError;
        request.response.write(jsonEncode({'message': 'agent not running'}));
      }
      await request.response.close();
    });

    final client = ProxmoxClient(
      origin: 'http://${server.address.address}:${server.port}',
      username: 'root',
      password: 'secret',
    );
    addTearDown(client.close);
    await client.login();

    final guests = [
      for (var vmid = 100; vmid < 112; vmid++)
        _qemuGuest(vmid),
    ];
    await client.preloadGuestDiskUsage(guests);
    await client.preloadGuestDiskUsage(guests);

    expect(probed, hasLength(guests.length));
    expect(peak, lessThanOrEqualTo(4));
  });

  test('a slow guest agent does not delay the current status', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));

    final release = Completer<void>();
    server.listen((request) async {
      request.response.headers.contentType = ContentType.json;
      switch (request.uri.path) {
        case '/api2/json/access/ticket':
          request.response.write(
            jsonEncode({
              'data': {
                'ticket': 'PVE:root@pam:test',
                'CSRFPreventionToken': 't',
              },
            }),
          );
        case '/api2/json/nodes/pve/qemu/100/status/current':
          request.response.write(
            jsonEncode({
              'data': {'status': 'running', 'cpu': 0.1},
            }),
          );
        default:
          await release.future;
      }
      await request.response.close();
    });

    final client = ProxmoxClient(
      origin: 'http://${server.address.address}:${server.port}',
      username: 'root',
      password: 'secret',
    );
    addTearDown(client.close);
    addTearDown(release.complete);
    await client.login();

    final watch = Stopwatch()..start();
    final status = await client.getGuestCurrentStatus(_qemuGuest());

    expect(status.status, 'running');
    expect(watch.elapsed, lessThan(const Duration(seconds: 6)));
  });

  test(
    'qemu current status keeps api disk usage when guest agent fails',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);

      server.listen((request) async {
        request.response.headers.contentType = ContentType.json;

        switch (request.uri.path) {
          case '/api2/json/access/ticket':
            request.response.write(
              jsonEncode({
                'data': {
                  'ticket': 'PVE:root@pam:test',
                  'CSRFPreventionToken': 'token',
                },
              }),
            );
          case '/api2/json/nodes/pve/qemu/100/status/current':
            request.response.write(
              jsonEncode({
                'data': {
                  'status': 'running',
                  'disk': 3 * 1024 * 1024 * 1024,
                  'maxdisk': 64 * 1024 * 1024 * 1024,
                },
              }),
            );
          case '/api2/json/nodes/pve/qemu/100/agent/get-fsinfo':
            request.response.statusCode = HttpStatus.internalServerError;
            request.response.write(
              jsonEncode({'message': 'agent not running'}),
            );
          default:
            request.response.statusCode = HttpStatus.notFound;
            request.response.write(jsonEncode({'message': 'not found'}));
        }

        await request.response.close();
      });

      final client = ProxmoxClient(
        origin: 'http://${server.address.address}:${server.port}',
        username: 'root',
        password: 'secret',
      );
      addTearDown(client.close);

      await client.login();
      final guest = await client.getGuestCurrentStatus(_qemuGuest());

      expect(guest.diskUsed, 3 * 1024 * 1024 * 1024);
      expect(guest.diskTotal, 64 * 1024 * 1024 * 1024);
    },
  );

  test('loads the latest node syslog page after reading its total', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);

    var syslogRequestCount = 0;
    server.listen((request) async {
      request.response.headers.contentType = ContentType.json;

      switch (request.uri.path) {
        case '/api2/json/access/permissions':
          request.response.write(jsonEncode({'data': {}}));
        case '/api2/json/nodes/pve/syslog':
          syslogRequestCount += 1;
          if (syslogRequestCount == 1) {
            expect(request.uri.queryParameters, {'start': '0', 'limit': '1'});
            request.response.write(
              jsonEncode({
                'data': [
                  {'n': 1, 't': 'oldest'},
                ],
                'total': 100,
              }),
            );
          } else {
            expect(request.uri.queryParameters, {'start': '70', 'limit': '30'});
            request.response.write(
              jsonEncode({
                'data': [
                  for (var line = 71; line <= 100; line += 1)
                    {'n': line, 't': 'line $line'},
                ],
                'total': 100,
              }),
            );
          }
        default:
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
    final result = await client.getNodeSyslog('pve');

    expect(syslogRequestCount, 2);
    expect(result.items, hasLength(30));
    expect(result.items.first.lineNumber, 100);
    expect(result.items.last.lineNumber, 71);
    expect(result.hasMore, isTrue);
    expect(result.nextStart, 70);
  });

  test('pages through the node syslog without repeating lines', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);

    const total = 100;
    server.listen((request) async {
      request.response.headers.contentType = ContentType.json;

      switch (request.uri.path) {
        case '/api2/json/access/permissions':
          request.response.write(jsonEncode({'data': {}}));
        case '/api2/json/nodes/pve/syslog':
          final start = int.parse(request.uri.queryParameters['start']!);
          final limit = int.parse(request.uri.queryParameters['limit']!);
          final last = (start + limit) < total ? start + limit : total;
          request.response.write(
            jsonEncode({
              'data': [
                for (var line = start + 1; line <= last; line += 1)
                  {'n': line, 't': 'line $line'},
              ],
              'total': total,
            }),
          );
        default:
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
    final lines = <int>[];
    var page = await client.getNodeSyslog('pve');
    lines.addAll(page.items.map((entry) => entry.lineNumber));
    while (page.hasMore) {
      page = await client.getNodeSyslog('pve', start: page.nextStart);
      lines.addAll(page.items.map((entry) => entry.lineNumber));
    }

    expect(lines, hasLength(total));
    expect(lines.toSet(), hasLength(total));
    expect(lines.first, 100);
    expect(lines.last, 1);
  });

  test('loads node storage status, configuration, and content', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);

    final requestedPaths = <String>[];
    server.listen((request) async {
      requestedPaths.add(request.uri.path);
      request.response.headers.contentType = ContentType.json;

      switch (request.uri.path) {
        case '/api2/json/access/permissions':
          request.response.write(jsonEncode({'data': {}}));
        case '/api2/json/nodes/pve/storage/local-lvm/status':
          request.response.write(
            jsonEncode({
              'data': {
                'storage': 'local-lvm',
                'type': 'lvmthin',
                'active': 1,
                'total': 100000,
                'used': 40000,
                'avail': 60000,
                'used_fraction': 0.4,
              },
            }),
          );
        case '/api2/json/storage/local-lvm':
          request.response.write(
            jsonEncode({
              'data': {
                'storage': 'local-lvm',
                'type': 'lvmthin',
                'content': 'images,rootdir',
                'shared': 0,
                'disable': 0,
              },
            }),
          );
        case '/api2/json/nodes/pve/storage/local-lvm/content':
          expect(request.uri.queryParameters, {'content': 'images'});
          request.response.write(
            jsonEncode({
              'data': [
                {
                  'volid': 'local-lvm:vm-100-disk-0',
                  'content': 'images',
                  'format': 'raw',
                  'size': 10737418240,
                  'vmid': 100,
                },
              ],
            }),
          );
        default:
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
    final detail = await client.getNodeStorageDetail('pve', 'local-lvm');
    final content = await client.getNodeStorageContent(
      'pve',
      'local-lvm',
      content: 'images',
    );

    expect(detail.node, 'pve');
    expect(detail.storage, 'local-lvm');
    expect(detail.type, 'lvmthin');
    expect(detail.status.usedFraction, 0.4);
    expect(detail.status.available, 60000);
    expect(detail.contentTypes, ['images', 'rootdir']);
    expect(content, hasLength(1));
    expect(content.single.volumeId, 'local-lvm:vm-100-disk-0');
    expect(content.single.vmid, 100);
    expect(requestedPaths, contains('/api2/json/access/permissions'));
    expect(
      requestedPaths,
      contains('/api2/json/nodes/pve/storage/local-lvm/status'),
    );
    expect(requestedPaths, contains('/api2/json/storage/local-lvm'));
    expect(
      requestedPaths,
      contains('/api2/json/nodes/pve/storage/local-lvm/content'),
    );
  });

  test('syslog paging ends with a short page and repeats no lines', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);

    server.listen((request) async {
      request.response.headers.contentType = ContentType.json;
      if (request.uri.path == '/api2/json/access/permissions') {
        request.response.write(jsonEncode({'data': {}}));
      } else {
        final start = int.parse(request.uri.queryParameters['start']!);
        final limit = int.parse(request.uri.queryParameters['limit']!);
        final last = (start + limit).clamp(0, 100);
        request.response.write(
          jsonEncode({
            'data': [
              for (var line = start + 1; line <= last; line += 1)
                {'n': line, 't': 'line $line'},
            ],
            'total': 100,
          }),
        );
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

    final lines = <int>[];
    var page = await client.getNodeSyslog('pve');
    lines.addAll(page.items.map((entry) => entry.lineNumber));
    while (page.hasMore) {
      page = await client.getNodeSyslog('pve', start: page.nextStart);
      lines.addAll(page.items.map((entry) => entry.lineNumber));
    }

    expect(lines, hasLength(100));
    expect(lines.toSet(), hasLength(100));
    expect(lines.first, 100);
    expect(lines.last, 1);
  });

  group('thermal cache', () {
    late HttpServer server;
    late Map<String, int> hits;
    late bool hasSensors;
    late DateTime clock;
    late ProxmoxClient client;

    setUp(() async {
      hits = <String, int>{};
      hasSensors = false;
      clock = DateTime(2026);
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        hits.update(request.uri.path, (n) => n + 1, ifAbsent: () => 1);
        request.response.headers.contentType = ContentType.json;
        switch (request.uri.path) {
          case '/api2/json/access/permissions':
            request.response.write(jsonEncode({'data': {}}));
          case '/api2/json/nodes/pve/status':
            request.response.write(
              jsonEncode({
                'data': {
                  if (hasSensors)
                    'thermalstate': {
                      'Package id 0': {'temp1_input': 48},
                    },
                },
              }),
            );
          case '/api2/json/nodes/pve/disks/list':
            request.response.write(jsonEncode({'data': []}));
          default:
            request.response.statusCode = HttpStatus.notFound;
            request.response.write(jsonEncode({'message': 'not found'}));
        }
        await request.response.close();
      });
      client = ProxmoxClient(
        origin: 'http://${server.address.address}:${server.port}',
        username: 'root',
        password: '',
        authMode: ProxmoxAuthMode.apiToken,
        apiTokenId: 'mobile',
        apiTokenSecret: 'token-secret',
        now: () => clock,
      );
      await client.login();
    });

    tearDown(() async {
      client.close();
      await server.close(force: true);
    });

    test('an empty result is not queried again on every preload', () async {
      client.preloadNodeThermalStates(['pve']);
      await client.getNodeThermalState('pve');
      client.preloadNodeThermalStates(['pve']);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(hits['/api2/json/nodes/pve/disks/list'], 1);

      clock = clock.add(const Duration(minutes: 11));
      client.preloadNodeThermalStates(['pve']);
      await client.getNodeThermalState('pve');
      expect(hits['/api2/json/nodes/pve/disks/list'], 2);
    });

    test('a cached reading is refetched only when asked to refresh', () async {
      hasSensors = true;
      expect(client.isNodeThermalStateStale('pve'), isTrue);
      await client.getNodeThermalState('pve');
      await client.getNodeThermalState('pve');
      expect(hits['/api2/json/nodes/pve/status'], 1);
      expect(client.isNodeThermalStateStale('pve'), isFalse);

      clock = clock.add(const Duration(seconds: 91));
      expect(client.isNodeThermalStateStale('pve'), isTrue);
      await client.getNodeThermalState('pve', refresh: true);
      expect(hits['/api2/json/nodes/pve/status'], 2);
      expect(client.isNodeThermalStateStale('pve'), isFalse);
    });
  });

  group('guest config schema', () {
    late HttpServer server;
    late int optionsHits;
    late bool optionsBroken;
    late ProxmoxClient client;

    setUp(() async {
      optionsHits = 0;
      optionsBroken = false;
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        if (request.method == 'OPTIONS') {
          optionsHits += 1;
          if (optionsBroken) {
            (await request.response.detachSocket()).destroy();
            return;
          }
        }
        request.response.headers.contentType = ContentType.json;
        if (request.method == 'OPTIONS') {
          request.response.write(
            jsonEncode({
              'data': {
                'PUT': {
                  'parameters': {
                    'properties': {'cores': {}, 'net[n]': {}},
                  },
                },
              },
            }),
          );
        } else if (request.uri.path.endsWith('/config')) {
          request.response.write(
            jsonEncode({
              'data': {'cores': 2, 'net0': 'virtio'},
            }),
          );
        } else {
          request.response.write(jsonEncode({'data': {}}));
        }
        await request.response.close();
      });
      client = ProxmoxClient(
        origin: 'http://${server.address.address}:${server.port}',
        username: 'root',
        password: '',
        authMode: ProxmoxAuthMode.apiToken,
        apiTokenId: 'mobile',
        apiTokenSecret: 'token-secret',
      );
      await client.login();
    });

    tearDown(() async {
      client.close();
      await server.close(force: true);
    });

    test('the schema is requested once per node and guest type', () async {
      final first = await client.getGuestConfig(_qemuGuest());
      final second = await client.getGuestConfig(_qemuGuest());

      expect(optionsHits, 1);
      expect(first.isEditable('net0'), isTrue);
      expect(second.isEditable('net0'), isTrue);
      expect(second.isEditable('digest'), isFalse);
    });

    test('a dropped schema request does not fail the config load', () async {
      optionsBroken = true;
      final config = await client.getGuestConfig(_qemuGuest());

      expect(config.values['cores'], '2');
      expect(config.editSchema.isAvailable, isFalse);
    });
  });

  test('schema names match config keys', () {
    const schema = GuestConfigEditSchema(
      parameters: {'cores', 'net[n]', 'scsi[n]', 'ide[0-3]'},
      isAvailable: true,
    );
    expect(schema.isEditable('cores'), isTrue);
    expect(schema.isEditable('net0'), isTrue);
    expect(schema.isEditable('scsi12'), isTrue);
    expect(schema.isEditable('ide2'), isTrue);
    expect(schema.isEditable('netx'), isFalse);
    expect(schema.isEditable('memory'), isFalse);
  });

  test('a 400 lists the rejected fields after the message', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);

    server.listen((request) async {
      request.response.headers.contentType = ContentType.json;
      if (request.uri.path == '/api2/json/access/permissions') {
        request.response.write(jsonEncode({'data': {}}));
      } else {
        request.response.statusCode = HttpStatus.badRequest;
        request.response.write(
          jsonEncode({
            'message': 'Parameter verification failed.',
            'errors': {'memory': 'value must be integer'},
          }),
        );
      }
      await request.response.close();
    });

    final client = ProxmoxClient(
      origin: 'http://${server.address.address}:${server.port}',
      username: 'root',
      password: '',
      authMode: ProxmoxAuthMode.apiToken,
      apiTokenId: 'mobile',
      apiTokenSecret: 'token-secret',
    );
    addTearDown(client.close);
    await client.login();

    await expectLater(
      client.executeNodePowerAction('pve', NodePowerAction.reboot),
      throwsA(
        isA<ProxmoxApiException>().having(
          (error) => error.message,
          'message',
          allOf(
            startsWith('Parameter verification failed.'),
            contains('memory: value must be integer'),
          ),
        ),
      ),
    );
  });

  group('expired ticket', () {
    late HttpServer server;
    late String validTicket;
    late int loginCount;
    late bool needTfa;

    setUp(() async {
      validTicket = 'ticket-1';
      loginCount = 0;
      needTfa = false;
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        request.response.headers.contentType = ContentType.json;
        if (request.uri.path == '/api2/json/access/ticket') {
          await utf8.decoder.bind(request).join();
          loginCount += 1;
          if (needTfa && loginCount > 1) {
            request.response.write(
              jsonEncode({
                'data': {'NeedTFA': 1, 'ticket': 'PVE:tfa-challenge'},
              }),
            );
          } else {
            validTicket = 'ticket-$loginCount';
            request.response.write(
              jsonEncode({
                'data': {
                  'ticket': validTicket,
                  'CSRFPreventionToken': 'csrf-$loginCount',
                },
              }),
            );
          }
        } else if (request.headers.value(HttpHeaders.cookieHeader) ==
            'PVEAuthCookie=$validTicket') {
          request.response.write(jsonEncode({'data': []}));
        } else {
          request.response.statusCode = HttpStatus.unauthorized;
          request.response.write(jsonEncode({'message': 'no ticket'}));
        }
        await request.response.close();
      });
    });

    tearDown(() => server.close(force: true));

    ProxmoxClient newClient() {
      final client = ProxmoxClient(
        origin: 'http://${server.address.address}:${server.port}',
        username: 'root',
        password: 'secret',
      );
      addTearDown(client.close);
      return client;
    }

    test('logs in again and replays the request', () async {
      final client = newClient();
      await client.login();
      validTicket = 'expired-on-server';

      expect(await client.getResources(), isEmpty);
      expect(loginCount, 2);
      expect(client.hasActiveSession, isTrue);
    });

    test('concurrent requests share one new login', () async {
      final client = newClient();
      await client.login();
      validTicket = 'expired-on-server';

      final results = await Future.wait([
        client.getResources(),
        client.getResources(type: 'vm'),
        client.getResources(type: 'storage'),
      ]);
      expect(results, everyElement(isEmpty));
      expect(loginCount, 2);
    });

    test('accounts that need two-factor still report sessionExpired', () async {
      final client = newClient();
      await client.login();
      validTicket = 'expired-on-server';
      needTfa = true;

      await expectLater(
        client.getResources(),
        throwsA(
          isA<ProxmoxApiException>().having(
            (error) => error.code,
            'code',
            ProxmoxErrorCode.sessionExpired,
          ),
        ),
      );
      expect(client.hasActiveSession, isFalse);
    });
  });
}

PveResource _qemuGuest([int vmid = 100]) {
  return PveResource(
    id: 'qemu/$vmid',
    type: 'qemu',
    name: 'Test VM',
    node: 'pve',
    status: 'running',
    cpu: 0,
    memoryUsed: 0,
    memoryTotal: 0,
    diskUsed: 0,
    diskTotal: 0,
    vmid: vmid,
  );

  test('refuses a response body above the size cap', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      request.response.headers.contentType = ContentType.json;
      final chunk = List<int>.filled(1024 * 1024, 0x20);
      try {
        for (var i = 0; i < 40; i++) {
          request.response.add(chunk);
          await request.response.flush();
        }
        await request.response.close();
      } on Object {
        // The client hangs up once it has seen enough.
      }
    });
    final client = ProxmoxClient(
      origin: 'http://${server.address.address}:${server.port}',
      username: 'root',
      password: 'secret',
      authMode: ProxmoxAuthMode.apiToken,
      apiTokenId: 'mobile',
      apiTokenSecret: 'secret',
    );
    addTearDown(client.close);

    await expectLater(
      client.login(),
      throwsA(
        isA<ProxmoxApiException>().having(
          (error) => error.code,
          'code',
          ProxmoxErrorCode.responseTooLarge,
        ),
      ),
    );
  });

  group('decodeJsonBytesOffThread', () {
    test('decodes small and large bodies', () async {
      expect(
        await decodeJsonBytesOffThread(utf8.encode('{"a":[1,2]}')),
        {'a': [1, 2]},
      );
      final big = utf8.encode(
        jsonEncode({'data': List<String>.filled(20000, 'zz\u00e9')}),
      );
      expect(big.length, greaterThan(kIsolateJsonThreshold));
      final decoded = await decodeJsonBytesOffThread(big) as Map;
      expect((decoded['data'] as List).length, 20000);
    });

    test('reports a large body that is not JSON as FormatException', () async {
      final bad = utf8.encode('<html>${'x' * (kIsolateJsonThreshold + 10)}');
      await expectLater(
        decodeJsonBytesOffThread(bad),
        throwsA(isA<FormatException>()),
      );
    });
  });
}
