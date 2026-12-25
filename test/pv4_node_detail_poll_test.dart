import 'dart:async';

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

  Widget app(_Fake client, ValueNotifier<Duration> interval) => MaterialApp(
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
  );

  testWidgets('a failed timeframe change puts the previous tab back', (
    tester,
  ) async {
    final client = _Fake();
    final interval = ValueNotifier<Duration>(Duration.zero);
    addTearDown(interval.dispose);
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(app(client, interval));
    await tester.pump();
    await tester.pump();
    final hour = tester.widget<BTabBar>(find.byType(BTabBar)).index;

    client.failRrd = true;
    await tester.tap(find.text(AppLocalizationsEn().timeframeDay));
    await tester.pump();
    await tester.pump();
    expect(tester.widget<BTabBar>(find.byType(BTabBar)).index, hour);
  });

  testWidgets('a tick refetches the history once one sample step has passed', (
    tester,
  ) async {
    final client = _Fake();
    final interval = ValueNotifier<Duration>(const Duration(seconds: 5));
    addTearDown(interval.dispose);
    var now = DateTime(2026, 1, 1, 12);
    nodeHistoryNow = () => now;
    addTearDown(() => nodeHistoryNow = DateTime.now);
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(app(client, interval));
    await tester.pump();
    await tester.pump();
    expect(client.rrdCalls, 1);

    // 30 s later: still inside the 1 min step of the hour timeframe.
    now = now.add(const Duration(seconds: 30));
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    expect(client.rrdCalls, 1);

    // One step after the fetch: the tick brings the history too.
    now = now.add(const Duration(seconds: 31));
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    expect(client.rrdCalls, 2);

    // A failed history fetch stays due, so the next tick retries it.
    client.failRrd = true;
    now = now.add(const Duration(minutes: 2));
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    expect(client.rrdCalls, 3);
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    expect(client.rrdCalls, 4);
    client.failRrd = false;
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    expect(client.rrdCalls, 5);
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    expect(client.rrdCalls, 5);
  });

  testWidgets('a status change rebuilds the status cards, not the history', (
    tester,
  ) async {
    final client = _Fake();
    final interval = ValueNotifier<Duration>(const Duration(seconds: 5));
    addTearDown(interval.dispose);
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(app(client, interval));
    await tester.pump();
    await tester.pump();

    final rebuilt = <String>[];
    final previous = debugOnRebuildDirtyWidget;
    debugOnRebuildDirtyWidget = (element, builtOnce) {
      rebuilt.add(element.widget.runtimeType.toString());
    };
    addTearDown(() => debugOnRebuildDirtyWidget = previous);
    client.cpu = 0.5;
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    debugOnRebuildDirtyWidget = previous;

    expect(rebuilt, contains('_ResourceUsageCard'));
    expect(rebuilt, isNot(contains('PerformanceHistoryCard')));
    expect(rebuilt, isNot(contains('BTabBar')));
  });

  testWidgets('a pull during a running load waits and then reloads', (
    tester,
  ) async {
    final client = _Fake();
    final interval = ValueNotifier<Duration>(const Duration(seconds: 5));
    addTearDown(interval.dispose);
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(app(client, interval));
    await tester.pump();
    await tester.pump();
    expect(client.statusCalls, 1);
    expect(client.rrdCalls, 1);

    // A tick starts a load that stays open ...
    client.statusGate = Completer<void>();
    final gate = client.statusGate!;
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    expect(client.statusCalls, 2);

    // ... and the pull must not be dropped.
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 800));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    gate.complete();
    client.statusGate = null;
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(client.statusCalls, 3);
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
  double cpu = 0.25;
  bool failRrd = false;
  Completer<void>? statusGate;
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
    await statusGate?.future;
    return NodeStatus.fromJson(<String, dynamic>{
      'cpu': cpu,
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
    if (failRrd) {
      throw StateError('rrd down');
    }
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
