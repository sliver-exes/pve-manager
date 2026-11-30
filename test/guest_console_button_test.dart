import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/core/ui/glass_tokens.dart';
import 'package:pve_manager/data/models/guest_action.dart';
import 'package:pve_manager/data/models/guest_rrd_point.dart';
import 'package:pve_manager/data/models/proxmox_auth_mode.dart';
import 'package:pve_manager/data/models/pve_resource.dart';
import 'package:pve_manager/data/services/proxmox_client.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';
import 'package:pve_manager/view/guest/guest_detail_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _host(Widget home) => MaterialApp(
  theme: buildGlassTheme(
    brightness: Brightness.dark,
    accent: AccentChoice.crimson,
    reduceTransparency: false,
  ),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('en'),
  home: home,
);


class _GuestClient extends ProxmoxClient {
  _GuestClient()
    : super(
        origin: 'http://127.0.0.1:1',
        username: 'root',
        password: '',
        authMode: ProxmoxAuthMode.apiToken,
        apiTokenId: 'root@pam!t',
        apiTokenSecret: 's',
      );

  final actions = <GuestAction>[];
  String status = 'stopped';

  @override
  Future<List<GuestRrdPoint>> getGuestRrdData(
    PveResource guest, {
    String timeframe = 'hour',
  }) async => const [];

  @override
  Future<PveResource> getGuestCurrentStatus(PveResource guest) async =>
      guest.copyWith(status: status);

  @override
  Future<void> executeGuestAction(PveResource guest, GuestAction action) async {
    actions.add(action);
    status = switch (action) {
      GuestAction.start || GuestAction.resume => 'running',
      _ => 'stopped',
    };
  }
}

const _ct = PveResource(
  id: 'lxc/100',
  type: 'lxc',
  name: 'web',
  node: 'pve1',
  status: 'stopped',
  cpu: 0,
  memoryUsed: 0,
  memoryTotal: 0,
  diskUsed: 0,
  diskTotal: 0,
  vmid: 100,
);


void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<_GuestClient> pump(WidgetTester tester, String status) async {
    final client = _GuestClient()..status = status;
    await tester.pumpWidget(
      _host(
        GuestDetailScreen(
          client: client,
          guest: _ct.copyWith(status: status),
          autoRefreshIntervalListenable: ValueNotifier(
            const Duration(hours: 1),
          ),
          statusPollInterval: const Duration(milliseconds: 10),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    return client;
  }

  const power = Key('guestPrimaryPowerButton');
  const console = Key('guestConsoleButton');

  testWidgets('running: console button sits right under the power button', (
    tester,
  ) async {
    await pump(tester, 'running');
    expect(find.byKey(power), findsOneWidget);
    expect(find.byKey(console), findsOneWidget);
    final p = tester.getRect(find.byKey(power));
    final c = tester.getRect(find.byKey(console));
    expect(c.top, greaterThan(p.bottom));
    expect(c.top - p.bottom, lessThan(16));
    expect(c.width, p.width);
    expect(c.left, p.left);
  });

  testWidgets('stopped: no console button; it appears after Start', (
    tester,
  ) async {
    await pump(tester, 'stopped');
    expect(find.byKey(console), findsNothing);
    await tester.tap(find.byKey(power));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(console), findsOneWidget);
  });

  testWidgets('paused: no console button', (tester) async {
    await pump(tester, 'paused');
    expect(find.byKey(console), findsNothing);
  });
}
