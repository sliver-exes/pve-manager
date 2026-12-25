import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/data/models/dashboard_prefs.dart';
import 'package:pve_manager/data/models/pve_resource.dart';
import 'package:pve_manager/data/repositories/app_settings_repository.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';
import 'package:pve_manager/view/dashboard/widgets/guest_panel.dart';
import 'package:shared_preferences/shared_preferences.dart';

PveResource g(int vmid, String name, String status, String tags) =>
    PveResource.fromJson({
      'type': 'qemu',
      'vmid': vmid,
      'name': name,
      'node': 'n1',
      'status': status,
      'tags': tags,
    });

Widget host(List<PveResource> guests, {ValueChanged<DashboardPrefs>? onChanged}) =>
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: Scaffold(
        body: CustomScrollView(
          slivers: [
            GuestPanel(
              guests: guests,
              onSelect: (_) {},
              onChanged: onChanged,
            ),
          ],
        ),
      ),
    );

void main() {
  final all = [
    g(30, 'alpha', 'running', 'web;prod'),
    g(10, 'zeta', 'stopped', 'db'),
    g(20, 'beta', 'running', 'prod'),
  ];

  List<String> order(WidgetTester t) => [
    for (final n in ['alpha', 'zeta', 'beta']) n,
  ]..sort((a, b) => t.getTopLeft(find.text(a)).dy.compareTo(t.getTopLeft(find.text(b)).dy));

  test('VMID sort is ascending and is the default', () {
    expect(sortGuests(all, GuestSort.vmid).map((e) => e.vmid), [10, 20, 30]);
    expect(const DashboardPrefs().sort, 'vmid');
    expect(DashboardPrefs.decode(null).sort, 'vmid');
  });

  test('multi-tag filter matches any selected tag; legacy tag migrates', () {
    expect(filterGuests(all, tags: ['db', 'web']).map((e) => e.vmid), [30, 10]);
    expect(DashboardPrefs.decode('{"tag":"prod"}').tags, ['prod']);
  });

  test('sort choice is remembered per server', () async {
    SharedPreferences.setMockInitialValues({});
    final repo = AppSettingsRepository.instance;
    await repo.setDashboardPrefs('a|root', const DashboardPrefs(sort: 'cpu'));
    expect((await repo.getDashboardPrefs('a|root')).sort, 'cpu');
    expect((await repo.getDashboardPrefs('b|root')).sort, 'vmid');
  });

  testWidgets('list shows no tag chips; default order is by VMID', (t) async {
    await t.pumpWidget(host(all));
    expect(find.byKey(const Key('guestTagChip-prod')), findsNothing);
    expect(find.text('prod'), findsNothing);
    expect(find.byKey(const Key('guestFilteredBar')), findsNothing);
    expect(order(t), ['zeta', 'beta', 'alpha']);
  });

  testWidgets('Filter sheet filters, shows Filtered + Clear, sorts', (t) async {
    DashboardPrefs? saved;
    await t.pumpWidget(host(all, onChanged: (p) => saved = p));
    await t.tap(find.byKey(const Key('guestFilterButton')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('guestSortChip-vmid')), findsOneWidget);
    await t.tap(find.byKey(const Key('guestTagChip-prod')));
    await t.tap(find.byKey(const Key('guestTagChip-db')));
    await t.pump();
    expect(saved?.tags, ['prod', 'db']);
    await t.tap(find.byKey(const Key('guestStatusChip-running')));
    await t.pump();
    await t.tap(find.byKey(const Key('guestSortChip-name')));
    await t.pump();
    expect(saved?.sort, 'name');
    await t.tapAt(const Offset(5, 5)); // dismiss the sheet
    await t.pumpAndSettle();
    expect(find.text('zeta'), findsNothing);
    expect(find.text('alpha'), findsOneWidget);
    expect(find.byKey(const Key('guestFilteredBar')), findsOneWidget);

    await t.tap(find.byKey(const Key('guestClearFilters')));
    await t.pump();
    expect(find.byKey(const Key('guestFilteredBar')), findsNothing);
    expect(find.text('zeta'), findsOneWidget);
    expect(saved?.tags, isEmpty);
    expect(saved?.status, 'all');
  });
}
