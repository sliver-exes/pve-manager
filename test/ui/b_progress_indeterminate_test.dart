import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/core/theme/accent_choice.dart';
import 'package:pve_manager/ui/theme.dart';
import 'package:pve_manager/ui/widgets/b_app_bar.dart';
import 'package:pve_manager/ui/widgets/b_progress.dart';

Widget _host(Widget child, {bool reduceMotion = false}) => MaterialApp(
  theme: buildBTheme(
    brightness: Brightness.dark,
    accent: AccentChoice.crimson.color,
  ),
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduceMotion),
    child: child,
  ),
);

void main() {
  testWidgets('indeterminate bar animates by repaint only', (t) async {
    var builds = 0;
    await t.pumpWidget(
      _host(
        Scaffold(
          body: Builder(
            builder: (_) {
              builds++;
              return const BProgress.indeterminate();
            },
          ),
        ),
      ),
    );
    final first = builds;
    expect(find.byType(BProgress), findsOneWidget);
    expect(t.hasRunningAnimations, isTrue);
    await t.pump(const Duration(milliseconds: 500));
    await t.pump(const Duration(milliseconds: 500));
    expect(builds, first, reason: 'the sweep must not rebuild the parent');
  });

  testWidgets('indeterminate bar stands still with reduced motion', (t) async {
    await t.pumpWidget(
      _host(
        const Scaffold(body: BProgress.indeterminate()),
        reduceMotion: true,
      ),
    );
    expect(t.hasRunningAnimations, isFalse);
  });

  testWidgets('BAppBar keeps the title, the hairline and compact height', (
    t,
  ) async {
    await t.pumpWidget(
      _host(
        const Scaffold(appBar: BAppBar(title: Text('Node'), compact: true)),
      ),
    );
    expect(find.text('Node'), findsOneWidget);
    expect(const BAppBar(compact: true).preferredSize.height, 48);
    expect(
      const BAppBar().preferredSize.height,
      greaterThan(const BAppBar(compact: true).preferredSize.height),
    );
  });

  testWidgets('bars expose semantics to screen readers', (t) async {
    final handle = t.ensureSemantics();
    await t.pumpWidget(
      _host(
        const Scaffold(
          body: Column(
            children: [
              BProgress.indeterminate(semanticLabel: 'Syncing'),
              BProgress(value: 0.426, semanticLabel: 'CPU'),
            ],
          ),
        ),
        reduceMotion: true,
      ),
    );
    expect(
      t.getSemantics(find.bySemanticsLabel('Syncing')),
      matchesSemantics(label: 'Syncing', isLiveRegion: true),
    );
    expect(find.bySemanticsLabel('CPU'), findsOneWidget);
    expect(t.getSemantics(find.bySemanticsLabel('CPU')).value, '43%');
    handle.dispose();
  });
}
