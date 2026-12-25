import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/data/models/node_rrd_point.dart';
import 'package:pve_manager/data/models/node_status.dart';
import 'package:pve_manager/data/models/proxmox_auth_mode.dart';
import 'package:pve_manager/data/models/pve_node.dart';
import 'package:pve_manager/data/services/proxmox_client.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';
import 'package:pve_manager/l10n/generated/app_localizations_en.dart';
import 'package:pve_manager/ui/widgets/b_tab_bar.dart';
import 'package:pve_manager/view/node/node_detail_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    // No hardware probe: it would open a node shell.
    SharedPreferences.setMockInitialValues({'hardware_probe_enabled': false});
  });

  testWidgets(
    'unchanged status ticks fetch the history once and rebuild nothing',
    (tester) async {
      final client = _Fake();
      final interval = ValueNotifier<Duration>(const Duration(seconds: 5));
      addTearDown(interval.dispose);
      tester.view.physicalSize = const Size(800, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: NodeDetailScreen(
            client: client,
            node: const PveNode(
              name: 'pve',
              status: 'online',
              cpu: 0.1,
              memoryUsed: 1,
              memoryTotal: 2,
            ),
            autoRefreshIntervalListenable: interval,
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(client.statusCalls, 1);
      expect(client.rrdCalls, 1);

      final rebuilt = <String>[];
      final previous = debugOnRebuildDirtyWidget;
      debugOnRebuildDirtyWidget = (element, builtOnce) {
        rebuilt.add(element.widget.runtimeType.toString());
      };
      addTearDown(() => debugOnRebuildDirtyWidget = previous);

      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(seconds: 5));
        await tester.pump();
      }
      debugOnRebuildDirtyWidget = previous;

      expect(client.statusCalls, 6);
      expect(client.rrdCalls, 1);
      expect(
        rebuilt.where(
          (name) =>
              name == '_SystemInfoCard' ||
              name == '_ResourceUsageCard' ||
              name == 'PerformanceHistoryCard',
        ),
        isEmpty,
      );
    },
  );

  testWidgets('a timeframe change fetches the history again, ticks do not', (
    tester,
  ) async {
    final client = _Fake();
    final interval = ValueNotifier<Duration>(const Duration(seconds: 5));
    addTearDown(interval.dispose);
    // The list is lazy: a tall window so the timeframe tabs are built.
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: NodeDetailScreen(
          client: client,
          node: const PveNode(
            name: 'pve',
            status: 'online',
            cpu: 0.1,
            memoryUsed: 1,
            memoryTotal: 2,
          ),
          autoRefreshIntervalListenable: interval,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.byType(BTabBar), findsOneWidget);

    await tester.tap(find.text(AppLocalizationsEn().timeframeDay));
    await tester.pump();
    await tester.pump();
    expect(client.rrdCalls, 2);
    expect(client.lastTimeframe, 'day');

    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    expect(client.rrdCalls, 2);
  });
}

class _Fake extends ProxmoxClient {
  _Fake()
    : super(
        origin: 'http://127.0.0.1:1',
        username: 'root',
        password: '',
        authMode: ProxmoxAuthMode.apiToken,
        apiTokenId: 'root@pam!t',
        apiTokenSecret: 's',
      );

  int statusCalls = 0;
  int rrdCalls = 0;
  String? lastTimeframe;

  @override
  void close() {}

  @override
  bool isNodeThermalStateStale(String node) => false;

  @override
  NodeThermalState? cachedNodeThermalState(String node) => null;

  @override
  Future<NodeStatus> getNodeStatus(String node) async {
    statusCalls++;
    return NodeStatus.fromJson(<String, dynamic>{
      'cpu': 0.25,
      'uptime': 1000,
      'loadavg': ['0.1', '0.2', '0.3'],
      'memory': {'used': 100, 'total': 200},
      'swap': {'used': 0, 'total': 0},
      'rootfs': {'used': 10, 'total': 100},
      'pveversion': 'pve-manager/9.0.0/abc',
      'kversion': 'Linux 6.8',
    });
  }

  @override
  Future<List<NodeRrdPoint>> getNodeRrdData(
    String node, {
    String timeframe = 'hour',
  }) async {
    rrdCalls++;
    lastTimeframe = timeframe;
    return [
      for (var i = 0; i < 4; i++)
        NodeRrdPoint(
          time: 1000 + i * 60,
          cpu: 0.1 * i,
          memoryUsed: 100,
          memoryTotal: 200,
          netIn: 1,
          netOut: 2,
          diskRead: 0,
          diskWrite: 0,
        ),
    ];
  }
}
