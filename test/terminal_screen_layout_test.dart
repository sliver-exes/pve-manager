import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/data/models/proxmox_auth_mode.dart';
import 'package:pve_manager/data/models/pve_resource.dart';
import 'package:pve_manager/data/services/proxmox_client.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';
import 'package:pve_manager/view/local_terminal_screen.dart';
import 'package:pve_manager/view/terminal_visuals.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
}

Widget _screen() => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('en'),
  home: LocalTerminalScreen.guest(
    title: 'serial-vm',
    client: _Client(),
    serialPort: 'serial0',
    guest: const PveResource(
      id: 'qemu/100',
      type: 'qemu',
      name: 'serial-vm',
      node: 'pve0',
      status: 'running',
      cpu: 0,
      memoryUsed: 0,
      memoryTotal: 0,
      diskUsed: 0,
      diskTotal: 0,
      vmid: 100,
    ),
  ),
);

Future<void> _pump(
  WidgetTester t, {
  required double width,
  double scale = 1,
  double navPad = 0,
}) async {
  SharedPreferences.setMockInitialValues({});
  t.view
    ..devicePixelRatio = 1
    ..physicalSize = Size(width, 800)
    ..padding = FakeViewPadding(bottom: navPad)
    ..viewPadding = FakeViewPadding(bottom: navPad);
  t.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearAllTestValues);
  await t.pumpWidget(_screen());
  await t.pump(const Duration(seconds: 1));
  await t.pump(const Duration(seconds: 1));
}

void main() {
  testWidgets('narrow: copy/paste/fit/commands move into one overflow menu', (
    t,
  ) async {
    await _pump(t, width: 320, scale: 2);
    expect(t.takeException(), isNull);
    expect(find.byKey(const Key('terminalOverflow')), findsOneWidget);
    expect(find.byKey(const Key('terminalQuickCommands')), findsNothing);
    expect(find.byIcon(Icons.copy_rounded), findsNothing);
    expect(find.byIcon(Icons.refresh_rounded), findsOneWidget);
    // The title keeps room: 320 - back (56) - overflow and reconnect (96).
    expect(t.getSize(find.text('serial-vm')).width, greaterThan(80));
    await t.tap(find.byKey(const Key('terminalOverflow')));
    await t.pumpAndSettle();
    expect(find.text('Copy'), findsOneWidget);
    expect(find.text('Paste'), findsOneWidget);
    expect(find.text('Fit size'), findsOneWidget);
    expect(find.text('pveversion'), findsOneWidget);
  });

  testWidgets('wide: the individual actions stay', (t) async {
    await _pump(t, width: 800);
    expect(find.byKey(const Key('terminalOverflow')), findsNothing);
    expect(find.byKey(const Key('terminalQuickCommands')), findsOneWidget);
    expect(find.byIcon(Icons.copy_rounded), findsOneWidget);
    expect(find.byIcon(Icons.fit_screen_rounded), findsOneWidget);
  });

  for (final navPad in [0.0, 48.0]) {
    testWidgets('extra-keys bar is 84 dp and ends on the nav bar ($navPad)', (
      t,
    ) async {
      await _pump(t, width: 400, navPad: navPad);
      final bar = t.getRect(find.byKey(const Key('extraKey_ESC')));
      final tab = t.getRect(find.byKey(const Key('extraKey_TAB')));
      // ignore: avoid_print
      print('navPad=$navPad ESC=$bar TAB=$tab');
      expect(tab.bottom, 800 - navPad);
      expect(tab.top - bar.top, terminalShortcutCellExtent);
    });
  }
}
