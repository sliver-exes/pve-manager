import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/data/models/dashboard_prefs.dart';
import 'package:pve_manager/data/models/pve_resource.dart';
import 'package:pve_manager/data/repositories/app_settings_repository.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';
import 'package:pve_manager/view/dashboard/widgets/guest_panel.dart';
import 'package:shared_preferences/shared_preferences.dart';

PveResource g(int vmid, String status, String tags) => PveResource.fromJson({
  'type': 'qemu',
  'vmid': vmid,
  'name': 'vm$vmid',
  'node': 'n1',
  'status': status,
  'tags': tags,
});

void main() {
  test('prefs encode and decode, bad data falls back', () {
    const p = DashboardPrefs(status: 'running', tags: ['prod'], node: 'pve1', tasksTab: 1);
    final back = DashboardPrefs.decode(p.encode());
    expect((back.status, back.tags.join(), back.node, back.tasksTab), ('running', 'prod', 'pve1', 1));
    expect(DashboardPrefs.decode('not json').status, 'all');
    expect(DashboardPrefs.decode(null).tasksTab, 0);
  });

  test('repository keeps state per server', () async {
    SharedPreferences.setMockInitialValues({});
    final repo = AppSettingsRepository.instance;
    await repo.setDashboardPrefs('a|root', const DashboardPrefs(tags: ['x']));
    expect((await repo.getDashboardPrefs('a|root')).tags, ['x']);
    expect((await repo.getDashboardPrefs('b|root')).tags, isEmpty);
  });

  testWidgets('guest panel restores and reports its filters', (tester) async {
    DashboardPrefs? saved;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CustomScrollView(
            slivers: [
              GuestPanel(
                guests: [g(1, 'running', 'prod'), g(2, 'stopped', 'prod'), g(3, 'running', 'db')],
                onSelect: (_) {},
                initial: const DashboardPrefs(tags: ['prod']),
                onChanged: (p) => saved = p,
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.text('vm1'), findsOneWidget);
    expect(find.text('vm3'), findsNothing);
    await tester.tap(find.byKey(const Key('guestFilterButton')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('guestStatusChip-running')));
    await tester.pumpAndSettle();
    expect(saved?.status, 'running');
    expect(saved?.tags, ['prod']);
    expect(find.text('vm2'), findsNothing);
  });
}
