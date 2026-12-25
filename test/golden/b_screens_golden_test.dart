// Goldens for the four screens of mockup B (servers, node, guest, tasks) at
// text scale 1.0 and 2.0, dark. Regenerate on purpose, never blindly:
//   flutter test --update-goldens test/golden/b_screens_golden_test.dart
// and compare the PNGs with the mockup before committing them.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/app/app_links.dart';
import 'package:pve_manager/core/theme/accent_choice.dart';
import 'package:pve_manager/data/models/guest_rrd_point.dart';
import 'package:pve_manager/data/models/node_rrd_point.dart';
import 'package:pve_manager/data/models/node_status.dart';
import 'package:pve_manager/data/models/node_task.dart';
import 'package:pve_manager/data/models/paged_result.dart';
import 'package:pve_manager/data/models/proxmox_auth_mode.dart';
import 'package:pve_manager/data/models/pve_node.dart';
import 'package:pve_manager/data/models/pve_resource.dart';
import 'package:pve_manager/data/models/pve_server_config.dart';
import 'package:pve_manager/data/repositories/server_repository.dart';
import 'package:pve_manager/data/services/proxmox_client.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';
import 'package:pve_manager/ui/theme.dart';
import 'package:pve_manager/view/guest/guest_detail_screen.dart';
import 'package:pve_manager/view/home/home_screen.dart';
import 'package:pve_manager/view/node/node_detail_screen.dart';
import 'package:pve_manager/view/node/node_tasks_logs_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _node = PveNode(
  name: 'pve-node1',
  status: 'online',
  cpu: 0.23,
  memoryUsed: 20828160000,
  memoryTotal: 33600000000,
);

const _vm = PveResource(
  id: 'qemu/104',
  type: 'qemu',
  name: 'gitea-runner',
  node: 'pve-node1',
  status: 'running',
  vmid: 104,
  cpu: 0.07,
  memoryUsed: 2254857830,
  memoryTotal: 4294967296,
  diskUsed: 8589934592,
  diskTotal: 34359738368,
);

class _FakeRepo implements ServerRepository {
  @override
  Future<List<PveServerConfig>> getServers() async => const [
    PveServerConfig(
      id: 1,
      name: 'homelab-cluster',
      origin: 'https://192.168.1.10:8006',
      username: 'root',
      password: 'x',
      realm: 'pam',
      ignoreCertificateErrors: false,
    ),
    PveServerConfig(
      id: 2,
      name: 'bom-edge-01',
      origin: 'https://bom-edge.corp.example:8006',
      username: 'root',
      password: 'x',
      realm: 'pam',
      ignoreCertificateErrors: false,
    ),
  ];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Client extends ProxmoxClient {
  _Client()
    : super(
        origin: 'http://127.0.0.1:1',
        username: 'root',
        password: '',
        authMode: ProxmoxAuthMode.apiToken,
        apiTokenId: 'root@pam!t',
        apiTokenSecret: 's',
      );

  @override
  void close() {}

  @override
  ProxmoxClient forkSession() => this;

  @override
  bool isNodeThermalStateStale(String node) => false;

  @override
  NodeThermalState? cachedNodeThermalState(String node) => null;

  @override
  Future<NodeStatus> getNodeStatus(String node) async =>
      NodeStatus.fromJson(<String, dynamic>{
        'cpu': 0.23,
        'uptime': 3560000,
        'loadavg': ['0.31', '0.28', '0.25'],
        'memory': {'used': 20828160000, 'total': 33600000000},
        'swap': {'used': 0, 'total': 8000000000},
        'rootfs': {'used': 41000000000, 'total': 108000000000},
        'pveversion': 'pve-manager/9.0.3/abc',
        'kversion': 'Linux 6.14.8-2-pve',
      });

  @override
  Future<List<NodeRrdPoint>> getNodeRrdData(
    String node, {
    String timeframe = 'hour',
  }) async => [
    for (var i = 0; i < 30; i++)
      NodeRrdPoint(
        time: 1700000000 + i * 60,
        cpu: 0.15 + 0.1 * ((i * 7) % 5) / 5,
        memoryUsed: 20000000000 + i * 30000000,
        memoryTotal: 33600000000,
        netIn: 1000.0 + i * 20,
        netOut: 400.0 + i * 5,
        diskRead: 0,
        diskWrite: 0,
      ),
  ];

  @override
  Future<List<GuestRrdPoint>> getGuestRrdData(
    PveResource guest, {
    String timeframe = 'hour',
  }) async => const [];

  @override
  Future<PveResource> getGuestCurrentStatus(PveResource guest) async => guest;

  @override
  Future<PagedResult<NodeTask>> getNodeTasks(
    String node, {
    int start = 0,
    int limit = 20,
    int? vmid,
  }) async => PagedResult<NodeTask>(
    items: [
      for (final (i, t) in ['vzdump', 'qmstart', 'qmstop', 'aptupdate'].indexed)
        NodeTask.fromJson({
          'upid': 'UPID:pve-node1:0001:000$i:65000000:$t:104:root@pam:',
          'type': t,
          'user': 'root@pam',
          'status': i == 0 ? 'backup failed' : 'OK',
          'starttime': 1700000000 + i * 600,
          'endtime': 1700000300 + i * 600,
        }),
    ],
    hasMore: false,
  );
}

void main() {
  setUp(
    () => SharedPreferences.setMockInitialValues({
      'hardware_probe_enabled': false,
    }),
  );

  final scenes = <String, Widget Function()>{
    'servers': () => HomeScreen(
      autoRefreshIntervalListenable: ValueNotifier(const Duration(hours: 1)),
      onAutoRefreshIntervalChanged: (_) {},
      repository: _FakeRepo(),
      linkInbox: AppLinkInbox(),
    ),
    'node': () => NodeDetailScreen(
      client: _Client(),
      node: _node,
      autoRefreshIntervalListenable: ValueNotifier(const Duration(hours: 1)),
    ),
    'guest': () => GuestDetailScreen(
      client: _Client(),
      guest: _vm,
      autoRefreshIntervalListenable: ValueNotifier(const Duration(hours: 1)),
    ),
    'tasks': () => NodeTasksLogsScreen(client: _Client(), node: _node),
  };

  for (final scale in [1.0, 2.0]) {
    scenes.forEach((name, build) {
      testWidgets('$name at text scale $scale', (t) async {
        t.view.physicalSize = const Size(360 * 3, 800 * 3);
        t.view.devicePixelRatio = 3;
        addTearDown(t.view.reset);
        final errors = <String>[];
        final previous = FlutterError.onError;
        FlutterError.onError = (d) => errors.add(d.toString());
        addTearDown(() => FlutterError.onError = previous);
        await t.pumpWidget(
          MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: buildBTheme(
              brightness: Brightness.dark,
              accent: AccentChoice.crimson.color,
            ),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('en'),
            builder: (c, child) => MediaQuery(
              data: MediaQuery.of(
                c,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: RepaintBoundary(key: const Key('shot'), child: build()),
          ),
        );
        await t.pump(const Duration(milliseconds: 600));
        await t.pump(const Duration(milliseconds: 600));
        FlutterError.onError = previous;
        expect(
          errors.map((e) => e.split('\n').take(30).join(' | ')),
          isEmpty,
          reason: '$name x$scale',
        );
        await expectLater(
          find.byKey(const Key('shot')),
          matchesGoldenFile('b_screens/${name}_x${scale.toInt()}.png'),
        );
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(minutes: 5));
        t.takeException();
      });
    });
  }
}
