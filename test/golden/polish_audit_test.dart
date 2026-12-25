// Opt-in layout audit (about 1 min):  flutter test --dart-define=PVE_AUDIT=1 test/golden/polish_audit_test.dart
// Renders the main screens and sheets at 360 dp width, text scale 1.0 and 1.3,
// light and dark. Fails on any RenderFlex overflow and checks that every
// button, segment and chip label uses the one 14 sp label style.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/core/theme/accent_choice.dart';
import 'package:pve_manager/data/models/guest_rrd_point.dart';
import 'package:pve_manager/data/models/proxmox_auth_mode.dart';
import 'package:pve_manager/data/models/pve_node.dart';
import 'package:pve_manager/data/models/pve_resource.dart';
import 'package:pve_manager/data/services/proxmox_client.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';
import 'package:pve_manager/ui/theme.dart';
import 'package:pve_manager/view/dashboard/dashboard_screen.dart';
import 'package:pve_manager/view/dashboard/widgets/guest_panel.dart';
import 'package:pve_manager/view/guest/guest_clone.dart';
import 'package:pve_manager/view/guest/guest_config_screen.dart';
import 'package:pve_manager/view/guest/guest_detail_screen.dart';
import 'package:pve_manager/view/guest/guest_snapshots_screen.dart';
import 'package:pve_manager/view/guest/guest_tasks_screen.dart';
import 'package:pve_manager/view/home/home_screen.dart';
import 'package:pve_manager/view/home/widgets/server_form_dialog.dart';
import 'package:pve_manager/view/node/node_detail_screen.dart';
import 'package:pve_manager/view/node/node_tasks_logs_screen.dart';
import 'package:pve_manager/view/settings/settings_screen.dart';
import 'package:pve_manager/view/storage/storage_detail_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _enabled =
    const String.fromEnvironment('PVE_AUDIT').isNotEmpty ||
    (Platform.environment['PVE_AUDIT'] ?? '').isNotEmpty;

const _longName =
    'a-very-long-guest-name-that-keeps-going-and-going-0123456789';
PveResource _guest(int id, String type) => PveResource.fromJson({
  'id': '$type/$id',
  'type': type,
  'vmid': id,
  'name': _longName,
  'node': 'pve-node-with-a-long-name.example.internal',
  'status': 'running',
  'pool': 'a-long-pool-name-for-testing',
  'tags': 'one;two;three',
  'mem': 1 << 30,
  'maxmem': 4 << 30,
  'cpu': 0.4,
});

final _node = PveNode.fromJson({
  'node': 'pve-node-with-a-long-name.example.internal',
  'status': 'online',
  'cpu': 0.2,
  'mem': 1 << 30,
  'maxmem': 8 << 30,
});

final _storage = PveResource.fromJson({
  'id': 'storage/n/local-with-a-long-storage-name',
  'type': 'storage',
  'storage': 'local-with-a-long-storage-name',
  'node': 'n',
  'status': 'available',
  'disk': 1 << 30,
  'maxdisk': 8 << 30,
});

class _AuditClient extends ProxmoxClient {
  _AuditClient()
    : super(
        origin: 'http://127.0.0.1:1',
        username: 'root',
        password: '',
        authMode: ProxmoxAuthMode.apiToken,
        apiTokenId: 'root@pam!t',
        apiTokenSecret: 's',
      );
  @override
  Future<List<GuestRrdPoint>> getGuestRrdData(
    PveResource guest, {
    String timeframe = 'hour',
  }) async => const [];
}

