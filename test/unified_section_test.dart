import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/core/ui/app_section.dart';
import 'package:pve_manager/core/ui/glass_tokens.dart';
import 'package:pve_manager/core/ui/status_glow_chip.dart';
import 'package:pve_manager/core/widgets/usage_line.dart';

Widget host(Widget child) => MaterialApp(
  theme: buildGlassTheme(
    brightness: Brightness.dark,
    accent: AccentChoice.crimson,
    reduceTransparency: false,
  ),
  home: Scaffold(body: ListView(padding: const EdgeInsets.all(16), children: [child])),
);

void main() {
  testWidgets('a card with short content is as wide as one with wide content', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412 * 2, 900 * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      host(
        Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            AppSection(
              key: const Key('network'),
              title: 'Network',
              icon: Icons.lan_rounded,
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [Text('eno0 up'), Text('wlp2s0 down')],
              ),
            ),
            const SizedBox(height: 16),
            AppSection(
              key: const Key('fans'),
              title: 'Fans',
              icon: Icons.air_rounded,
              child: Row(children: const [Expanded(child: Text('Fan 1')), Text('3000 RPM')]),
            ),
          ],
        ),
      ),
    );
    final a = tester.getSize(find.byKey(const Key('network'))).width;
    final b = tester.getSize(find.byKey(const Key('fans'))).width;
    expect(a, b);
    expect(a, 412 - 32);
  });

  testWidgets('usage bars are full width inside a section', (tester) async {
    tester.view.physicalSize = const Size(412 * 2, 900 * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      host(
        AppSection(
          title: 'Resource usage',
          icon: Icons.speed_rounded,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: const [
              UsageLine(label: 'CPU', value: 0.036, text: '3.6%'),
              UsageLine(label: 'Memory', value: 0.11, text: '3.4 GiB / 31.2 GiB'),
              UsageLine(label: 'Root', value: 0.3, text: '28 GiB / 93 GiB'),
            ],
          ),
        ),
      ),
    );
    final bars = find.byType(GlassProgressBar);
    expect(bars, findsNWidgets(3));
    for (final e in bars.evaluate()) {
      expect(tester.getSize(find.byWidget(e.widget)).width, greaterThan(100));
    }
    expect(tester.takeException(), isNull);
  });

  test('no screen builds a bare GlassCard or a one-off card decoration', () {
    final offenders = <String>[];
    for (final dir in ['lib/view', 'lib/core/widgets']) {
      for (final f in Directory(dir).listSync(recursive: true).whereType<File>()) {
        if (!f.path.endsWith('.dart') ||
            f.path.contains('terminal') ||
            f.path.contains('skeleton')) {
          continue;
        }
        final text = f.readAsStringSync();
        if (text.contains('GlassCard(')) {
          offenders.add(f.path);
        }
      }
    }
    expect(offenders, isEmpty, reason: 'use AppSection: $offenders');
  });
}
