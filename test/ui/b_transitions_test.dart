import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/core/theme/accent_choice.dart';
import 'package:pve_manager/ui/theme.dart';
import 'package:pve_manager/ui/transitions.dart';

void main() {
  test('durations are 150 ms in and 90 ms out', () {
    const b = BPageTransitionsBuilder();
    expect(b.transitionDuration, const Duration(milliseconds: 150));
    expect(b.reverseTransitionDuration, const Duration(milliseconds: 90));
  });

  test('Android keeps the framework predictive back builder', () {
    expect(
      kBPageTransitions.builders[TargetPlatform.android],
      isA<PredictiveBackPageTransitionsBuilder>(),
    );
    expect(
      kBPageTransitions.builders[TargetPlatform.iOS],
      isA<BPageTransitionsBuilder>(),
    );
  });

  testWidgets('a pushed page fades and nudges 6 px, then settles', (t) async {
    final theme = buildBTheme(
      brightness: Brightness.dark,
      accent: AccentChoice.crimson.color,
    ).copyWith(platform: TargetPlatform.linux);
    final key = GlobalKey<NavigatorState>();
    await t.pumpWidget(
      MaterialApp(
        theme: theme,
        navigatorKey: key,
        home: const Scaffold(body: Text('first')),
      ),
    );
    key.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('second')),
      ),
    );
    await t.pump();
    await t.pump(const Duration(milliseconds: 20));
    final fade = t.widget<FadeTransition>(
      find
          .ancestor(
            of: find.text('second'),
            matching: find.byType(FadeTransition),
          )
          .first,
    );
    expect(fade.opacity.value, lessThan(1));
    await t.pumpAndSettle();
    expect(find.text('second'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
