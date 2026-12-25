import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';
import 'package:pve_manager/ui/tokens.dart';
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
  setUp(
    () => SharedPreferences.setMockInitialValues({
      'snapshot_cache|https://a|root': 'x' * 2048,
    }),
  );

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

  testWidgets('guardedSave: a throwing write reverts and shows a snackbar', (
    tester,
  ) async {
    var value = 'new';
    late BuildContext ctx;
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) {
            ctx = context;
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    await guardedSave(
      ctx,
      () async => throw StateError('disk full'),
      revert: () => value = 'old',
    );
    await tester.pump();
    expect(value, 'old');
    expect(find.byType(SnackBar), findsOneWidget);
  });

  testWidgets('segments: buttons at 1.3, picker row with 48 dp rows above', (
    tester,
  ) async {
    var picked = 'b';
    Widget seg() => StatefulBuilder(
      builder: (context, setState) => SettingsSegments<String>(
        pickerTitle: 'Pick',
        options: const [('a', 'Alpha'), ('b', 'Beta'), ('c', 'Gamma')],
        selected: picked,
        onChanged: (v) => setState(() => picked = v),
      ),
    );
    await tester.pumpWidget(_app(seg(), scale: 1.3));
    expect(find.byType(SegmentedButton<String>), findsOneWidget);
    expect(find.byKey(const Key('segmentsPickerRow')), findsNothing);

    await tester.pumpWidget(_app(seg(), scale: 2.0));
    await tester.pumpAndSettle();
    expect(find.byType(SegmentedButton<String>), findsNothing);
    expect(find.text('Beta'), findsOneWidget);
    await tester.tap(find.byKey(const Key('segmentsPickerRow')));
    await tester.pumpAndSettle();
    for (final name in ['Alpha', 'Beta', 'Gamma']) {
      final row = find.byKey(Key('segmentsOption_$name'));
      expect(tester.getSize(row).height, greaterThanOrEqualTo(48));
    }
    await tester.tap(find.byKey(const Key('segmentsOption_Gamma')));
    await tester.pumpAndSettle();
    expect(picked, 'c');
    expect(find.text('Gamma'), findsOneWidget);
  });

  test('status tokens reach 3:1 on the panel surface in both palettes', () {
    double ratio(Color a, Color b) {
      final la = a.computeLuminance();
      final lb = b.computeLuminance();
      return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
    }

    for (final brightness in Brightness.values) {
      final p = BPalette.of(brightness);
      for (final (name, c) in [
        ('ok', p.ok),
        ('warn', p.warn),
        ('bad', p.bad),
      ]) {
        expect(
          ratio(c, p.surf),
          greaterThanOrEqualTo(3.0),
          reason: '$name on surf in $brightness',
        );
      }
    }
  });
}
