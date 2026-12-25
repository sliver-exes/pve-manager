import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/data/models/pve_resource.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';
import 'package:pve_manager/ui/widgets/b_row.dart';
import 'package:pve_manager/view/dashboard/widgets/guest_panel.dart';

PveResource _guest(int vmid) => PveResource.fromJson({
  'type': 'qemu',
  'vmid': vmid,
  'name': 'vm$vmid',
  'node': 'n1',
  'status': 'running',
});

Widget _host(List<PveResource> guests) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('en'),
  home: Scaffold(
    body: CustomScrollView(
      slivers: [GuestPanel(guests: guests, onSelect: (_) {})],
    ),
  ),
);

void main() {
  final guests = [for (var i = 100; i < 400; i++) _guest(i)];

  testWidgets('builds only the rows near the viewport', (tester) async {
    await tester.pumpWidget(_host(guests));
    final built = find.byType(BRow).evaluate().length;
    expect(built, greaterThan(0));
    expect(built, lessThan(guests.length ~/ 4));
  });

  testWidgets('waits for a pause in typing before filtering', (tester) async {
    await tester.pumpWidget(_host(guests));
    final field = find.byKey(const Key('guestSearchField'));

    await tester.enterText(field, 'vm1');
    await tester.enterText(field, 'vm109');
    await tester.pump(kGuestSearchDebounce ~/ 2);
    expect(find.text('vm100'), findsOneWidget);

    await tester.pump(kGuestSearchDebounce);
    expect(find.text('vm100'), findsNothing);
    expect(find.byType(BRow), findsOneWidget);
  });

  testWidgets('a filter change swaps the rows without a crossfade', (
    tester,
  ) async {
    await tester.pumpWidget(_host(guests));
    await tester.enterText(find.byKey(const Key('guestSearchField')), 'vm399');
    await tester.pump(kGuestSearchDebounce);
    await tester.pump();

    expect(find.byType(BRow), findsOneWidget);
    expect(find.text('vm100'), findsNothing);
  });

  testWidgets('a cached row selects the newest resource on tap', (
    tester,
  ) async {
    PveResource? picked;
    Widget host(PveResource g) => MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: Scaffold(
        body: CustomScrollView(
          slivers: [GuestPanel(guests: [g], onSelect: (r) => picked = r)],
        ),
      ),
    );
    PveResource withCpu(double cpu) => PveResource.fromJson({
      'type': 'qemu',
      'vmid': 100,
      'name': 'vm100',
      'node': 'n1',
      'status': 'running',
      'cpu': cpu,
    });

    await tester.pumpWidget(host(withCpu(0.1)));
    await tester.pumpWidget(host(withCpu(0.9)));
    await tester.tap(find.byType(BRow).first);
    expect(picked?.cpu, 0.9);
  });
}
