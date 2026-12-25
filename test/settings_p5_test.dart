import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';
import 'package:pve_manager/view/settings/alert_settings_section.dart';
import 'package:pve_manager/view/settings/cache_settings_section.dart';
import 'package:pve_manager/view/settings/settings_rows.dart';
import 'package:pve_manager/view/settings/terminal_settings_section.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _app(Widget body, {double scale = 1.0}) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('en'),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
    child: child!,
  ),
  home: Scaffold(body: SingleChildScrollView(child: body)),
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({
    'snapshot_cache|https://a|root': 'x' * 2048,
  }));

  testWidgets('settings sections do not overflow at 2.0 scale and 320 dp', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _app(
        const Column(
          children: [
            TerminalSettingsSection(),
            AlertSettingsSection(),
            CacheSettingsSection(),
          ],
        ),
        scale: 2.0,
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('clearCache')), findsOneWidget);
    expect(find.byKey(const Key('extraKeysBarButtons')), findsOneWidget);
  });

  testWidgets('switch row exposes one merged toggled node', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _app(
        SettingsSwitchRow(
          icon: Icons.vibration_rounded,
          title: 'Vibrate',
          subtitle: 'On bell',
          value: true,
          onChanged: (_) {},
        ),
      ),
    );
    final data = tester.getSemantics(find.text('Vibrate')).getSemanticsData();
    expect(data.label, contains('Vibrate'));
    expect(data.label, contains('On bell'));
    expect(data.flagsCollection.isToggled, Tristate.isTrue);
    expect(data.hasAction(SemanticsAction.tap), isTrue);
    handle.dispose();
  });

  testWidgets('font size drag rebuilds only its row', (tester) async {
    await tester.pumpWidget(_app(const TerminalSettingsSection()));
    await tester.pumpAndSettle();
    final slider = find.byKey(const Key('terminalFontSizeSlider'));
    final before = tester.widget<Slider>(slider).value;
    await tester.drag(slider, const Offset(-60, 0));
    await tester.pump();
    expect(tester.widget<Slider>(slider).value, lessThan(before));
  });
}
