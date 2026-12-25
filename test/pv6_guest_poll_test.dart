import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/core/theme/accent_choice.dart';
import 'package:pve_manager/data/models/guest_rrd_point.dart';
import 'package:pve_manager/data/models/guest_terminal_info.dart';
import 'package:pve_manager/data/models/proxmox_auth_mode.dart';
import 'package:pve_manager/data/models/pve_resource.dart';
import 'package:pve_manager/data/services/proxmox_client.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';
import 'package:pve_manager/ui/theme.dart';
import 'package:pve_manager/view/guest/guest_detail_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _CountingClient extends ProxmoxClient {
  _CountingClient()
    : super(
        origin: 'http://127.0.0.1:1',
        username: 'root',
        password: '',
        authMode: ProxmoxAuthMode.apiToken,
        apiTokenId: 'root@pam!t',
        apiTokenSecret: 's',
      );

  var notesCalls = 0;
  var rrdCalls = 0;
  var statusCalls = 0;
  final timeframes = <String>[];

  @override
  Future<List<GuestRrdPoint>> getGuestRrdData(
    PveResource guest, {
    String timeframe = 'hour',
  }) async {
    rrdCalls++;
    timeframes.add(timeframe);
    return const [];
  }

  @override
  Future<String> getGuestNotes(PveResource guest) async {
    notesCalls++;
    return '';
  }

  @override
  Future<GuestTerminalInfo> getGuestTerminalInfo(PveResource guest) async =>
      const GuestTerminalInfo(serialPort: 'serial0');

  @override
  Future<PveResource> getGuestCurrentStatus(PveResource guest) async {
    statusCalls++;
    return guest;
  }
}

const _ct = PveResource(
  id: 'lxc/100',
  type: 'lxc',
  name: 'web',
  node: 'pve1',
  status: 'running',
  cpu: 0,
  memoryUsed: 0,
  memoryTotal: 0,
  diskUsed: 0,
  diskTotal: 0,
  vmid: 100,
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('5 ticks poll the status only: notes and RRD load once', (
    tester,
  ) async {
    final client = _CountingClient();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildBTheme(
          brightness: Brightness.dark,
          accent: AccentChoice.crimson.color,
        ),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: GuestDetailScreen(
          client: client,
          guest: _ct,
          autoRefreshIntervalListenable: ValueNotifier(
            const Duration(seconds: 1),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    final statusAfterMount = client.statusCalls;
    expect(client.notesCalls, 1);
    expect(client.rrdCalls, 1);

    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(milliseconds: 50));
    }

    expect(
      client.statusCalls - statusAfterMount,
      greaterThanOrEqualTo(3),
      reason: 'ticks must have run',
    );
    expect(client.notesCalls, 1, reason: 'notes only on mount');
    expect(client.rrdCalls, 1, reason: 'RRD only on mount');

    // A timeframe change refetches the history, with that timeframe.
    await tester.tap(find.text('1 day'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(client.rrdCalls, 2);
    expect(client.timeframes.last, 'day');
    expect(client.notesCalls, 1);

    await tester.pumpWidget(const SizedBox());
  });
}
