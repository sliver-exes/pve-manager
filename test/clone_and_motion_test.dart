import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/core/theme/accent_choice.dart';
import 'package:pve_manager/core/theme/app_tokens.dart';
import 'package:pve_manager/core/ui/motion.dart';
import 'package:pve_manager/data/models/guest_rrd_point.dart';
import 'package:pve_manager/data/models/guest_terminal_info.dart';
import 'package:pve_manager/data/models/proxmox_auth_mode.dart';
import 'package:pve_manager/data/models/pve_admin.dart';
import 'package:pve_manager/data/models/pve_node.dart';
import 'package:pve_manager/data/models/pve_resource.dart';
import 'package:pve_manager/data/services/proxmox_client.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';
import 'package:pve_manager/ui/theme.dart';
import 'package:pve_manager/view/dashboard/widgets/guest_panel.dart';
import 'package:pve_manager/view/guest/guest_clone.dart';
import 'package:pve_manager/view/guest/guest_detail_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/pve_fixture.dart';

Widget host(
  Widget home, {
  Brightness b = Brightness.dark,
  bool noAnim = false,
}) => MaterialApp(
  theme: buildBTheme(brightness: b, accent: AccentChoice.crimson.color),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('en'),
  builder: (c, child) => MediaQuery(
    data: MediaQuery.of(c).copyWith(disableAnimations: noAnim),
    child: child!,
  ),
  home: home,
);

PveResource res(int vmid, {String type = 'qemu', bool template = false}) =>
    PveResource.fromJson({
      'type': type,
      'vmid': vmid,
      'name': 'g$vmid',
      'node': 'pve1',
      'status': 'stopped',
      'template': template ? 1 : 0,
    });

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
  var converted = 0;
  @override
  Future<GuestTerminalInfo> getGuestTerminalInfo(PveResource guest) async =>
      const GuestTerminalInfo(serialPort: 'serial0');
  @override
  Future<String> getGuestNotes(PveResource guest) async => '';
  @override
  Future<int> getNextVmid() async => 123;
  @override
  Future<bool> canCloneGuest(PveResource guest) async => true;
  @override
  Future<List<PveNode>> getNodes() async => const [];
  @override
  Future<List<PveNodeStorage>> getNodeStorages(
    String node, {
    String? content,
  }) async => const [];
  @override
  Future<List<GuestRrdPoint>> getGuestRrdData(
    PveResource guest, {
    String timeframe = 'hour',
  }) async => const [];
  @override
  Future<PveResource> getGuestCurrentStatus(PveResource guest) async => guest;
  @override
  Future<String> convertToTemplate(PveResource guest) async {
    converted++;
    return '';
  }
}

