import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/core/theme/accent_choice.dart';
import 'package:pve_manager/core/ui/scroll_padding.dart';
import 'package:pve_manager/core/utils/fix_mojibake.dart';
import 'package:pve_manager/core/widgets/stale_banner.dart';
import 'package:pve_manager/core/widgets/status_pill.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';
import 'package:pve_manager/ui/b_theme_extensions.dart';
import 'package:pve_manager/ui/theme.dart';
import 'package:pve_manager/ui/widgets/b_app_bar.dart';
import 'package:pve_manager/ui/widgets/b_status_dot.dart';

ThemeData theme(Brightness b) =>
    buildBTheme(brightness: b, accent: AccentChoice.crimson.color);

Widget app(Widget home, {Brightness b = Brightness.dark}) => MaterialApp(
  theme: theme(b),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: home,
);

void main() {
  BStatusDot dot(WidgetTester tester) =>
      tester.widget<BStatusDot>(find.byType(BStatusDot));

  testWidgets('P06 task OK pill uses the success colour, not danger', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(const Scaffold(body: StatusPill(status: 'OK'))),
    );
    final s = tester.element(find.byType(StatusPill)).statusColors;
    expect(dot(tester).color, s.ok);
    expect(dot(tester).glow, isFalse);
  });

  testWidgets('P06 warnings are amber and real errors stay red', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(const Scaffold(body: StatusPill(status: 'WARNINGS: 2'))),
    );
    final s = tester.element(find.byType(StatusPill)).statusColors;
    expect(dot(tester).color, s.warn);
    await tester.pumpWidget(
      app(const Scaffold(body: StatusPill(status: 'command failed'))),
    );
    expect(dot(tester).color, s.bad);
  });

  testWidgets('P04/P05 banner toggling keeps child state and never dims', (
    tester,
  ) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    Widget frame(bool stale) => app(
      Scaffold(
        body: StaleBannerFrame(
          stale: stale,
          onRetry: () {},
          child: ListView(
            controller: controller,
            children: [
              for (var i = 0; i < 60; i++)
                SizedBox(height: 60, child: Text('row $i')),
            ],
          ),
        ),
      ),
    );
    await tester.pumpWidget(frame(false));
    controller.jumpTo(500);
    await tester.pump();
    expect(find.byKey(const Key('staleBanner')), findsNothing);

    await tester.pumpWidget(frame(true));
    expect(find.byKey(const Key('staleBanner')), findsOneWidget);
    expect(controller.offset, 500);
    expect(find.byType(Opacity), findsNothing);

    await tester.pumpWidget(frame(false));
    expect(find.byKey(const Key('staleBanner')), findsNothing);
    expect(controller.offset, 500);
  });

  test('P04 a single failed refresh is below the banner threshold', () {
    expect(staleAfterFailures, greaterThan(1));
  });

  test('P12 mojibake is repaired, clean text is left alone', () {
    expect(fixMojibake('â\u0086\u0092 Processing'), '→ Processing');
    expect(fixMojibake('plain ascii'), 'plain ascii');
    expect(fixMojibake('café'), 'café');
    expect(fixMojibake('→ already fine'), '→ already fine');
  });

  testWidgets('P07 status bar icons follow the theme', (tester) async {
    for (final b in Brightness.values) {
      await tester.pumpWidget(
        app(
          const Scaffold(appBar: BAppBar(title: Text('x'))),
          b: b,
        ),
      );
      await tester.pumpAndSettle();
      final bar = tester.widget<AppBar>(find.byType(AppBar));
      expect(
        bar.systemOverlayStyle?.statusBarIconBrightness,
        b == Brightness.light ? Brightness.dark : Brightness.light,
      );
    }
  });

  testWidgets('opaque (terminal) app bars keep the framework default', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(
        const Scaffold(
          appBar: BAppBar(title: Text('x'), backgroundColor: Colors.black),
        ),
      ),
    );
    expect(
      tester.widget<AppBar>(find.byType(AppBar)).systemOverlayStyle,
      isNull,
    );
  });

  test('P17 compact app bar is slimmer than the normal one', () {
    expect(
      const BAppBar(compact: true).preferredSize.height,
      lessThan(const BAppBar().preferredSize.height),
    );
  });

  testWidgets('P03 scroll padding clears the system bottom inset', (
    tester,
  ) async {
    late EdgeInsets padding;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(viewPadding: EdgeInsets.only(bottom: 34)),
        child: Builder(
          builder: (context) {
            padding = pageScrollPadding(context);
            return const SizedBox();
          },
        ),
      ),
    );
    expect(padding.bottom, 16 + 34);
    expect(padding.top, 16);
  });

  test('SystemUiOverlayStyle sanity', () {
    expect(SystemUiOverlayStyle.dark.statusBarIconBrightness, Brightness.dark);
  });
}
