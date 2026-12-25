import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/core/terminal/terminal_keys.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';
import 'package:pve_manager/view/local_terminal_screen.dart';
import 'package:pve_manager/view/terminal_visuals.dart';

/// Mirrors how LocalTerminalScreen places the bar: Scaffold without
/// resize, bar Positioned at bottom = navPad (keyboard closed).
Widget _host(double navPad) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: MediaQuery(
    data: MediaQueryData(
      size: const Size(400, 800),
      padding: EdgeInsets.only(bottom: navPad),
      viewPadding: EdgeInsets.only(bottom: navPad),
    ),
    child: Scaffold(
      resizeToAvoidBottomInset: false,
      body: Stack(
        children: [
          Positioned(
            left: 0,
            right: 0,
            bottom: navPad,
            child: TerminalExtraKeysBar(
              key: const Key('bar'),
              ctrl: StickyState.off,
              alt: StickyState.off,
              onKey: (_) {},
              onText: (_) {},
              onToggleCtrl: () {},
              onToggleAlt: () {},
              onFocusKeyboard: () {},
              onToggleKeyboard: () {},
            ),
          ),
        ],
      ),
    ),
  ),
);

void main() {
  for (final navPad in [0.0, 48.0]) {
    testWidgets(
      'bar is two rows high and sits on the nav bar (inset $navPad)',
      (tester) async {
        tester.view
          ..devicePixelRatio = 1
          ..physicalSize = const Size(400, 800);
        addTearDown(tester.view.reset);
        await tester.pumpWidget(_host(navPad));
        final rect = tester.getRect(find.byKey(const Key('bar')));
        // ignore: avoid_print
        print('navPad=$navPad height=${rect.height} bottom=${rect.bottom}');
        expect(rect.height, 2 * terminalShortcutCellExtent);
        expect(rect.bottom, 800 - navPad);
      },
    );
  }
}
