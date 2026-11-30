import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/data/repositories/snapshot_cache.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';
import 'package:pve_manager/view/settings/cache_settings_section.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('size counts cache entries and clearAll removes only them', () async {
    SharedPreferences.setMockInitialValues({
      'snapshot_cache|https://a|root': '12345',
      'snapshot_cache|https://b|root': '678',
      'dashboard_prefs|x': 'keep',
    });
    expect(await SnapshotCache.instance.sizeBytes(), 8);
    expect(await SnapshotCache.instance.clearAll(), 2);
    expect(await SnapshotCache.instance.sizeBytes(), 0);
    expect((await SharedPreferences.getInstance()).getString('dashboard_prefs|x'), 'keep');
  });

  testWidgets('settings row shows the size and clears on tap', (tester) async {
    SharedPreferences.setMockInitialValues({
      'snapshot_cache|https://a|root': 'x' * 2048,
    });
    await tester.pumpWidget(
      const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: Locale('en'),
        home: Scaffold(body: CacheSettingsSection()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('clearCache')));
    await tester.pumpAndSettle();
    expect(find.text('Offline cache cleared'), findsOneWidget);
    expect(await SnapshotCache.instance.sizeBytes(), 0);
  });
}
