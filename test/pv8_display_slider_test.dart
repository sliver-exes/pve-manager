import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/core/settings/app_preferences.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';
import 'package:pve_manager/view/settings/appearance_settings_section.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('dragging the display size slider notifies the app root once, '
      'on release, and writes once', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = AppPreferences.instance;
    await prefs.load();
    var rootNotifications = 0;
    void onRoot() => rootNotifications++;
    prefs.addListener(onRoot);
    addTearDown(() {
      prefs.removeListener(onRoot);
      prefs.setDisplayScale(1);
    });

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(
          body: SingleChildScrollView(child: AppearanceSettingsSection()),
        ),
      ),
    );
    final slider = find.byKey(const Key('displaySizeSlider'));
    final gesture = await tester.startGesture(tester.getCenter(slider));
    for (var i = 0; i < 20; i++) {
      await gesture.moveBy(const Offset(4, 0));
      await tester.pump();
    }
    expect(rootNotifications, 0, reason: 'no root rebuild while dragging');
    expect(prefs.displayScaleListenable.value, greaterThan(1));
    final store = await SharedPreferences.getInstance();
    expect(store.getDouble('display_scale'), isNull, reason: 'no write yet');

    await gesture.up();
    await tester.pump();
    expect(rootNotifications, 1);
    expect(prefs.displayScale, prefs.displayScaleListenable.value);
    await tester.pump(Duration.zero);
    expect(store.getDouble('display_scale'), prefs.displayScale);
  });

  testWidgets('a keyboard step on the slider is saved without a drag end',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = AppPreferences.instance;
    await prefs.load();
    addTearDown(() => prefs.setDisplayScale(1));
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(
          body: SingleChildScrollView(child: AppearanceSettingsSection()),
        ),
      ),
    );
    final slider = tester.widget<Slider>(find.byKey(const Key('displaySizeSlider')));
    slider.onChanged!(1.2);
    await tester.pump(Duration.zero);
    expect(prefs.displayScale, 1.2);
  });
}
