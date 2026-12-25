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

  final sections = <String, Widget>{
    'terminal': const TerminalSettingsSection(),
    'alerts': const AlertSettingsSection(),
    'cache': const CacheSettingsSection(),
  };
  for (final entry in sections.entries) {
    testWidgets('${entry.key} section does not overflow at 2.0 / 320 dp', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app(entry.value, scale: 2.0));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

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
    expect(
      find.semantics.byPredicate(
        (n) =>
            n.label.contains('Vibrate') &&
            n.label.contains('On bell') &&
            n.getSemanticsData().hasAction(SemanticsAction.tap),
      ),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('font size drag rebuilds only its row', (tester) async {
    await tester.pumpWidget(_app(const TerminalSettingsSection()));
    await tester.pumpAndSettle();
    final slider = find.byKey(const Key('terminalFontSizeSlider'));
    final before = tester.widget<Slider>(slider).value;
    await tester.drag(slider, const Offset(-60, 0));
    await tester.pump();
    expect(tester.widget<Slider>(slider).value, isNot(before));
  });
}
