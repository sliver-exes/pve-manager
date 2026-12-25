import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/app/pve_manager_app.dart';
import 'package:pve_manager/core/settings/app_preferences.dart';
import 'package:pve_manager/core/theme/accent_choice.dart';
import 'package:pve_manager/core/theme/app_tokens.dart';
import 'package:pve_manager/ui/b_theme_extensions.dart';
import 'package:pve_manager/ui/theme.dart';
import 'package:pve_manager/ui/tokens.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('BThemeCache hands out the identical ThemeData per key', () {
    final cache = BThemeCache();
    ThemeData build(AccentChoice accent) => cache.putIfAbsent((
      Brightness.dark,
      accent,
    ), () => buildBTheme(brightness: Brightness.dark, accent: accent.color));
    final a = build(AccentChoice.cyan);
    final b = build(AccentChoice.cyan);
    final c = build(AccentChoice.purple);
    expect(identical(a, b), isTrue);
    expect(identical(a, c), isFalse);
    expect(cache.length, 2);
  });

  testWidgets('three non-theme pref changes keep the very same Theme', (
    t,
  ) async {
    final prefs = AppPreferences.instance;
    await t.pumpWidget(const PveManagerApp());
    await t.pump(const Duration(milliseconds: 500));
    final ctx = t.element(find.text('PVE Manager'));
    final before = Theme.of(ctx);
    prefs
      ..previewDisplayScale(1.1)
      ..commitDisplayScale(1.2);
    await t.pump();
    prefs.commitDisplayScale(0.9);
    await t.pump();
    prefs.commitDisplayScale(1.0);
    await t.pump();
    final after = Theme.of(t.element(find.text('PVE Manager')));
    expect(identical(after, before), isTrue);
  });

  testWidgets('display scale previews scale the text without notifying', (
    t,
  ) async {
    final prefs = AppPreferences.instance;
    var notified = 0;
    void listener() => notified++;
    prefs.addListener(listener);
    addTearDown(() => prefs.removeListener(listener));
    await t.pumpWidget(const PveManagerApp());
    await t.pump(const Duration(milliseconds: 500));
    var scaler = MediaQuery.textScalerOf(t.element(find.text('PVE Manager')));
    final base = scaler.scale(10);
    for (var i = 0; i < 20; i++) {
      prefs.previewDisplayScale(0.85 + i * 0.02);
      await t.pump();
    }
    expect(notified, 0);
    scaler = MediaQuery.textScalerOf(t.element(find.text('PVE Manager')));
    expect(scaler.scale(10), isNot(base));
    prefs.commitDisplayScale(1.0);
    await t.pump();
  });

  group('contrast of the B tokens', () {
    for (final p in [BPalette.dark, BPalette.light]) {
      final name = identical(p, BPalette.dark) ? 'dark' : 'light';
      test('small text grey is 4.5:1 on every surface ($name)', () {
        for (final bg in [p.bg, p.surf, p.surf2]) {
          expect(contrastRatio(p.fg3Text, bg), greaterThanOrEqualTo(4.5));
          expect(contrastRatio(p.fg2, bg), greaterThanOrEqualTo(4.5));
          expect(contrastRatio(p.fg, bg), greaterThanOrEqualTo(7));
        }
        expect(contrastRatio(p.fg3, p.bg), greaterThanOrEqualTo(3));
      });
      test('status colours are 4.5:1 on bg and surf ($name)', () {
        for (final c in [p.ok, p.warn, p.bad]) {
          expect(contrastRatio(c, p.bg), greaterThanOrEqualTo(4.5));
          expect(contrastRatio(c, p.surf), greaterThanOrEqualTo(4.5));
        }
      });
    }
    test('the PVE accent reads on the dark page and carries its ink', () {
      expect(
        contrastRatio(AppAccent.color, BPalette.dark.bg),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        contrastRatio(AppAccent.ink, AppAccent.color),
        greaterThanOrEqualTo(4.5),
      );
      expect(onAccentFor(AppAccent.color), AppAccent.ink);
    });
  });

  test('theme maps the token table', () {
    final t = buildBTheme(
      brightness: Brightness.dark,
      accent: AccentChoice.crimson.color,
    );
    expect(t.scaffoldBackgroundColor, BPalette.dark.bg);
    expect(t.colorScheme.surface, BPalette.dark.bg);
    expect(t.colorScheme.outlineVariant, BPalette.dark.line);
    expect(t.cardTheme.elevation, 0);
    expect(t.colorScheme.primary, AppAccent.color);
    expect(t.colorScheme.onPrimary, AppAccent.ink);
    expect(t.extension<BColors>()!.accent, AppAccent.color);
    expect(t.extension<StatusColors>()!.ok, BPalette.dark.ok);
    expect(t.extension<ChartColors>()!.series1, AppAccent.chart1);
    expect(t.textTheme.labelSmall?.fontFamily, kMonoFamily);
  });

  test('lib has no BackdropFilter or ImageFilter', () {
    final hits = <String>[];
    for (final f in Directory(
      'lib',
    ).listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart') || f.path.contains('/lib/src/rust/')) {
        continue;
      }
      final text = f.readAsStringSync();
      for (final line in text.split('\n')) {
        final code = line.trimLeft();
        if (code.startsWith('//')) {
          continue;
        }
        if (code.contains('BackdropFilter(') || code.contains('ImageFilter.')) {
          hits.add('${f.path}: $code');
        }
      }
    }
    expect(hits, isEmpty);
  });

  test('gauge warning and danger fills keep 3:1 against the track', () {
    double ratio(Color a, Color b) {
      final l1 = a.computeLuminance();
      final l2 = b.computeLuminance();
      return (l1 > l2 ? l1 + 0.05 : l2 + 0.05) /
          (l1 > l2 ? l2 + 0.05 : l1 + 0.05);
    }

    for (final brightness in Brightness.values) {
      final p = BPalette.of(brightness);
      for (final v in [0.8, 0.95]) {
        final fill = AppGauge.fill(p.fg, v, p);
        expect(
          ratio(fill, p.track),
          greaterThanOrEqualTo(3),
          reason: '$brightness at $v',
        );
      }
    }
  });
}
