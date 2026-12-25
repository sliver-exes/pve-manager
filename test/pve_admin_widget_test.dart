import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/core/theme/accent_choice.dart';
import 'package:pve_manager/data/models/guest_snapshot.dart';
import 'package:pve_manager/data/models/node_task.dart';
import 'package:pve_manager/data/models/proxmox_auth_mode.dart';
import 'package:pve_manager/data/models/pve_admin.dart';
import 'package:pve_manager/data/models/pve_resource.dart';
import 'package:pve_manager/data/models/pve_storage.dart';
import 'package:pve_manager/data/services/proxmox_client.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';
import 'package:pve_manager/ui/theme.dart';
import 'package:pve_manager/view/dashboard/widgets/guest_panel.dart';
import 'package:pve_manager/view/guest/guest_admin_actions.dart';
import 'package:pve_manager/view/guest/guest_config_screen.dart';
import 'package:pve_manager/view/guest/guest_snapshots_screen.dart';
import 'package:pve_manager/view/node/task_log_screen.dart';

/// A ProxmoxClient that never touches the network: every call is recorded
/// and answered from the fields below.
class FakeClient extends ProxmoxClient {
  FakeClient()
    : super(
        origin: 'http://127.0.0.1:1',
        username: 'root',
        password: '',
        authMode: ProxmoxAuthMode.apiToken,
        apiTokenId: 'root@pam!t',
        apiTokenSecret: 's',
      );

  final calls = <String>[];
  List<PveNodeStorage> storages = [
    const PveNodeStorage(storage: 'local', type: 'dir', content: ['backup']),
  ];
  List<PveStorageContent> contents = [];
  String? failStorage;
  String? failBackups;
  List<TaskLogLine> log = const [
    TaskLogLine(number: 1, text: 'starting backup'),
    TaskLogLine(number: 2, text: 'transferred 50%'),
  ];
  var taskRunning = true;

  @override
  Future<List<PveNodeStorage>> getNodeStorages(
    String node, {
    String? content,
  }) async {
    calls.add('storages:$content');
    return storages;
  }

  @override
  Future<List<PveStorageContent>> getNodeStorageContent(
    String node,
    String storage, {
    String? content,
  }) async {
    calls.add('content:$storage:$content');
    if (storage == failStorage) {
      throw StateError('storage offline');
    }
    return contents;
  }

  @override
  Future<List<PveStorageContent>> getBackupVolumes(
    String node,
    String storage, {
    int? vmid,
  }) async {
    calls.add('backups:$storage:$vmid');
    if (storage == failBackups) {
      throw StateError('backups offline');
    }
    return contents;
  }

  @override
  Future<List<TaskLogLine>> getTaskLog(
    String node,
    String upid, {
    int start = 0,
    int limit = 500,
  }) async => log.skip(start).take(limit).toList();

  @override
  Future<TaskStatus> getTaskStatus(String node, String upid) async =>
      TaskStatus(status: taskRunning ? 'running' : 'stopped');

  @override
  Future<void> stopTask(String node, String upid) async {
    calls.add('stop:$upid');
    taskRunning = false;
  }

  @override
  Future<List<GuestSnapshotEntry>> getGuestSnapshots(
    PveResource guest,
  ) async => [
    GuestSnapshotEntry.fromJson(const {'name': 'one', 'description': 'first'}),
  ];

  @override
  Future<void> updateSnapshotDescription(
    PveResource guest,
    String name,
    String description,
  ) async {
    calls.add('desc:$name:$description');
  }
}

PveResource _guest(
  String name, {
  int vmid = 100,
  String status = 'running',
  String? pool,
  String node = 'pve1',
}) => PveResource(
  id: 'qemu/$vmid',
  type: 'qemu',
  name: name,
  node: node,
  status: status,
  vmid: vmid,
  cpu: 0,
  memoryUsed: 0,
  memoryTotal: 0,
  diskUsed: 0,
  diskTotal: 0,
  pool: pool,
);

