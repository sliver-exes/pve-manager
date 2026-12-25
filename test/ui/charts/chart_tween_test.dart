import 'dart:ui' show Color, Rect;

import 'package:flutter/painting.dart' show TextStyle;
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/ui/charts/chart_data.dart';
import 'package:pve_manager/ui/charts/chart_painter.dart';
import 'package:pve_manager/ui/tokens.dart';

void main() {
  const plot = Rect.fromLTWH(40, 10, 300, 100);

  ChartSeries series(List<double> v, int firstStamp) => ChartSeries(
    values: v,
    timestamps: [for (var i = 0; i < v.length; i++) firstStamp + i * 60],
    maxValue: 100,
  );

  test('a rolling window aligns by timestamp', () {
    final a = series([10, 20, 30, 40], 1000);
    final shifted = series([20, 30, 40, 50], 1060);
    final appended = series([10, 20, 30, 40, 50], 1000);
    final other = series([1, 2, 3, 4], 9000);
    expect(chartShift(a, shifted), 1);
    expect(chartShift(a, appended), 0);
    expect(chartShift(a, other), isNull);
    expect(chartTweenable([a], [shifted]), isTrue);
    expect(chartTweenable([a], [other]), isFalse);
    expect(chartTweenable([a], [a, a]), isFalse);
  });

  test('an appended point grows out of the last old point', () {
    final a = series([10, 20, 30, 40], 1000);
    final b = series([10, 20, 30, 40, 50], 1000);
    final start = tweenChartLines(plot, [a], [b], 100, 0).single;
    final old = buildChartLines(plot, [a], [a.values], 100).single;
    expect(start.end.dy, closeTo(old.end.dy, 1e-6));
    expect(start.end.dx, closeTo(old.end.dx, 1e-6));
    final done = tweenChartLines(plot, [a], [b], 100, 1).single;
    final target = buildChartLines(plot, [b], [b.values], 100).single;
    expect(done.end.dx, closeTo(target.end.dx, 1e-6));
    expect(done.end.dy, closeTo(target.end.dy, 1e-6));
  });

  test('a shifted window moves every sample from its old place', () {
    final a = series([10, 20, 30, 40], 1000);
    final b = series([20, 30, 40, 50], 1060);
    final mid = tweenChartLines(plot, [a], [b], 100, 0.5).single;
    final end = tweenChartLines(plot, [a], [b], 100, 1).single;
    final target = buildChartLines(plot, [b], [b.values], 100).single;
    expect(end.end.dx, closeTo(target.end.dx, 1e-6));
    expect(mid.end.dy, lessThan(plot.bottom));
  });

  test('old samples stay on their old scale until the end', () {
    final a = ChartSeries(
      values: const [50, 50],
      timestamps: const [1000, 1060],
      maxValue: 50,
    );
    final b = ChartSeries(
      values: const [50, 50],
      timestamps: const [1000, 1060],
      maxValue: 100,
    );
    final start = tweenChartLines(plot, [a], [b], 100, 0, prevTop: 50).single;
    expect(start.end.dy, closeTo(plot.top, 1e-6));
    final done = tweenChartLines(plot, [a], [b], 100, 1, prevTop: 50).single;
    expect(done.end.dy, closeTo(plot.top + plot.height / 2, 1e-6));
  });

  test('an interrupted tween restarts from the current picture', () {
    final a = ChartSeries(
      values: const [10, 20, 30],
      timestamps: const [1000, 1060, 1120],
      maxValue: 100,
    );
    final b = ChartSeries(
      values: const [10, 20, 90],
      timestamps: const [1000, 1060, 1120],
      maxValue: 100,
    );
    final snap = chartSnapshot([a], [b], 0.5);
    expect(snap.single.values.last, closeTo(60, 1e-9));
    final mid = tweenChartLines(plot, [a], [b], 100, 0.5).single;
    final fromSnap = tweenChartLines(plot, snap, snap, 100, 0).single;
    expect(fromSnap.end.dy, closeTo(mid.end.dy, 1e-6));
  });

  test('the crosshair dashes are one path per plot size', () {
    final cache = ChartCache();
    final first = cache.dashPath(plot);
    expect(identical(cache.dashPath(plot), first), isTrue);
    expect(
      identical(cache.dashPath(const Rect.fromLTWH(40, 10, 300, 90)), first),
      isFalse,
    );
    final box = first.getBounds();
    expect(box.top, plot.top);
    expect(box.bottom, closeTo(plot.bottom - 1, 3.1));
  });

  test('the tooltip outline reaches 3:1 on both palettes', () {
    for (final p in [BPalette.light, BPalette.dark]) {
      final c = chartBoundaryColor(p.surf, [p.line, p.fg3, p.fg3Text, p.fg2]);
      expect(chartContrast(c, p.surf), greaterThanOrEqualTo(3), reason: '$p');
    }
  });

  test('paints are built once per style and series count', () {
    final cache = ChartCache();
    const style = ChartStyle(
      colors: [Color(0xFFF0701A), Color(0xFF5E9BF0)],
      gridColor: Color(0xFF222222),
      labelColor: Color(0xFF999999),
      surfaceColor: Color(0xFF111111),
      valueLabel: _label,
      textStyle: TextStyle(),
      tooltipFill: Color(0xFF111111),
      tooltipBorder: Color(0xFF222222),
      valueColor: Color(0xFFFFFFFF),
    );
    final first = cache.paintsFor(style, 2);
    expect(identical(cache.paintsFor(style, 2), first), isTrue);
    expect(identical(cache.paintsFor(style, 3), first), isFalse);
  });
}

String _label(double v) => '$v';
