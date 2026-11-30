import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/data/models/guest_action.dart';
import 'package:pve_manager/data/models/pve_admin.dart';
import 'package:pve_manager/data/services/proxmox_api_exception.dart';

import 'support/pve_fixture.dart';

const _api = '/api2/json';

void main() {
  setUpAll(() => HttpOverrides.global = null);

  group('backup and restore', () {
    test('vzdump posts vmid, storage, mode and compress', () async {
      final (client, calls) = await fixture((_) async => (200, 'UPID:bk'));
      final upid = await client.backupGuest(
        guest('qemu'),
        storage: 'pbs1',
        mode: BackupMode.stop,
        compress: BackupCompress.gzip,
      );
      expect(upid, 'UPID:bk');
      expect(calls.single.method, 'POST');
      expect(calls.single.path, '$_api/nodes/pve1/vzdump');
      expect(calls.single.body, {
        'vmid': '101',
        'storage': 'pbs1',
        'mode': 'stop',
        'compress': 'gzip',
      });
    });

    test('compress none is sent as 0', () async {
      final (client, calls) = await fixture((_) async => (200, 'UPID:bk'));
      await client.backupGuest(
        guest('lxc'),
        storage: 's',
        compress: BackupCompress.none,
      );
      expect(calls.single.body['compress'], '0');
      expect(calls.single.body['mode'], 'snapshot');
    });

    test('lists backup storages and filters volumes by vmid', () async {
      final (client, calls) = await fixture((call) async {
        if (call.path.endsWith('/storage')) {
          return (
            200,
            [
              {'storage': 'local', 'type': 'dir', 'content': 'backup,iso'},
            ],
          );
        }
        return (
          200,
          [
            {
              'volid': 'local:backup/vzdump-qemu-101-2026.vma.zst',
              'content': 'backup',
              'vmid': 101,
              'size': 10,
            },
            {
              'volid': 'local:backup/vzdump-qemu-102-2026.vma.zst',
              'content': 'backup',
              'vmid': 102,
              'size': 10,
            },
          ],
        );
      });
      final storages = await client.getNodeStorages('pve1', content: 'backup');
      expect(storages.single.storage, 'local');
      expect(storages.single.content, ['backup', 'iso']);
      expect(calls.single.query, {'content': 'backup', 'enabled': '1'});

      final volumes = await client.getBackupVolumes('pve1', 'local', vmid: 101);
      expect(volumes.length, 1);
      expect(volumes.single.volumeId, contains('-101-'));
      expect(calls.last.path, '$_api/nodes/pve1/storage/local/content');
      expect(calls.last.query, {'content': 'backup'});
    });

    test('restore of a VM posts archive to /qemu', () async {
      final (client, calls) = await fixture((_) async => (200, 'UPID:rs'));
      await client.restoreBackup(
        node: 'pve1',
        type: 'qemu',
        vmid: 101,
        volumeId: 'local:backup/vzdump-qemu-101.vma.zst',
        storage: 'local-lvm',
        force: true,
      );
      expect(calls.single.method, 'POST');
      expect(calls.single.path, '$_api/nodes/pve1/qemu');
      expect(calls.single.body, {
        'vmid': '101',
        'archive': 'local:backup/vzdump-qemu-101.vma.zst',
        'storage': 'local-lvm',
        'force': '1',
      });
    });

    test('restore of a container posts ostemplate and restore=1', () async {
      final (client, calls) = await fixture((_) async => (200, 'UPID:rs'));
      await client.restoreBackup(
        node: 'pve1',
        type: 'lxc',
        vmid: 101,
        volumeId: 'local:backup/vzdump-lxc-101.tar.zst',
      );
      expect(calls.single.path, '$_api/nodes/pve1/lxc');
      expect(calls.single.body, {
        'vmid': '101',
        'ostemplate': 'local:backup/vzdump-lxc-101.tar.zst',
        'restore': '1',
      });
    });

    test('restore rejects other resource types', () async {
      final (client, calls) = await fixture((_) async => (200, 'x'));
      await expectLater(
        client.restoreBackup(
          node: 'pve1',
          type: 'storage',
          vmid: 1,
          volumeId: 'v',
        ),
        throwsA(isA<ProxmoxApiException>()),
      );
      expect(calls, isEmpty);
    });
  });

  group('tasks', () {
    test('reads the log with start and limit', () async {
      final (client, calls) = await fixture(
        (_) async => (
          200,
          [
            {'n': 1, 't': 'starting'},
            {'n': 2, 't': 'TASK OK'},
          ],
        ),
      );
      final lines = await client.getTaskLog('pve1', 'UPID:x', limit: 50);
      expect(lines.map((l) => l.text), ['starting', 'TASK OK']);
      expect(lines.last.number, 2);
      expect(calls.single.path, '$_api/nodes/pve1/tasks/UPID:x/log');
      expect(calls.single.query, {'start': '0', 'limit': '50'});
    });

    test('stop sends DELETE on the task', () async {
      final (client, calls) = await fixture((_) async => (200, null));
      await client.stopTask('pve1', 'UPID:x');
      expect(calls.single.method, 'DELETE');
      expect(calls.single.path, '$_api/nodes/pve1/tasks/UPID:x');
    });
  });

  group('guest power', () {
    test('suspend, resume and reset hit the status endpoints', () async {
      final (client, calls) = await fixture((_) async => (200, null));
      for (final action in [
        GuestAction.suspend,
        GuestAction.resume,
        GuestAction.reset,
      ]) {
        await client.executeGuestAction(guest('qemu'), action);
      }
      expect(calls.map((c) => c.path).toList(), [
        '$_api/nodes/pve1/qemu/101/status/suspend',
        '$_api/nodes/pve1/qemu/101/status/resume',
        '$_api/nodes/pve1/qemu/101/status/reset',
      ]);
      expect(calls.every((c) => c.method == 'POST'), isTrue);
    });

    test('containers refuse VM-only actions without a request', () async {
      final (client, calls) = await fixture((_) async => (200, null));
      await expectLater(
        client.executeGuestAction(guest('lxc'), GuestAction.reset),
        throwsA(isA<ProxmoxApiException>()),
      );
      expect(calls, isEmpty);
      expect(GuestAction.reset.isAvailableFor('lxc'), isFalse);
      expect(GuestAction.reboot.isAvailableFor('lxc'), isTrue);
      expect(GuestAction.reset.needsConfirm, isTrue);
      expect(GuestAction.start.needsConfirm, isFalse);
    });
  });

  group('delete guest', () {
    test('DELETE sends no options by default', () async {
      final (client, calls) = await fixture((_) async => (200, 'UPID:del'));
      expect(await client.deleteGuest(guest('qemu')), 'UPID:del');
      expect(calls.single.method, 'DELETE');
      expect(calls.single.path, '$_api/nodes/pve1/qemu/101');
      expect(calls.single.query, isEmpty);
    });

    test('DELETE with purge and destroy-unreferenced-disks', () async {
      final (client, calls) = await fixture((_) async => (200, 'UPID:del'));
      expect(
        await client.deleteGuest(
          guest('qemu'),
          purge: true,
          destroyUnreferenced: true,
        ),
        'UPID:del',
      );
      expect(calls.single.method, 'DELETE');
      expect(calls.single.path, '$_api/nodes/pve1/qemu/101');
      expect(calls.single.query, {
        'purge': '1',
        'destroy-unreferenced-disks': '1',
      });
    });

    test('container delete uses the lxc path', () async {
      final (client, calls) = await fixture((_) async => (200, 'UPID:del'));
      await client.deleteGuest(guest('lxc'));
      expect(calls.single.path, '$_api/nodes/pve1/lxc/101');
    });
  });

  group('snapshots', () {
    test('description edit PUTs snapshot config', () async {
      final (client, calls) = await fixture((_) async => (200, null));
      await client.updateSnapshotDescription(guest('qemu'), 'snap1', 'new');
      expect(calls.single.method, 'PUT');
      expect(calls.single.path, '$_api/nodes/pve1/qemu/101/snapshot/snap1/config');
      expect(calls.single.body, {'description': 'new'});
    });

    test('bad names never reach the server', () async {
      final (client, calls) = await fixture((_) async => (200, null));
      await expectLater(
        client.updateSnapshotDescription(guest('qemu'), '../x', 'd'),
        throwsFormatException,
      );
      expect(calls, isEmpty);
    });
  });

  group('disks', () {
    test('resize PUTs disk and size', () async {
      final (client, calls) = await fixture((_) async => (200, null));
      await client.resizeGuestDisk(guest('qemu'), disk: 'scsi0', size: '+10G');
      expect(calls.single.method, 'PUT');
      expect(calls.single.path, '$_api/nodes/pve1/qemu/101/resize');
      expect(calls.single.body, {'disk': 'scsi0', 'size': '+10G'});
    });

    test('resize of a container rootfs uses the lxc path', () async {
      final (client, calls) = await fixture((_) async => (200, null));
      await client.resizeGuestDisk(guest('lxc'), disk: 'rootfs', size: '8G');
      expect(calls.single.path, '$_api/nodes/pve1/lxc/101/resize');
    });

    test('resize validates disk and size', () async {
      final (client, calls) = await fixture((_) async => (200, null));
      await expectLater(
        client.resizeGuestDisk(guest('qemu'), disk: 'net0', size: '+1G'),
        throwsFormatException,
      );
      await expectLater(
        client.resizeGuestDisk(guest('qemu'), disk: 'scsi0', size: 'lots'),
        throwsFormatException,
      );
      expect(calls, isEmpty);
      expect(isValidDiskSize('+10G'), isTrue);
      expect(isValidDiskSize('512M'), isTrue);
      expect(isValidDiskSize('-1G'), isFalse);
    });

    test('VM move uses move_disk with disk', () async {
      final (client, calls) = await fixture((_) async => (200, 'UPID:mv'));
      await client.moveGuestDisk(
        guest('qemu'),
        disk: 'scsi0',
        storage: 'ssd',
        deleteSource: false,
      );
      expect(calls.single.method, 'POST');
      expect(calls.single.path, '$_api/nodes/pve1/qemu/101/move_disk');
      expect(calls.single.body, {
        'disk': 'scsi0',
        'storage': 'ssd',
        'delete': '0',
      });
    });

    test('container move uses move_volume with volume', () async {
      final (client, calls) = await fixture((_) async => (200, 'UPID:mv'));
      await client.moveGuestDisk(guest('lxc'), disk: 'rootfs', storage: 'ssd');
      expect(calls.single.path, '$_api/nodes/pve1/lxc/101/move_volume');
      expect(calls.single.body, {
        'volume': 'rootfs',
        'storage': 'ssd',
        'delete': '1',
      });
    });

    test('mount and eject ISO update the cdrom slot', () async {
      final (client, calls) = await fixture((_) async => (200, null));
      await client.mountIso(
        guest('qemu'),
        slot: 'ide2',
        volumeId: 'local:iso/debian.iso',
      );
      await client.ejectIso(guest('qemu'), slot: 'ide2');
      expect(calls[0].method, 'PUT');
      expect(calls[0].path, '$_api/nodes/pve1/qemu/101/config');
      expect(calls[0].body, {'ide2': 'local:iso/debian.iso,media=cdrom'});
      expect(calls[1].body, {'ide2': 'none,media=cdrom'});
    });

    test('ISO actions are VM-only', () async {
      final (client, calls) = await fixture((_) async => (200, null));
      await expectLater(
        client.mountIso(guest('lxc'), slot: 'ide2', volumeId: 'x'),
        throwsFormatException,
      );
      await expectLater(
        client.ejectIso(guest('qemu'), slot: 'net0'),
        throwsFormatException,
      );
      expect(calls, isEmpty);
    });
  });

  group('pool field', () {
    test('is read from cluster resources and survives the cache', () {
      final json = {'type': 'qemu', 'vmid': 5, 'pool': 'prod', 'status': 'running'};
      final r = guestFromJson(json);
      expect(r.pool, 'prod');
      expect(guestFromCache(r).pool, 'prod');
      expect(guestFromJson({'type': 'qemu', 'vmid': 6}).pool, isNull);
    });
  });
}
