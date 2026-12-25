// Widget benchmark. Run: flutter test test/perf_bench_test.dart
// Prints "BENCH <scenario> key=value ..." lines. Timings are debug-mode CPU
// (build+layout+paint, no raster), so only compare before/after on one machine.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/core/theme/accent_choice.dart';
import 'package:pve_manager/core/widgets/cpu_history_chart.dart';
import 'package:pve_manager/data/models/guest_rrd_point.dart';
import 'package:pve_manager/data/models/node_rrd_point.dart';
import 'package:pve_manager/data/models/proxmox_auth_mode.dart';
import 'package:pve_manager/data/models/pve_node.dart';
import 'package:pve_manager/data/models/pve_resource.dart';
import 'package:pve_manager/data/services/proxmox_client.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';
import 'package:pve_manager/ui/theme.dart';
import 'package:pve_manager/view/dashboard/dashboard_screen.dart';
import 'package:pve_manager/view/guest/guest_detail_screen.dart';
import 'package:pve_manager/view/local_terminal_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

class _C extends ProxmoxClient {
  _C()
    : super(
        origin: 'http://127.0.0.1:1',
        username: 'root',
        password: '',
        authMode: ProxmoxAuthMode.apiToken,
        apiTokenId: 'root@pam!t',
        apiTokenSecret: 's',
      );
  int tick = 0;
  bool vary = false;

  @override
  Future<List<PveResource>> getResources({String? type}) async => [
    for (var i = 0; i < 150; i++)
      PveResource(
        id: '${i.isEven ? 'qemu' : 'lxc'}/${100 + i}',
        type: i.isEven ? 'qemu' : 'lxc',
        name: 'guest-$i',
        node: 'pve${i % 3}',
        status: i % 5 == 0 ? 'stopped' : 'running',
        cpu: vary ? ((i + tick) % 10) / 10 : 0.2,
        memoryUsed: 1 << 30,
        memoryTotal: 2 << 30,
        diskUsed: 3 << 30,
        diskTotal: 8 << 30,
        vmid: 100 + i,
      ),
    for (var s = 0; s < 4; s++)
      PveResource(
        id: 'storage/pve0/s$s',
        type: 'storage',
        name: 's$s',
        node: 'pve0',
        status: 'available',
        cpu: 0,
        memoryUsed: 0,
        memoryTotal: 0,
        diskUsed: 10 << 30,
        diskTotal: 100 << 30,
      ),
  ];

  @override
  Future<List<PveNode>> getNodes() async => [
    for (var n = 0; n < 3; n++)
      PveNode(
        name: 'pve$n',
        status: 'online',
        cpu: 0.3,
        memoryUsed: 4,
        memoryTotal: 8,
      ),
  ];

  @override
  Future<Map<String, dynamic>> getClusterStatus() async => {'name': 'lab'};

  @override
  Future<List<GuestRrdPoint>> getGuestRrdData(
    PveResource guest, {
    String timeframe = 'hour',
  }) async => [
    for (var i = 0; i < 70; i++)
      GuestRrdPoint(
        time: 1000 + i * 60,
        cpu: (i % 10) / 10,
        memoryUsed: 1 << 30,
        memoryTotal: 2 << 30,
        netIn: i * 10.0,
        netOut: i * 5.0,
        diskRead: i * 2.0,
        diskWrite: i * 3.0,
      ),
  ];

  @override
  Future<PveResource> getGuestCurrentStatus(PveResource guest) async =>
      guest.copyWith(status: 'running', cpu: ((tick++) % 10) / 10);
}

class _Stats {
  int rebuilds = 0;
  final byType = <String, int>{};
  void install() {
    debugOnRebuildDirtyWidget = (Element e, bool builtOnce) {
      rebuilds++;
      final t = e.widget.runtimeType.toString();
      byType[t] = (byType[t] ?? 0) + 1;
    };
  }

  void reset() {
    rebuilds = 0;
    byType.clear();
  }

  String top([int n = 4]) {
    final l = byType.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return l.take(n).map((e) => '${e.key}:${e.value}').join(',');
  }
}

