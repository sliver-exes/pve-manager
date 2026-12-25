import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/ui/charts/chart_data.dart';
import 'package:pve_manager/ui/charts/chart_painter.dart';

String _bytes(double v) =>
    '${(v / 1024 / 1024 / 1024).toStringAsFixed(1)} GiB/s';

ChartStyle _style(TextScaler scaler) => ChartStyle(
  colors: const [Color(0xFFF0701A)],
  gridColor: const Color(0xFF222222),
  labelColor: const Color(0xFF999999),
  surfaceColor: const Color(0xFF111111),
  valueLabel: _bytes,
  textStyle: const TextStyle(fontSize: 11),
  tooltipFill: const Color(0xFF222222),
  tooltipBorder: const Color(0xFF444444),
  valueColor: const Color(0xFFFFFFFF),
  textScaler: scaler,
);

void main() {
  final data = ChartSeries(
    values: const [1e9, 5e10, 2e11, 8e10],
    timestamps: const [1700000000, 1700000060, 1700000120, 1700000180],
  );

  for (final scale in [1.0, 2.0, 3.0]) {
    for (final width in [320.0, 400.0]) {
      test('labels stay inside the chart at scale $scale, $width dp', () {
        final size = Size(width, 210);
        final layout = ChartLayout.build(size, [
          data,
        ], _style(TextScaler.linear(scale)));
        for (final l in layout.yLabels) {
          expect(l.offset.dx, greaterThanOrEqualTo(0));
          expect(l.offset.dy, greaterThanOrEqualTo(0));
          expect(
            l.offset.dx + l.painter.width,
            lessThanOrEqualTo(layout.plot.left),
          );
        }
        for (final l in layout.xLabels) {
          expect(l.offset.dx, greaterThanOrEqualTo(layout.plot.left));
          expect(
            l.offset.dx + l.painter.width,
            lessThanOrEqualTo(width + 0.01),
          );
          expect(
            l.offset.dy + l.painter.height,
            lessThanOrEqualTo(size.height + 0.01),
          );
        }
        expect(layout.plot.width, greaterThan(0));
        layout.dispose();
      });
    }
  }

  test('the gutter grows with the text scale, axis labels cap at 1.6', () {
    const size = Size(400, 210);
    final a = ChartLayout.build(size, [data], _style(TextScaler.noScaling));
    final b = ChartLayout.build(size, [
      data,
    ], _style(const TextScaler.linear(1.6)));
    final c = ChartLayout.build(size, [
      data,
    ], _style(const TextScaler.linear(2.5)));
    expect(b.plot.left, greaterThan(a.plot.left));
    expect(c.plot.left, b.plot.left);
    expect(c.plot.bottom, b.plot.bottom);
    a.dispose();
    b.dispose();
    c.dispose();
  });

  test('the default size keeps the original gutters at scale 1', () {
    const size = Size(400, 210);
    final l = ChartLayout.build(
      size,
      [
        ChartSeries(
          values: const [0.1, 0.5],
          timestamps: const [1700000000, 1700000060],
          maxValue: 1,
        ),
      ],
      ChartStyle(
        colors: const [Color(0xFFF0701A)],
        gridColor: const Color(0xFF222222),
        labelColor: const Color(0xFF999999),
        surfaceColor: const Color(0xFF111111),
        valueLabel: (v) => '${(v * 10).round()}',
        textStyle: const TextStyle(fontSize: 11),
        tooltipFill: const Color(0xFF222222),
        tooltipBorder: const Color(0xFF444444),
        valueColor: const Color(0xFFFFFFFF),
      ),
    );
    expect(l.plot, ChartGeometry.plot(size));
    l.dispose();
  });
}
