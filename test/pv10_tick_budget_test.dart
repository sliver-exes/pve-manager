import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/data/models/proxmox_auth_mode.dart';
import 'package:pve_manager/data/models/pve_node.dart';
import 'package:pve_manager/data/models/pve_resource.dart';
import 'package:pve_manager/data/services/proxmox_client.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';
import 'package:pve_manager/view/dashboard/dashboard_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Perf budget (a) for the dashboard: ten refresh ticks that return the same
/// numbers rebuild nothing. Node, guest and storage detail have the same
/// budget in pv4_node_detail_poll_test, pv6_guest_poll_test and
/// storage_content_refresh_test.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('ten identical dashboard ticks do not rebuild the screen', (
    tester,
  ) async {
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
        home: DashboardScreen(
          client: client,
          serverName: 'lab',
          autoRefreshIntervalListenable: interval,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(client.resourceCalls, 1);
    expect(find.text('pve1'), findsWidgets);

    final rebuilt = <String>[];
    final previous = debugOnRebuildDirtyWidget;
    debugOnRebuildDirtyWidget = (element, builtOnce) {
      rebuilt.add(element.widget.runtimeType.toString());
    };
    addTearDown(() => debugOnRebuildDirtyWidget = previous);

    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(seconds: 5));
      await tester.pump();
    }
    debugOnRebuildDirtyWidget = previous;

    expect(client.resourceCalls, 11);
    expect(
      rebuilt.where((n) => n == 'DashboardScreen' || n == 'NodeGrid'),
      isEmpty,
    );
    await tester.pumpWidget(const SizedBox());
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

  int resourceCalls = 0;

  @override
  void close() {}

  @override
  Future<List<PveResource>> getResources({String? type}) async {
    resourceCalls++;
    return const [
      PveResource(
        id: 'qemu/100',
        type: 'qemu',
        name: 'web',
        node: 'pve1',
        status: 'running',
        vmid: 100,
        cpu: 0.1,
        memoryUsed: 1,
        memoryTotal: 2,
        diskUsed: 1,
        diskTotal: 2,
      ),
    ];
  }

  @override
  Future<List<PveNode>> getNodes() async => const [
    PveNode(
      name: 'pve1',
      status: 'online',
      cpu: 0.2,
      memoryUsed: 1,
      memoryTotal: 2,
    ),
  ];

  @override
  Future<Map<String, dynamic>> getClusterStatus() async => {};
}
