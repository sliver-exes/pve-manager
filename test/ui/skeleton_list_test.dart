import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/core/theme/accent_choice.dart';
import 'package:pve_manager/core/widgets/skeleton_list.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';
import 'package:pve_manager/ui/theme.dart';
import 'package:pve_manager/ui/widgets/b_input.dart';

Widget host(Widget child) => MaterialApp(
  theme: buildBTheme(
    brightness: Brightness.dark,
    accent: AccentChoice.crimson.color,
  ),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('en'),
  home: Scaffold(body: child),
);

void main() {
  testWidgets('the number of animated builders does not grow with the bars', (
    t,
  ) async {
    final builders = find.descendant(
      of: find.byType(SkeletonList),
      matching: find.byType(AnimatedBuilder),
    );
    await t.pumpWidget(host(const SkeletonList(count: 1)));
    final one = builders.evaluate().length;
    await t.pumpWidget(host(const SkeletonList(count: 6)));
    expect(builders.evaluate().length, one);
    await t.pump(const Duration(milliseconds: 500));
    expect(t.takeException(), isNull);
  });

  testWidgets('BInput shows its suffix on an empty, unfocused field', (
    t,
  ) async {
    await t.pumpWidget(
      host(
        BInput(
          label: 'Host',
          suffix: IconButton(
            key: const Key('act'),
            onPressed: () {},
            icon: const Icon(Icons.paste),
          ),
        ),
      ),
    );
    expect(find.byKey(const Key('act')), findsOneWidget);
    expect(t.getRect(find.byKey(const Key('act'))).width, greaterThan(0));
    // A plain InputDecoration.suffix sits under an AnimatedOpacity that is 0
    // until the label floats.
    expect(
      find.ancestor(
        of: find.byKey(const Key('act')),
        matching: find.byType(AnimatedOpacity),
      ),
      findsNothing,
    );
  });
}