void main() {
  setUpAll(() => HttpOverrides.global = null);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  final scenes = <String, Widget Function(ProxmoxClient)>{
    'dashboard': (c) => DashboardScreen(
      client: c,
      serverName: 'a-very-long-server-name.example.internal:8006',
      autoRefreshIntervalListenable: ValueNotifier(const Duration(hours: 1)),
    ),
    'guestList': (c) => Scaffold(
      body: CustomScrollView(
        slivers: [
          GuestPanel(
            guests: [_guest(100, 'qemu'), _guest(101, 'lxc')],
            onSelect: (_) {},
          ),
        ],
      ),
    ),
    'guestDetail': (c) => GuestDetailScreen(
      client: c,
      guest: _guest(100, 'qemu'),
      autoRefreshIntervalListenable: ValueNotifier(const Duration(hours: 1)),
    ),
    'guestConfig': (c) =>
        GuestConfigScreen(client: c, guest: _guest(100, 'qemu')),
    'snapshots': (c) =>
        GuestSnapshotsScreen(client: c, guest: _guest(100, 'qemu')),
    'guestTasks': (c) =>
        GuestTasksScreen(client: c, guest: _guest(100, 'qemu')),
    'nodeDetail': (c) => NodeDetailScreen(
      client: c,
      node: _node,
      autoRefreshIntervalListenable: ValueNotifier(const Duration(hours: 1)),
    ),
    'nodeTasks': (c) => NodeTasksLogsScreen(client: c, node: _node),
    'storage': (c) => StorageDetailScreen(
      client: c,
      storage: _storage,
      autoRefreshIntervalListenable: ValueNotifier(const Duration(hours: 1)),
    ),
    'settings': (c) => SettingsScreen(
      autoRefreshIntervalListenable: ValueNotifier(const Duration(seconds: 30)),
      onAutoRefreshIntervalChanged: (_) {},
    ),
    'home': (c) => HomeScreen(
      autoRefreshIntervalListenable: ValueNotifier(const Duration(seconds: 30)),
      onAutoRefreshIntervalChanged: (_) {},
    ),
    'addServer': (c) => const Scaffold(body: ServerFormDialog()),
    'cloneSheet': (c) => Scaffold(
      body: CloneSheet(client: c, guest: _guest(9000, 'qemu')),
    ),
  };

  // Sheets opened through the shared helper.
  final sheets = <String, Widget Function(ProxmoxClient)>{
    'filterSheet': (c) => Scaffold(
      body: CustomScrollView(
        slivers: [
          GuestPanel(guests: [_guest(100, 'qemu')], onSelect: (_) {}),
        ],
      ),
    ),
  };

  void checkLabels(WidgetTester t, String where) {
    final sizes = <double>{};
    for (final f in [
      find.descendant(
        of: find.byWidgetPredicate(
          (w) =>
              w is ButtonStyleButton ||
              w is ChoiceChip ||
              w is FilterChip ||
              w.runtimeType.toString().startsWith('SegmentedButton'),
        ),
        matching: find.byType(RichText),
      ),
    ]) {
      for (final e in f.evaluate()) {
        final ro = e.renderObject;
        if (ro is RenderParagraph) {
          final text = ro.text.toPlainText();
          if (text.trim().isEmpty || text.runes.every((u) => u >= 0xE000)) {
            continue; // icon glyphs
          }
          final size = ro.text.style?.fontSize;
          if (size != null) sizes.add(size);
        }
      }
    }
    expect(
      sizes.length,
      lessThanOrEqualTo(1),
      reason: '$where label sizes $sizes',
    );
  }

  for (final brightness in Brightness.values) {
    for (final scale in [1.0, 1.3]) {
      void run(
        String name,
        Widget Function(ProxmoxClient) build, {
        bool openFilter = false,
      }) {
        testWidgets('$name ${brightness.name} x$scale', (t) async {
          t.view.physicalSize = const Size(360 * 3, 800 * 3);
          t.view.devicePixelRatio = 3;
          addTearDown(t.view.reset);
          final client = _AuditClient();
          addTearDown(client.close);
          final captured = <String>[];
          final prev = FlutterError.onError;
          FlutterError.onError = (d) => captured.add(d.toString());
          addTearDown(() => FlutterError.onError = prev);
          await t.pumpWidget(
            MaterialApp(
              theme: buildBTheme(
                brightness: brightness,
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
              home: build(client),
            ),
          );
          await t.pump(const Duration(milliseconds: 600));
          if (openFilter) {
            await t.tap(find.byKey(const Key('guestFilterButton')));
            await t.pumpAndSettle();
          }
          final errors = [
            for (final c in captured)
              if (c.contains('overflowed')) c.split('\n').take(40).join(' | '),
          ];
          FlutterError.onError = prev;
          expect(errors, isEmpty, reason: '$name: $errors');
          checkLabels(t, name);
          // Leave the tree so pending timers are cancelled.
          await t.pumpWidget(const SizedBox());
          await t.pump(const Duration(minutes: 5));
          t.takeException();
        }, skip: !_enabled);
      }

      scenes.forEach(run);
      sheets.forEach((n, b) => run(n, b, openFilter: true));
    }
  }
}
