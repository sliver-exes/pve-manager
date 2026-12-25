import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/core/theme/accent_choice.dart';
import 'package:pve_manager/data/models/guest_action.dart';
import 'package:pve_manager/data/models/guest_rrd_point.dart';
import 'package:pve_manager/data/models/guest_terminal_info.dart';
import 'package:pve_manager/data/models/proxmox_auth_mode.dart';
import 'package:pve_manager/data/models/pve_resource.dart';
import 'package:pve_manager/data/services/proxmox_client.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';
import 'package:pve_manager/ui/theme.dart';
import 'package:pve_manager/view/guest/guest_detail_screen.dart';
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
  Future<GuestTerminalInfo> getGuestTerminalInfo(PveResource guest) async =>
      const GuestTerminalInfo(serialPort: 'serial0');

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

  Future<void> open(WidgetTester tester, List<Object?> results) async {
    await tester.pumpWidget(
      _host(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async => results.add(
              await Navigator.of(context).push<bool>(
                MaterialPageRoute<bool>(
                  builder: (_) => GuestDetailScreen(
                    client: _GuestClient(),
                    guest: _ct,
                    autoRefreshIntervalListenable: ValueNotifier(
                      const Duration(hours: 1),
                    ),
                    statusPollInterval: const Duration(milliseconds: 10),
                  ),
                ),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('back pops through the system until an action changed state', (
    tester,
  ) async {
    final results = <Object?>[];
    await open(tester, results);
    final pop = tester.widget<PopScope<Object?>>(
      find.byType(PopScope<Object?>),
    );
    expect(pop.canPop, isTrue);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(results, [null]);
  });

  testWidgets('narrow screens move snapshots and config into the menu', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await open(tester, <Object?>[]);
    expect(find.byIcon(Icons.photo_camera_back_rounded), findsNothing);
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.photo_camera_back_rounded), findsOneWidget);
    expect(find.byIcon(Icons.tune_rounded), findsOneWidget);
  });
}