void main() {
  setUpAll(() => HttpOverrides.global = null);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Widget detail(_Fake c, PveResource g) => host(
    GuestDetailScreen(
      client: c,
      guest: g,
      autoRefreshIntervalListenable: ValueNotifier(const Duration(hours: 1)),
    ),
  );

  testWidgets('template: Clone button, no Start, no console', (t) async {
    await t.pumpWidget(detail(_Fake(), res(9000, template: true)));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('guestCloneButton')), findsOneWidget);
    expect(find.byKey(const Key('guestPrimaryPowerButton')), findsNothing);
    expect(find.byKey(const Key('guestConsoleButton')), findsNothing);
  });

  testWidgets('convert asks for confirmation first', (t) async {
    final c = _Fake();
    await t.pumpWidget(detail(c, res(101)));
    await t.pump(const Duration(milliseconds: 300));
    await t.tap(find.byKey(const Key('guestMoreMenu')));
    await t.pumpAndSettle();
    await t.tap(find.text('Convert to template'));
    await t.pumpAndSettle();
    expect(find.text('Convert to template?'), findsOneWidget);
    expect(c.converted, 0);
    await t.tap(find.byKey(const Key('convertCancel')));
    await t.pumpAndSettle();
    expect(c.converted, 0);
  });

  testWidgets(
    'clone sheet prefills the next VMID; linked is default for templates',
    (t) async {
      await t.pumpWidget(
        host(
          Scaffold(
            body: CloneSheet(client: _Fake(), guest: res(9000, template: true)),
          ),
        ),
      );
      await t.pumpAndSettle();
      final field = t.widget<TextField>(
        find.byKey(const Key('cloneVmidField')),
      );
      expect(field.controller!.text, '123');
      expect(find.byKey(const Key('cloneStorageField')), findsNothing);
      expect(isValidNewVmid('99'), isFalse);
      expect(isValidNewVmid('123'), isTrue);
    },
  );

  test('clone names follow the dns-name format', () {
    expect(isValidCloneName('web01.lab.local'), isTrue);
    expect(isValidCloneName('web-01'), isTrue);
    expect(isValidCloneName('a_b'), isFalse);
    expect(isValidCloneName('-a'), isFalse);
    expect(isValidCloneName('a..b'), isFalse);
    expect(isValidCloneName('a.'), isFalse);
    expect(isValidCloneName('${'a' * 64}.lab'), isFalse);
    expect(isValidCloneName('${'a' * 63}.lab'), isTrue);
  });

  test('clone request params: linked and full', () async {
    final (client, calls) = await fixture((_) async => (200, 'UPID:x'));
    final tpl = res(9000, template: true);
    await client.cloneGuest(
      tpl,
      newVmid: 123,
      name: 'web',
      full: false,
      storage: 'ignored',
      target: 'pve2',
      pool: 'p',
    );
    expect(calls.last.method, 'POST');
    expect(calls.last.path, '/api2/json/nodes/pve1/qemu/9000/clone');
    expect(calls.last.body, {
      'newid': '123',
      'name': 'web',
      'full': '0',
      'target': 'pve2',
      'pool': 'p',
    });
    await client.cloneGuest(
      res(5, type: 'lxc'),
      newVmid: 124,
      full: true,
      storage: 'local-lvm',
    );
    expect(calls.last.path, '/api2/json/nodes/pve1/lxc/5/clone');
    expect(calls.last.body, {
      'newid': '124',
      'full': '1',
      'storage': 'local-lvm',
    });
    await client.convertToTemplate(res(7, type: 'lxc'));
    expect(calls.last.path, '/api2/json/nodes/pve1/lxc/7/template');
    expect(await client.getNextVmid(), isNonZero);
    expect(calls.any((c) => c.path.endsWith('/cluster/nextid')), isTrue);
  });

  testWidgets('list shows the Template badge', (t) async {
    await t.pumpWidget(
      host(
        Scaffold(
          body: CustomScrollView(
            slivers: [
              GuestPanel(
                guests: [res(9000, template: true), res(1)],
                onSelect: (_) {},
              ),
            ],
          ),
        ),
      ),
    );
    await t.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('guestTemplateBadge-9000')), findsOneWidget);
    expect(find.byKey(const Key('guestTemplateBadge-1')), findsNothing);
  });

  for (final b in Brightness.values) {
    testWidgets('Filter sheet is opaque, unblurred and AA in ${b.name}', (
      t,
    ) async {
      await t.pumpWidget(
        host(
          Scaffold(
            body: CustomScrollView(
              slivers: [
                GuestPanel(guests: [res(1)], onSelect: (_) {}),
              ],
            ),
          ),
          b: b,
        ),
      );
      await t.pump(const Duration(milliseconds: 300));
      await t.tap(find.byKey(const Key('guestFilterButton')));
      await t.pumpAndSettle();
      final surface = t.widget<Material>(
        find.byKey(const Key('glassSheetSurface')),
      );
      expect(surface.color!.a, 1.0);
      expect((surface.color!.a * 255).round(), 255);
      expect(find.byType(BackdropFilter), findsNothing);
      final scheme = Theme.of(
        t.element(find.byKey(const Key('glassSheetSurface'))),
      ).colorScheme;
      expect(
        contrastRatio(scheme.onSurface, surface.color!),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        contrastRatio(scheme.onSurfaceVariant, surface.color!),
        greaterThanOrEqualTo(4.5),
      );
    });
  }

  testWidgets('durations are zero when animations are disabled', (t) async {
    late Duration on, off;
    await t.pumpWidget(
      host(
        Builder(
          builder: (c) {
            off = motionDuration(c);
            return const SizedBox();
          },
        ),
        noAnim: true,
      ),
    );
    expect(off, Duration.zero);
    await t.pumpWidget(
      host(
        Builder(
          builder: (c) {
            on = motionDuration(c);
            return const SizedBox();
          },
        ),
      ),
    );
    expect(on, kStateMotion);
  });

  testWidgets('swap fade is 150 ms, and zero without animations', (t) async {
    late Duration on, off;
    await t.pumpWidget(
      host(
        Builder(
          builder: (c) {
            off = motionDuration(c);
            return const SizedBox();
          },
        ),
        noAnim: true,
      ),
    );
    expect(off, Duration.zero);
    await t.pumpWidget(
      host(
        Builder(
          builder: (c) {
            on = motionDuration(c);
            return const SizedBox();
          },
        ),
      ),
    );
    expect(on, const Duration(milliseconds: 150));
  });

  testWidgets(
    'a content swap shows only the new child at once when animations are off',
    (t) async {
      Widget w(String k) =>
          host(SmoothSwitcher(child: Text(k, key: ValueKey(k))), noAnim: true);
      await t.pumpWidget(w('a'));
      await t.pumpWidget(w('b'));
      await t.pump();
      expect(find.text('a'), findsNothing);
      expect(find.text('b'), findsOneWidget);
    },
  );

  testWidgets('refresh with the same rows keeps them, no extra frame', (
    t,
  ) async {
    final a = [res(1), res(2)];
    Widget w(List<PveResource> g) => host(
      Scaffold(
        body: CustomScrollView(
          slivers: [GuestPanel(guests: g, onSelect: (_) {})],
        ),
      ),
    );
    await t.pumpWidget(w(a));
    await t.pump(const Duration(milliseconds: 300));
    final before = t.element(find.byKey(const ValueKey('guest-qemu 1')));
    await t.pumpWidget(w([res(1), res(2)]));
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('g1'), findsOneWidget);
    expect(find.text('g2'), findsOneWidget);
    expect(t.element(find.byKey(const ValueKey('guest-qemu 1'))), same(before));
  });
}