Widget _host(Widget home) => MaterialApp(
  theme: buildBTheme(
    brightness: Brightness.dark,
    accent: AccentChoice.crimson.color,
  ),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('en'),
  home: home,
);

void main() {
  group('filterGuests', () {
    final guests = [
      _guest('web', pool: 'prod'),
      _guest('db', vmid: 101, status: 'stopped', pool: 'prod'),
      _guest('test-box', vmid: 202, node: 'pve2'),
    ];

    test('matches name, vmid and node', () {
      expect(filterGuests(guests, query: 'WEB').map((g) => g.name), ['web']);
      expect(filterGuests(guests, query: '202').map((g) => g.name), [
        'test-box',
      ]);
      expect(filterGuests(guests, query: 'pve2').length, 1);
      expect(filterGuests(guests, query: '  ').length, 3);
    });

    test('filters by status and pool', () {
      expect(
        filterGuests(
          guests,
          status: GuestStatusFilter.stopped,
        ).map((g) => g.name),
        ['db'],
      );
      expect(filterGuests(guests, pool: 'prod').length, 2);
      expect(
        filterGuests(
          guests,
          pool: 'prod',
          status: GuestStatusFilter.running,
        ).map((g) => g.name),
        ['web'],
      );
    });
  });

  testWidgets('guest panel searches and filters by pool', (tester) async {
    final guests = [
      _guest('web', pool: 'prod'),
      _guest('db', vmid: 101, status: 'stopped', pool: 'prod'),
      _guest('lab', vmid: 202),
    ];
    await tester.pumpWidget(
      _host(
        Scaffold(
          body: CustomScrollView(
            slivers: [GuestPanel(guests: guests, onSelect: (_) {})],
          ),
        ),
      ),
    );
    expect(find.text('web'), findsOneWidget);
    expect(find.text('lab'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('guestSearchField')), 'la');
    await tester.pump(kGuestSearchDebounce);
    await tester.pumpAndSettle();
    expect(find.text('lab'), findsOneWidget);
    expect(find.text('web'), findsNothing);

    await tester.enterText(find.byKey(const Key('guestSearchField')), 'zzz');
    await tester.pump(kGuestSearchDebounce);
    await tester.pumpAndSettle();
    expect(find.text('Nothing matches the filter.'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('guestSearchField')), '');
    await tester.pump(kGuestSearchDebounce);
    await tester.tap(find.byKey(const Key('guestFilterButton')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('guestPoolChip-prod')));
    await tester.pumpAndSettle();
    expect(find.text('web'), findsOneWidget);
    expect(find.text('db'), findsOneWidget);
    expect(find.text('lab'), findsNothing);

    await tester.tap(find.byKey(const Key('guestStatusChip-running')));
    await tester.pumpAndSettle();
    expect(find.text('web'), findsOneWidget);
    expect(find.text('db'), findsNothing);
  });

  testWidgets('delete needs the typed VMID', (tester) async {
    final client = FakeClient();
    bool? result;
    await tester.pumpWidget(
      _host(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async =>
                result = await startDeleteFlow(context, client, _guest('web')),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    FilledButton button() => tester.widget<FilledButton>(
      find.byKey(const Key('typeToConfirmButton')),
    );
    expect(find.text('Delete web?'), findsOneWidget);
    expect(button().onPressed, isNull);

    // The two options of the Proxmox web UI, both off by default.
    bool checked(String key) =>
        tester.widget<CheckboxListTile>(find.byKey(Key(key))).value!;
    expect(find.text('Purge from job configurations'), findsOneWidget);
    expect(
      find.text('Destroy unreferenced disks owned by guest'),
      findsOneWidget,
    );
    expect(checked('deletePurgeCheck'), isFalse);
    expect(checked('deleteDestroyUnreferencedCheck'), isFalse);
    await tester.tap(find.byKey(const Key('deletePurgeCheck')));
    await tester.pumpAndSettle();
    expect(checked('deletePurgeCheck'), isTrue);
    expect(checked('deleteDestroyUnreferencedCheck'), isFalse);
    await tester.enterText(find.byKey(const Key('typeToConfirmField')), '10');
    await tester.pumpAndSettle();
    expect(button().onPressed, isNull);
    await tester.enterText(find.byKey(const Key('typeToConfirmField')), '100');
    await tester.pumpAndSettle();
    expect(button().onPressed, isNotNull);

    // Cancelling must not delete anything.
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(result, isFalse);
  });

  testWidgets('backup dialog returns storage, mode and compression', (
    tester,
  ) async {
    final client = FakeClient();
    BackupRequest? request;
    await tester.pumpWidget(
      _host(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async => request = await showDialog<BackupRequest>(
              context: context,
              builder: (_) =>
                  BackupDialog(client: client, guest: _guest('web')),
            ),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(client.calls, contains('storages:backup'));
    await tester.tap(find.byKey(const Key('backupStartButton')));
    await tester.pumpAndSettle();
    expect(request?.storage, 'local');
    expect(request?.mode, BackupMode.snapshot);
    expect(request?.compress, BackupCompress.zstd);
  });

  testWidgets('backup dialog explains when no storage takes backups', (
    tester,
  ) async {
    final client = FakeClient()..storages = [];
    await tester.pumpWidget(
      _host(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => BackupDialog(client: client, guest: _guest('w')),
            ),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(
      find.text('No storage on this node accepts backups.'),
      findsOneWidget,
    );
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('backupStartButton')))
          .onPressed,
      isNull,
    );
  });

  testWidgets('restore needs a backup and the typed VMID', (tester) async {
    final client = FakeClient()
      ..contents = [
        const PveStorageContent(
          volumeId: 'local:backup/vzdump-qemu-100-2026.vma.zst',
          contentType: 'backup',
          format: 'vma.zst',
          size: 1024,
          used: 0,
          vmid: 100,
          createdAt: 1700000000,
        ),
      ];
    String? picked;
    await tester.pumpWidget(
      _host(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async => picked = await showDialog<String>(
              context: context,
              builder: (_) =>
                  RestoreDialog(client: client, guest: _guest('web')),
            ),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    FilledButton button() => tester.widget<FilledButton>(
      find.byKey(const Key('restoreConfirmButton')),
    );
    expect(button().onPressed, isNull);
    await tester.enterText(find.byKey(const Key('typeToConfirmField')), '100');
    await tester.pumpAndSettle();
    expect(button().onPressed, isNotNull);
    await tester.tap(find.byKey(const Key('restoreConfirmButton')));
    await tester.pumpAndSettle();
    expect(picked, 'local:backup/vzdump-qemu-100-2026.vma.zst');
  });

  testWidgets('restore keeps the storage picker when the backup list fails', (
    tester,
  ) async {
    final client = FakeClient()..failBackups = 'local';
    await tester.pumpWidget(
      _host(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) =>
                  RestoreDialog(client: client, guest: _guest('web')),
            ),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('restoreStorageField')), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byKey(const Key('typeToConfirmField')), findsOneWidget);
  });

  testWidgets('task log shows lines and stops a running task', (tester) async {
    final client = FakeClient();
    await tester.pumpWidget(
      _host(
        TaskLogScreen(
          client: client,
          node: 'pve1',
          refreshInterval: const Duration(hours: 1),
          task: const NodeTask(
            upid: 'UPID:pve1:1',
            node: 'pve1',
            type: 'vzdump',
            user: 'root@pam',
            status: 'running',
            startTime: 1700000000,
            endTime: 0,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('starting backup'), findsOneWidget);
    expect(find.text('transferred 50%'), findsOneWidget);

    await tester.tap(find.byKey(const Key('taskStopButton')));
    await tester.pumpAndSettle();
    expect(find.text('Stop this task?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('taskStopConfirmButton')));
    await tester.pumpAndSettle();
    expect(client.calls, contains('stop:UPID:pve1:1'));
    // Stopped now: the stop button is gone.
    expect(find.byKey(const Key('taskStopButton')), findsNothing);
  });

  testWidgets('snapshot description can be edited', (tester) async {
    final client = FakeClient();
    await tester.pumpWidget(
      _host(
        GuestSnapshotsScreen(
          client: client,
          guest: _guest('web'),
          pollInterval: const Duration(milliseconds: 5),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit description'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('snapshotEditDescriptionField')),
      'updated text',
    );
    await tester.tap(find.byKey(const Key('snapshotEditDescriptionSave')));
    await tester.pumpAndSettle();
    expect(client.calls, contains('desc:one:updated text'));
    expect(find.text('Description saved'), findsOneWidget);
  });

  testWidgets('resize dialog rejects a bad size', (tester) async {
    final client = FakeClient();
    await tester.pumpWidget(
      _host(
        Builder(
          builder: (context) => TextButton(
            onPressed: () =>
                startResizeFlow(context, client, _guest('web'), 'scsi0'),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('resizeSizeField')), 'big');
    await tester.tap(find.byKey(const Key('resizeConfirmButton')));
    await tester.pumpAndSettle();
    expect(find.text('Enter a size such as +10G.'), findsOneWidget);
  });

  testWidgets('mount ISO still lists the reachable storages', (tester) async {
    final client = FakeClient()
      ..storages = const [
        PveNodeStorage(storage: 'local', type: 'dir', content: ['iso']),
        PveNodeStorage(storage: 'cifs', type: 'cifs', content: ['iso']),
      ]
      ..failStorage = 'cifs'
      ..contents = const [
        PveStorageContent(
          volumeId: 'local:iso/debian.iso',
          contentType: 'iso',
          format: 'iso',
          size: 1,
          used: 0,
        ),
      ];
    await tester.pumpWidget(
      _host(
        Builder(
          builder: (context) => TextButton(
            onPressed: () =>
                startMountIsoFlow(context, client, _guest('w'), 'ide2'),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('isoField')), findsOneWidget);
    expect(find.text('local:iso/debian.iso'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('isoConfirmButton')))
          .onPressed,
      isNotNull,
    );
  });

  group('memory dialog balloon value', () {
    String? balloon({
      Map<String, String> original = const {'memory': '4096'},
      String memory = '4096',
      String minimum = '4096',
      bool ballooning = true,
      bool edited = false,
    }) => memoryBalloonValue(
      original: original,
      memory: memory,
      minimumMemory: minimum,
      ballooning: ballooning,
      edited: edited,
    );

    test('no balloon key and an untouched minimum sends nothing', () {
      expect(balloon(), isNull);
      expect(balloon(memory: '2048'), isNull);
    });

    test('an existing minimum is capped when memory is lowered', () {
      expect(
        balloon(
          original: const {'memory': '4096', 'balloon': '3072'},
          memory: '2048',
          minimum: '3072',
        ),
        '2048',
      );
    });

    test('an edited minimum is sent, capped at the memory size', () {
      expect(balloon(minimum: '1024', edited: true), '1024');
      expect(balloon(memory: '2048', minimum: '3000', edited: true), '2048');
    });

    test('turning the device off sends 0', () {
      expect(balloon(ballooning: false, edited: true), '0');
    });
  });

  testWidgets('eject asks for confirmation', (tester) async {
    final client = FakeClient();
    bool? done;
    await tester.pumpWidget(
      _host(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async => done = await startEjectIsoFlow(
              context,
              client,
              _guest('w'),
              'ide2',
            ),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(find.text('Eject the medium from ide2?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(done, isFalse);
  });
}
