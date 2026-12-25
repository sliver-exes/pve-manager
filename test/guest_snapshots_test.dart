import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/core/theme/accent_choice.dart';
import 'package:pve_manager/data/models/guest_snapshot.dart';
import 'package:pve_manager/data/models/proxmox_auth_mode.dart';
import 'package:pve_manager/data/models/pve_resource.dart';
import 'package:pve_manager/data/services/proxmox_api_exception.dart';
import 'package:pve_manager/data/services/proxmox_client.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';
import 'package:pve_manager/ui/theme.dart';
import 'package:pve_manager/ui/widgets/b_button.dart';
import 'package:pve_manager/view/guest/guest_snapshots_screen.dart';

class _RealHttp extends HttpOverrides {}

class Call {
  Call(this.method, this.path, this.body);

  final String method;
  final String path;
  final Map<String, String> body;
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
    _RealHttp(),
  );
  addTearDown(client.close);
  return (client, calls);
}

PveResource guest(String type) => PveResource(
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
);

void main() {
  // The test binding blocks real sockets; these tests talk to a local server.
  setUpAll(() => HttpOverrides.global = null);

  group('name validation', () {
    test('accepts valid names', () {
      for (final n in ['ab', 'a1', 'Snap_1', 'before-upgrade', 'a' * 40]) {
        expect(isValidSnapshotName(n), isTrue, reason: n);
      }
    });

    test('rejects invalid names', () {
      for (final n in [
        '',
        'a',
        '1abc',
        '-abc',
        '_abc',
        'has space',
        'dot.name',
        'slash/name',
        'a' * 41,
        'ab\n',
        'current ',
      ]) {
        expect(isValidSnapshotName(n), isFalse, reason: n);
      }
    });
  });

  group('API', () {
    test('lists snapshots from the right path and parses entries', () async {
      final (client, calls) = await fixture((call) async {
        return (
          200,
          [
            {
              'name': 'one',
              'description': 'first',
              'snaptime': 1700000000,
              'vmstate': 1,
            },
            {'name': 'two', 'parent': 'one', 'snaptime': 1700000100},
            {
              'name': 'current',
              'parent': 'two',
              'description': 'You are here!',
            },
          ],
        );
      });
      final entries = await client.getGuestSnapshots(guest('qemu'));
      expect(calls.single.method, 'GET');
      expect(calls.single.path, '/api2/json/nodes/pve1/qemu/101/snapshot');
      expect(entries.length, 3);
      expect(entries[0].hasRam, isTrue);
      expect(entries[0].isCurrent, isFalse);
      expect(entries[1].parent, 'one');
      expect(entries[2].isCurrent, isTrue);
      expect(entries[2].snapTime, isNull);
    });

    test('create (qemu) sends snapname, description and vmstate', () async {
      final (client, calls) = await fixture((_) async => (200, 'UPID:a'));
      final upid = await client.createGuestSnapshot(
        guest('qemu'),
        name: 'pre-update',
        description: '  before upgrade ',
        includeRam: true,
      );
      expect(upid, 'UPID:a');
      expect(calls.single.method, 'POST');
      expect(calls.single.path, '/api2/json/nodes/pve1/qemu/101/snapshot');
      expect(calls.single.body, {
        'snapname': 'pre-update',
        'description': 'before upgrade',
        'vmstate': '1',
      });
    });

    test(
      'create (lxc) never sends vmstate; empty description omitted',
      () async {
        final (client, calls) = await fixture((_) async => (200, 'UPID:b'));
        await client.createGuestSnapshot(
          guest('lxc'),
          name: 'snap1',
          includeRam: true,
        );
        expect(calls.single.path, '/api2/json/nodes/pve1/lxc/101/snapshot');
        expect(calls.single.body, {'snapname': 'snap1'});
      },
    );

    test('create without RAM omits vmstate', () async {
      final (client, calls) = await fixture((_) async => (200, 'UPID:c'));
      await client.createGuestSnapshot(guest('qemu'), name: 'snap1');
      expect(calls.single.body.containsKey('vmstate'), isFalse);
    });

    test('invalid names never reach the server', () async {
      final (client, calls) = await fixture((_) async => (200, 'UPID:x'));
      await expectLater(
        client.createGuestSnapshot(guest('qemu'), name: '1bad'),
        throwsFormatException,
      );
      await expectLater(
        client.rollbackGuestSnapshot(guest('qemu'), '../x'),
        throwsFormatException,
      );
      await expectLater(
        client.deleteGuestSnapshot(guest('qemu'), 'a/b'),
        throwsFormatException,
      );
      expect(calls, isEmpty);
    });

    test('rollback POSTs to .../rollback', () async {
      final (client, calls) = await fixture((_) async => (200, 'UPID:r'));
      expect(
        await client.rollbackGuestSnapshot(guest('lxc'), 'snap1'),
        'UPID:r',
      );
      expect(calls.single.method, 'POST');
      expect(
        calls.single.path,
        '/api2/json/nodes/pve1/lxc/101/snapshot/snap1/rollback',
      );
    });

    test('delete uses DELETE on the snapshot path', () async {
      final (client, calls) = await fixture((_) async => (200, 'UPID:d'));
      expect(
        await client.deleteGuestSnapshot(guest('qemu'), 'snap1'),
        'UPID:d',
      );
      expect(calls.single.method, 'DELETE');
      expect(
        calls.single.path,
        '/api2/json/nodes/pve1/qemu/101/snapshot/snap1',
      );
    });

    test('task status and polling until the task stops', () async {
      var polls = 0;
      final (client, calls) = await fixture((call) async {
        polls++;
        return polls < 3
            ? (200, {'status': 'running'})
            : (200, {'status': 'stopped', 'exitstatus': 'OK'});
      });
      final seen = <String>[];
      final status = await client.waitForTask(
        'pve1',
        'UPID:pve1:0001:x:qmsnapshot:101:root@pam:',
        interval: const Duration(milliseconds: 5),
        onStatus: (s) => seen.add(s.status),
      );
      expect(status.isOk, isTrue);
      expect(seen, ['running', 'running', 'stopped']);
      expect(calls.first.method, 'GET');
      expect(
        calls.first.path,
        '/api2/json/nodes/pve1/tasks/UPID:pve1:0001:x:qmsnapshot:101:root@pam:/status',
      );
    });

    test(
      'polling survives transient errors but not a lost permission',
      () async {
        var polls = 0;
        final (client, _) = await fixture((_) async {
          polls++;
          return polls <= 2
              ? (500, 'blip')
              : (200, {'status': 'stopped', 'exitstatus': 'OK'});
        });
        final status = await client.waitForTask(
          'pve1',
          'UPID:r',
          interval: const Duration(milliseconds: 5),
        );
        expect(status.isOk, isTrue);
        expect(polls, 3);

        var denied = 0;
        final (forbidden, _) = await fixture((_) async {
          denied++;
          return (403, 'Permission check failed');
        });
        await expectLater(
          forbidden.waitForTask(
            'pve1',
            'UPID:d',
            interval: const Duration(milliseconds: 5),
          ),
          throwsA(isA<ProxmoxApiException>()),
        );
        expect(denied, 1);
      },
    );

    test(
      'failed task reports the exit status; timeout returns running',
      () async {
        final (client, _) = await fixture(
          (_) async =>
              (200, {'status': 'stopped', 'exitstatus': 'ERROR: boom'}),
        );
        final failed = await client.waitForTask('pve1', 'UPID:f');
        expect(failed.isOk, isFalse);
        expect(failed.exitStatus, 'ERROR: boom');

        final (slow, _) = await fixture(
          (_) async => (200, {'status': 'running'}),
        );
        final running = await slow.waitForTask(
          'pve1',
          'UPID:s',
          interval: const Duration(milliseconds: 5),
          timeout: const Duration(milliseconds: 20),
        );
        expect(running.isRunning, isTrue);
      },
    );

    test('polling survives a few failed status calls in a row', () async {
      var polls = 0;
      final (client, _) = await fixture((_) async {
        polls++;
        return polls <= 2
            ? (500, 'boom')
            : (200, {'status': 'stopped', 'exitstatus': 'OK'});
      });
      final status = await client.waitForTask(
        'pve1',
        'UPID:r',
        interval: const Duration(milliseconds: 5),
      );
      expect(status.isOk, isTrue);
      expect(polls, 3);
    });

    test('polling gives up after four failed status calls', () async {
      var polls = 0;
      final (client, _) = await fixture((_) async {
        polls++;
        return (500, 'boom');
      });
      await expectLater(
        client.waitForTask(
          'pve1',
          'UPID:r',
          interval: const Duration(milliseconds: 5),
        ),
        throwsA(isA<ProxmoxApiException>()),
      );
      expect(polls, 4);
    });

    test('a task that ends with warnings counts as done', () {
      expect(
        const TaskStatus(status: 'stopped', exitStatus: 'WARNINGS: 1').isOk,
        isTrue,
      );
      expect(
        const TaskStatus(status: 'running', exitStatus: 'WARNINGS: 1').isOk,
        isFalse,
      );
    });

    test('a 403 is recognised as a permission error', () async {
      final (client, _) = await fixture(
        (_) async => (403, 'Permission check failed (/vms/101, VM.Snapshot)'),
      );
      try {
        await client.createGuestSnapshot(guest('qemu'), name: 'snap1');
        fail('expected an exception');
      } on ProxmoxApiException catch (e) {
        expect(isPermissionError(e), isTrue);
      }
      expect(isPermissionError(StateError('x')), isFalse);
    });
  });

  group('screen', () {
    Widget host(ProxmoxClient client) => MaterialApp(
      theme: buildBTheme(
        brightness: Brightness.dark,
        accent: AccentChoice.crimson.color,
      ),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: GuestSnapshotsScreen(
        client: client,
        guest: guest('qemu'),
        pollInterval: const Duration(milliseconds: 5),
      ),
    );

    testWidgets('lists snapshots and shows "You are here"', (tester) async {
      final (client, _) = (await tester.runAsync(
        () => fixture(
          (_) async => (
            200,
            [
              {'name': 'one', 'description': 'first', 'snaptime': 1700000000},
              {'name': 'current', 'parent': 'one'},
            ],
          ),
        ),
      ))!;
      await tester.runAsync(() async {
        await tester.pumpWidget(host(client));
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pump();
      expect(find.text('one'), findsOneWidget);
      expect(find.text('You are here'), findsOneWidget);
    });

    testWidgets('rollback needs the typed name, then runs the task', (
      tester,
    ) async {
      final (client, calls) = (await tester.runAsync(
        () => fixture((call) async {
          if (call.method == 'GET' && call.path.endsWith('/snapshot')) {
            return (
              200,
              [
                {'name': 'one', 'snaptime': 1700000000},
              ],
            );
          }
          if (call.path.endsWith('/rollback')) {
            return (200, 'UPID:r');
          }
          return (200, {'status': 'stopped', 'exitstatus': 'OK'});
        }),
      ))!;
      await tester.runAsync(() async {
        await tester.pumpWidget(host(client));
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pump();

      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Roll back'));
      await tester.pumpAndSettle();

      BButton button() => tester.widget<BButton>(
        find.byKey(const Key('rollbackConfirmButton')),
      );
      expect(find.textContaining('will be lost'), findsOneWidget);
      expect(button().onPressed, isNull);
      await tester.enterText(
        find.byKey(const Key('rollbackConfirmField')),
        'on',
      );
      await tester.pump();
      expect(button().onPressed, isNull);
      await tester.enterText(
        find.byKey(const Key('rollbackConfirmField')),
        'one',
      );
      await tester.pump();
      expect(button().onPressed, isNotNull);

      await tester.tap(find.byKey(const Key('rollbackConfirmButton')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.pump();
      // Let the follow-up list refresh finish before the test ends.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      await tester.pump();
      expect(find.text('Done'), findsOneWidget);
      expect(
        calls.any((c) => c.path.endsWith('/snapshot/one/rollback')),
        isTrue,
      );
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() async => client.close());
    });

    testWidgets('create dialog rejects an invalid name', (tester) async {
      final (client, calls) = (await tester.runAsync(
        () => fixture((_) async => (200, <Object>[])),
      ))!;
      await tester.runAsync(() async {
        await tester.pumpWidget(host(client));
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pump();
      await tester.tap(find.text('Create snapshot'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('snapshotNameField')),
        '1bad',
      );
      await tester.tap(find.text('Confirm'));
      await tester.pump();
      expect(find.textContaining('Start with a letter'), findsOneWidget);
      expect(calls.where((c) => c.method == 'POST'), isEmpty);
    });
  });
}
