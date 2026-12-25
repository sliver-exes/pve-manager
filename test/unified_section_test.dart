import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/core/theme/accent_choice.dart';
import 'package:pve_manager/core/widgets/usage_line.dart';
import 'package:pve_manager/ui/theme.dart';
import 'package:pve_manager/ui/widgets/b_progress.dart';
import 'package:pve_manager/ui/widgets/b_section.dart';

Widget host(Widget child) => MaterialApp(
  theme: buildBTheme(
    brightness: Brightness.dark,
    accent: AccentChoice.crimson.color,
  ),
  home: Scaffold(
    body: ListView(padding: const EdgeInsets.all(16), children: [child]),
  ),
);

void main() {
  testWidgets(
    'a panel with short content is as wide as one with wide content',
    (tester) async {
      tester.view.physicalSize = const Size(412 * 2, 900 * 2);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        host(
          const Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              BPanel(
                key: Key('network'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [Text('eno0 up'), Text('wlp2s0 down')],
                ),
              ),
              SizedBox(height: 16),
              BPanel(
                key: Key('fans'),
                child: Row(
                  children: [
                    Expanded(child: Text('Fan 1')),
                    Text('3000 RPM'),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
      final a = tester.getSize(find.byKey(const Key('network'))).width;
      final b = tester.getSize(find.byKey(const Key('fans'))).width;
      expect(a, b);
      expect(a, 412 - 32);
    },
  );

  testWidgets('usage bars are full width inside a panel', (tester) async {
    tester.view.physicalSize = const Size(412 * 2, 900 * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      host(
        const BPanel(
          child: Column(
            children: [
              UsageLine(label: 'CPU', value: 0.036, text: '3.6%'),
              UsageLine(
                label: 'Memory',
                value: 0.11,
                text: '3.4 GiB / 31.2 GiB',
              ),
              UsageLine(label: 'Root', value: 0.3, text: '28 GiB / 93 GiB'),
            ],
          ),
        ),
      ),
    );
    final bars = find.byType(BProgress);
    expect(bars, findsNWidgets(3));
    for (final e in bars.evaluate()) {
      expect(tester.getSize(find.byWidget(e.widget)).width, greaterThan(100));
    }
    expect(tester.takeException(), isNull);
  });

  test('no source uses the removed glass shims', () {
    final shims = RegExp(
      r'\b(GlassCard|glassCard\w*|AppSection\w*|StatusGlowChip|GlassProgressBar|'
      r'GlassStatusColors|GlassTokens|buildGlassTheme)\b|\.glass\b',
    );
    final offenders = <String>[];
    for (final f in Directory(
      'lib',
    ).listSync(recursive: true).whereType<File>()) {
      if (f.path.endsWith('.dart') && shims.hasMatch(f.readAsStringSync())) {
        offenders.add(f.path);
      }
    }
    expect(offenders, isEmpty, reason: 'use BPanel, StatusPill, buildBTheme');
  });
}