/// Counts the layers that cost a saveLayer / offscreen pass.
String _layers() {
  var blur = 0, opacity = 0, clip = 0, other = 0, total = 0;
  void walk(Layer l) {
    total++;
    if (l is BackdropFilterLayer) blur++;
    if (l is OpacityLayer || l is ShaderMaskLayer || l is ColorFilterLayer) {
      opacity++;
    }
    if (l is ClipRRectLayer || l is ClipPathLayer || l is ClipRectLayer) {
      clip++;
    }
    if (l is ContainerLayer) {
      Layer? c = l.firstChild;
      while (c != null) {
        walk(c);
        c = c.nextSibling;
      }
    }
  }

  final root = RendererBinding.instance.renderViews.first.debugLayer;
  if (root != null) walk(root);
  return 'layers=$total backdrop=$blur opacity=$opacity clips=$clip phys=$other';
}

void _emit(String name, String body) {
  // ignore: avoid_print
  print('BENCH $name $body');
}

Future<double> _frames(
  WidgetTester t,
  int n,
  Future<void> Function(int) each,
) async {
  final sw = Stopwatch()..start();
  for (var i = 0; i < n; i++) {
    await each(i);
  }
  sw.stop();
  return sw.elapsedMicroseconds / 1000 / n;
}

void main() {
  final stats = _Stats();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    stats.install();
    stats.reset();
  });
  tearDown(() => debugOnRebuildDirtyWidget = null);

  testWidgets('dashboard scroll', (t) async {
    final c = _C();
    t.view.physicalSize = const Size(1080, 2340);
    t.view.devicePixelRatio = 2.75;
    addTearDown(t.view.reset);
    final interval = ValueNotifier(const Duration(seconds: 1));
    final sw = Stopwatch()..start();
    await t.pumpWidget(
      _host(
        DashboardScreen(
          client: c,
          serverName: 'Lab',
          autoRefreshIntervalListenable: interval,
        ),
      ),
    );
    await t.pump(const Duration(milliseconds: 100));
    await t.pump(const Duration(milliseconds: 600));
    sw.stop();
    _emit(
      'dashboard.cold',
      'ms=${sw.elapsedMilliseconds} rebuilds=${stats.rebuilds} ${_layers()}',
    );
    stats.reset();
    final list = find.byType(Scrollable).first;
    final ms = await _frames(t, 40, (i) async {
      await t.drag(list, Offset(0, i < 20 ? -400 : 400));
      await t.pump(const Duration(milliseconds: 16));
      await t.pump(const Duration(milliseconds: 16));
    });
    _emit(
      'dashboard.scroll',
      'ms_per_drag=${ms.toStringAsFixed(2)} rebuilds=${stats.rebuilds} top=${stats.top()} ${_layers()}',
    );
    // Refresh with identical data.
    stats.reset();
    final ms2 = await _frames(t, 6, (i) async {
      await t.pump(const Duration(seconds: 1));
      await t.pump(const Duration(milliseconds: 50));
    });
    _emit(
      'dashboard.refresh_same',
      'ms_per_tick=${ms2.toStringAsFixed(2)} rebuilds=${stats.rebuilds} top=${stats.top()}',
    );
    // Refresh with changed data.
    c.vary = true;
    stats.reset();
    final ms3 = await _frames(t, 6, (i) async {
      c.tick++;
      await t.pump(const Duration(seconds: 1));
      await t.pump(const Duration(milliseconds: 50));
    });
    _emit(
      'dashboard.refresh_changed',
      'ms_per_tick=${ms3.toStringAsFixed(2)} rebuilds=${stats.rebuilds} top=${stats.top()}',
    );
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('filter sheet', (t) async {
    final c = _C();
    t.view.physicalSize = const Size(1080, 2340);
    t.view.devicePixelRatio = 2.75;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      _host(
        DashboardScreen(
          client: c,
          serverName: 'Lab',
          autoRefreshIntervalListenable: ValueNotifier(
            const Duration(hours: 1),
          ),
        ),
      ),
    );
    await t.pump(const Duration(milliseconds: 700));
    final target = find.byKey(const Key('guestFilterButton'));
    await t.ensureVisible(target);
    await t.pump();
    stats.reset();
    final sw = Stopwatch()..start();
    await t.tap(target.first);
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 16));
    }
    sw.stop();
    _emit(
      'filter_sheet.open',
      'ms=${sw.elapsedMilliseconds} rebuilds=${stats.rebuilds} top=${stats.top()} ${_layers()}',
    );
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('guest detail', (t) async {
    final c = _C();
    t.view.physicalSize = const Size(1080, 2340);
    t.view.devicePixelRatio = 2.75;
    addTearDown(t.view.reset);
    final sw = Stopwatch()..start();
    await t.pumpWidget(
      _host(
        GuestDetailScreen(
          client: c,
          guest: const PveResource(
            id: 'qemu/100',
            type: 'qemu',
            name: 'web',
            node: 'pve0',
            status: 'running',
            cpu: 0.1,
            memoryUsed: 1,
            memoryTotal: 2,
            diskUsed: 1,
            diskTotal: 2,
            vmid: 100,
          ),
          autoRefreshIntervalListenable: ValueNotifier(
            const Duration(seconds: 1),
          ),
          statusPollInterval: const Duration(milliseconds: 500),
        ),
      ),
    );
    await t.pump(const Duration(milliseconds: 300));
    sw.stop();
    _emit(
      'guest.cold',
      'ms=${sw.elapsedMilliseconds} rebuilds=${stats.rebuilds} ${_layers()}',
    );
    stats.reset();
    final ms = await _frames(t, 8, (i) async {
      await t.pump(const Duration(milliseconds: 500));
      await t.pump(const Duration(milliseconds: 16));
    });
    _emit(
      'guest.poll',
      'ms_per_tick=${ms.toStringAsFixed(2)} rebuilds=${stats.rebuilds} top=${stats.top()}',
    );
    stats.reset();
    final list = find.byType(Scrollable).first;
    final ms2 = await _frames(t, 20, (i) async {
      await t.drag(list, Offset(0, i < 10 ? -300 : 300));
      await t.pump(const Duration(milliseconds: 16));
    });
    _emit(
      'guest.scroll',
      'ms_per_drag=${ms2.toStringAsFixed(2)} rebuilds=${stats.rebuilds} ${_layers()}',
    );
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('node charts', (t) async {
    t.view.physicalSize = const Size(1080, 2340);
    t.view.devicePixelRatio = 2.75;
    addTearDown(t.view.reset);
    List<NodeRrdPoint> pts(int s) => [
      for (var i = 0; i < 120; i++)
        NodeRrdPoint(
          time: 1000 + i * 60,
          cpu: ((i + s) % 10) / 10,
          memoryUsed: 1,
          memoryTotal: 2,
          netIn: 0,
          netOut: 0,
          diskRead: 0,
          diskWrite: 0,
        ),
    ];
    final data = ValueNotifier(pts(0));
    await t.pumpWidget(
      _host(
        Scaffold(
          body: ValueListenableBuilder<List<NodeRrdPoint>>(
            valueListenable: data,
            builder: (_, p, _) => ListView(
              children: [
                for (var i = 0; i < 6; i++)
                  SizedBox(height: 180, child: CpuHistoryChart(points: p)),
              ],
            ),
          ),
        ),
      ),
    );
    stats.reset();
    final ms = await _frames(t, 30, (i) async {
      data.value = pts(i);
      await t.pump(const Duration(milliseconds: 16));
    });
    _emit(
      'node_charts.update',
      'ms_per_update=${ms.toStringAsFixed(2)} rebuilds=${stats.rebuilds} top=${stats.top()} ${_layers()}',
    );
  });

  testWidgets('terminal insets', (t) async {
    final c = _C();
    t.view.physicalSize = const Size(1080, 2340);
    t.view.devicePixelRatio = 2.75;
    addTearDown(t.view.reset);
    addTearDown(t.view.resetViewInsets);
    await t.pumpWidget(
      _host(LocalTerminalScreen.node(title: 'pve0', client: c, node: 'pve0')),
    );
    await t.pump(const Duration(milliseconds: 300));
    stats.reset();
    final insets = [
      0,
      150,
      400,
      700,
      800,
      800,
      800,
      800,
      500,
      200,
      0,
      0,
      0,
      0,
      0,
      0,
      0,
      0,
      0,
      0,
    ];
    final ms = await _frames(t, insets.length, (i) async {
      t.view.viewInsets = FakeViewPadding(bottom: insets[i].toDouble());
      await t.pump(const Duration(milliseconds: 16));
    });
    await t.pump(const Duration(milliseconds: 400));
    _emit(
      'terminal.inset',
      'ms_per_frame=${ms.toStringAsFixed(2)} rebuilds=${stats.rebuilds} top=${stats.top(5)} ${_layers()}',
    );
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
  });
}
