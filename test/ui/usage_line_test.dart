import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/core/theme/accent_choice.dart';
import 'package:pve_manager/core/widgets/usage_line.dart';
import 'package:pve_manager/ui/theme.dart';
import 'package:pve_manager/ui/widgets/b_progress.dart';

Widget host(Widget child, {double scale = 1, double width = 400}) =>
    MaterialApp(
      theme: buildBTheme(
        brightness: Brightness.dark,
        accent: AccentChoice.crimson.color,
      ),
      builder: (context, c) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
        child: c!,
      ),
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(width: width, child: child),
        ),
      ),
    );

void main() {
  testWidgets('one semantics node carries label and value', (t) async {
    final handle = t.ensureSemantics();
    await t.pumpWidget(
      host(
        const UsageLine(label: 'Memory', value: 0.4, text: '3.4 GiB / 31 GiB'),
      ),
    );
    final node = t.getSemantics(find.bySemanticsLabel('Memory'));
    expect(node.label, 'Memory');
    expect(node.value, '3.4 GiB / 31 GiB');
    expect(find.bySemanticsLabel('3.4 GiB / 31 GiB'), findsNothing);
    handle.dispose();
  });

  testWidgets('uses BProgress for the bar', (t) async {
    await t.pumpWidget(
      host(const UsageLine(label: 'CPU', value: 0.95, text: '95%')),
    );
    expect(find.byType(BProgress), findsOneWidget);
    expect(t.widget<BProgress>(find.byType(BProgress)).value, 0.95);
  });

  for (final loading in [false, true]) {
    testWidgets('no overflow at scale 2.0 on 320 dp (loading: $loading)', (
      t,
    ) async {
      await t.pumpWidget(
        host(
          UsageLine(
            label: 'Memory used by virtual machines',
            value: 0.5,
            text: '123.45 GiB / 512.00 GiB (24%)',
            isLoading: loading,
          ),
          scale: 2,
          width: 320,
        ),
      );
      expect(t.takeException(), isNull);
    });
  }
}
