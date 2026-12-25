import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/app/pve_manager_app.dart';
import 'package:pve_manager/core/settings/app_preferences.dart';
import 'package:pve_manager/core/ui/glass_card.dart';
import 'package:pve_manager/core/ui/glass_tokens.dart';
import 'package:pve_manager/core/ui/status_glow_chip.dart';
import 'package:pve_manager/core/widgets/status_pill.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';
import 'package:pve_manager/ui/tokens.dart';
import 'package:pve_manager/ui/widgets/b_app_bar.dart';
import 'package:pve_manager/ui/widgets/b_dialog.dart';
import 'package:pve_manager/ui/widgets/b_sheet.dart';
import 'package:pve_manager/view/settings/settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget host(
  Widget home, {
  bool reduce = false,
  Brightness b = Brightness.dark,
}) {
  return MaterialApp(
    theme: buildGlassTheme(
      brightness: b,
      accent: AccentChoice.crimson,
      reduceTransparency: reduce,
    ),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('en'),
    home: home,
  );
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final reduce in [false, true]) {
    group('glass theme, reduce transparency = $reduce', () {
      testWidgets('app home renders', (tester) async {
        await tester.pumpWidget(const PveManagerApp());
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text('PVE Manager'), findsOneWidget);
        // Direction B: a flat near-black page, no gradient backdrop.
        final ctx = tester.element(find.text('PVE Manager'));
        expect(
          Theme.of(ctx).scaffoldBackgroundColor,
          Theme.of(ctx).brightness == Brightness.dark
              ? BPalette.dark.bg
              : BPalette.light.bg,
        );
      });

      testWidgets('settings screen renders with appearance controls', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(800, 3000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          host(
            SettingsScreen(
              autoRefreshIntervalListenable: ValueNotifier(
                const Duration(seconds: 10),
              ),
              onAutoRefreshIntervalChanged: (_) {},
            ),
            reduce: reduce,
          ),
        );
        await tester.pump(const Duration(milliseconds: 300));
        expect(
          find.byKey(const Key('reduceTransparencySwitch')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('accent_crimson')), findsOneWidget);
        expect(find.byKey(const Key('terminalFontTile')), findsOneWidget);
        expect(find.byKey(const Key('displaySizeSlider')), findsOneWidget);
      });

      testWidgets('cards, chips and banners render in both brightnesses', (
        tester,
      ) async {
        for (final b in Brightness.values) {
          await tester.pumpWidget(
            host(
              Scaffold(
                appBar: const BAppBar(title: Text('Title')),
                body: ListView(
                  children: [
                    const GlassCard(child: Text('card')),
                    const StatusPill(status: 'running'),
                    const StatusPill(status: 'stopped'),
                    const StatusGlowChip(
                      label: 'warn',
                      color: GlassStatusColors.warning,
                    ),
                    const GlassProgressBar(value: 0.4),
                  ],
                ),
              ),
              reduce: reduce,
              b: b,
            ),
          );
          await tester.pump();
          expect(find.text('card'), findsOneWidget);
          expect(find.text('Running'), findsOneWidget);
          // Direction B draws no blur anywhere, with or without the reduce
          // transparency setting.
          expect(find.byType(BackdropFilter), findsNothing);
        }
      });

      testWidgets('dialog and sheet open', (tester) async {
        late BuildContext ctx;
        await tester.pumpWidget(
          host(
            Builder(
              builder: (c) {
                ctx = c;
                return const Scaffold(body: SizedBox());
              },
            ),
            reduce: reduce,
          ),
        );
        showBDialog<void>(
          context: ctx,
          builder: (_) => const AlertDialog(content: Text('dialog body')),
        );
        await tester.pumpAndSettle();
        expect(find.text('dialog body'), findsOneWidget);
        expect(find.byType(BackdropFilter), findsNothing);
        Navigator.of(ctx).pop();
        await tester.pumpAndSettle();
        showBSheet<void>(
          context: ctx,
          builder: (_) => const SizedBox(height: 80, child: Text('sheet body')),
        );
        await tester.pumpAndSettle();
        expect(find.text('sheet body'), findsOneWidget);
        expect(find.byType(BackdropFilter), findsNothing);
      });
    });
  }

  testWidgets('accent and reduce transparency settings apply live', (
    tester,
  ) async {
    final prefs = AppPreferences.instance;
    prefs.setAccent(AccentChoice.cyan);
    prefs.setReduceTransparency(true);
    await tester.pumpWidget(const PveManagerApp());
    await tester.pump(const Duration(milliseconds: 500));
    final ctx = tester.element(find.text('PVE Manager'));
    expect(ctx.glass.reduceTransparency, isTrue);
    expect(
      ctx.glass.accent.toARGB32(),
      isNot(AccentChoice.crimson.color.toARGB32()),
    );
    prefs
      ..setAccent(AccentChoice.defaultChoice)
      ..setReduceTransparency(false);
  });

  test('reduce transparency is still honoured: the scrim gets denser', () {
    final normal = buildGlassTheme(
      brightness: Brightness.dark,
      accent: AccentChoice.crimson,
      reduceTransparency: false,
    ).extension<GlassTokens>()!;
    final reduced = buildGlassTheme(
      brightness: Brightness.dark,
      accent: AccentChoice.crimson,
      reduceTransparency: true,
    ).extension<GlassTokens>()!;
    expect(reduced.reduceTransparency, isTrue);
    expect(reduced.scrim.a, greaterThan(normal.scrim.a));
  });

  test('the default accent is the PVE brand orange', () {
    expect(AccentChoice.defaultChoice.color, AppAccent.color);
  });

  test('accent names round-trip and default is crimson', () {
    expect(AccentChoice.defaultChoice, AccentChoice.crimson);
    expect(AccentChoice.fromName('green'), AccentChoice.green);
    expect(AccentChoice.fromName('nope'), AccentChoice.crimson);
  });
}
