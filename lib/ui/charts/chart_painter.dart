import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:pve_manager/ui/charts/chart_data.dart';
import 'package:pve_manager/ui/charts/chart_tooltip.dart';

/// Everything the painters need that is not data.
@immutable
class ChartStyle {
  const ChartStyle({
    required this.colors,
    required this.gridColor,
    required this.labelColor,
    required this.surfaceColor,
    required this.valueLabel,
    required this.textStyle,
    required this.tooltipFill,
    required this.tooltipBorder,
    required this.valueColor,
    this.textScaler = TextScaler.noScaling,
  });

  final List<Color> colors;
  final Color gridColor;
  final Color labelColor;

  /// Panel colour: the ring around the end dot.
  final Color surfaceColor;
  final String Function(double) valueLabel;
  final TextStyle textStyle;
  final Color tooltipFill;
  final Color tooltipBorder;
  final Color valueColor;

  /// The user's text scale; axis labels cap it at [maxAxisScale].
  final TextScaler textScaler;

  static const double maxAxisScale = 1.6;

  /// 2 px for one or two series, 1.5 px when three or more share a chart.
  double lineWidth(int seriesCount) => seriesCount >= 3 ? 1.5 : 2;

  @override
  bool operator ==(Object other) =>
      other is ChartStyle &&
      listEquals(colors, other.colors) &&
      gridColor == other.gridColor &&
      labelColor == other.labelColor &&
      surfaceColor == other.surfaceColor &&
      identical(valueLabel, other.valueLabel) &&
      textStyle == other.textStyle &&
      tooltipFill == other.tooltipFill &&
      tooltipBorder == other.tooltipBorder &&
      valueColor == other.valueColor &&
      textScaler == other.textScaler;

  @override
  int get hashCode => Object.hash(
    Object.hashAll(colors),
    gridColor,
    labelColor,
    surfaceColor,
    textStyle,
    tooltipFill,
    tooltipBorder,
    valueColor,
    textScaler,
  );
}

/// WCAG contrast ratio of two opaque colours.
double chartContrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

/// First of [candidates] that reaches 3:1 against [background]; the last one
/// otherwise. The tooltip has no shadow, so its outline carries the edge.
Color chartBoundaryColor(Color background, List<Color> candidates) {
  for (final c in candidates) {
    if (chartContrast(c, background) >= 3) {
      return c;
    }
  }
  return candidates.last;
}

class ChartLabel {
  const ChartLabel(this.painter, this.offset);
  final TextPainter painter;
  final Offset offset;
}

class ChartLine {
  const ChartLine(this.line, this.fill, this.end);
  final Path line;
  final Path fill;
  final Offset end;
}

/// Axis labels (TextPainters) and grid for one (data, size, style) key.
class ChartLayout {
  ChartLayout._(this.plot, this.yLabels, this.xLabels);

  final Rect plot;
  final List<ChartLabel> yLabels;
  final List<ChartLabel> xLabels;

  factory ChartLayout.build(
    Size size,
    List<ChartSeries> series,
    ChartStyle style,
  ) {
    final compact = ChartGeometry.isCompact(size);
    final scaler = style.textScaler.clamp(
      maxScaleFactor: ChartStyle.maxAxisScale,
    );
    final labelStyle = style.textStyle.copyWith(
      color: style.labelColor,
      fontSize: compact ? 10 : style.textStyle.fontSize,
    );
    final yLabels = <ChartLabel>[];
    final xLabels = <ChartLabel>[];
    var plot = ChartGeometry.plot(size);
    if (plot.width <= 0 || plot.height <= 0 || series.isEmpty) {
      return ChartLayout._(plot, yLabels, xLabels);
    }
    final top = series.map((s) => s.scaleMax).reduce((a, b) => a > b ? a : b);

    // Measure first: the gutters follow the widest y label and the tallest
    // x label, so scaled text never paints outside the chart.
    final yPainters = <TextPainter>[];
    var widest = 0.0;
    for (var i = 0; i <= _gridLines; i++) {
      final p = TextPainter(
        text: TextSpan(
          text: style.valueLabel(top * (1 - i / _gridLines)),
          style: labelStyle,
        ),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        maxLines: 1,
        ellipsis: '\u2026',
      )..layout(maxWidth: math.max(0.0, size.width / 2 - 10));
      widest = math.max(widest, p.width);
      yPainters.add(p);
    }
    final stamps = series.first.timestamps;
    final xPainters = <(int, TextPainter)>[];
    var tallest = 0.0;
    if (stamps.isNotEmpty) {
      final last = stamps.length - 1;
      final indexes = last <= 0
          ? const <int>[0]
          : (<int>{0, last ~/ 2, last}.toList()..sort());
      for (final index in indexes) {
        if (stamps[index] <= 0) {
          continue;
        }
        final p = TextPainter(
          text: TextSpan(
            text: ChartGeometry.timeLabel(stamps[index]),
            style: labelStyle,
          ),
          textDirection: TextDirection.ltr,
          textScaler: scaler,
          maxLines: 2,
          textAlign: TextAlign.center,
        )..layout(maxWidth: (compact ? 46 : 58) * scaler.scale(1));
        tallest = math.max(tallest, p.height);
        xPainters.add((index, p));
      }
    }
    final minLeft = ChartGeometry.minLeft(size);
    // Keep at least half the width for the plot; labels clamp to the edge.
    final left = math.min(math.max(minLeft, widest + 10), size.width / 2);
    final bottom = math.max(ChartGeometry.minBottom, tallest + 14);
    plot = ChartGeometry.plot(size, left: left, bottom: bottom);
    if (plot.width <= 0 || plot.height <= 0) {
      for (final p in yPainters) {
        p.dispose();
      }
      for (final e in xPainters) {
        e.$2.dispose();
      }
      return ChartLayout._(plot, yLabels, xLabels);
    }
    for (var i = 0; i <= _gridLines; i++) {
      final p = yPainters[i];
      final y = plot.top + plot.height * i / _gridLines;
      final py = (y - p.height / 2)
          .clamp(0.0, math.max(0.0, plot.bottom - p.height))
          .toDouble();
      final px = math.max(0.0, plot.left - 8 - p.width);
      yLabels.add(ChartLabel(p, Offset(px, py)));
    }
    final last = stamps.length - 1;
    for (final (index, p) in xPainters) {
      final ratio = stamps.length == 1 ? 0.5 : index / last;
      final x = plot.left + plot.width * ratio;
      final l = (x - p.width / 2)
          .clamp(plot.left, math.max(plot.left, plot.right - p.width))
          .toDouble();
      xLabels.add(ChartLabel(p, Offset(l, plot.bottom + 8)));
    }
    return ChartLayout._(plot, yLabels, xLabels);
  }

  static const int _gridLines = 4;

  void dispose() {
    for (final l in yLabels) {
      l.painter.dispose();
    }
    for (final l in xLabels) {
      l.painter.dispose();
    }
  }
}

List<ChartLine> buildChartLines(
  Rect plot,
  List<ChartSeries> series,
  List<List<double>> values,
  double top,
) {
  final lines = <ChartLine>[];
  for (var s = 0; s < series.length; s++) {
    final v = values[s];
    final line = Path();
    final fill = Path();
    var end = Offset(plot.left, plot.bottom);
    if (v.isNotEmpty) {
      final single = v.length == 1;
      double yOf(double value) =>
          plot.bottom - (value / top).clamp(0.0, 1.0) * plot.height;
      for (var i = 0; i < v.length; i++) {
        final x = single ? plot.left : ChartGeometry.xAt(plot, i, v.length);
        final p = Offset(x, yOf(v[i]));
        if (i == 0) {
          line.moveTo(p.dx, p.dy);
          fill.moveTo(p.dx, plot.bottom);
          fill.lineTo(p.dx, p.dy);
        } else {
          line.lineTo(p.dx, p.dy);
          fill.lineTo(p.dx, p.dy);
        }
        end = p;
      }
      if (single) {
        line.lineTo(plot.right, end.dy);
        fill.lineTo(plot.right, end.dy);
        end = Offset(plot.right, end.dy);
      }
      fill
        ..lineTo(plot.right, plot.bottom)
        ..close();
    }
    lines.add(ChartLine(line, fill, end));
  }
  return lines;
}

/// Index in [prev] of the sample that sits first in [next] (matched by
/// timestamp), or null when the two do not overlap. Equal-length data without
/// timestamps aligns at 0.
int? chartShift(ChartSeries prev, ChartSeries next) {
  if (prev.values.isEmpty || next.values.isEmpty) {
    return null;
  }
  final a = prev.timestamps;
  final b = next.timestamps;
  if (a.length == prev.values.length &&
      b.length == next.values.length &&
      b.isNotEmpty &&
      b.first > 0) {
    final k = a.indexOf(b.first);
    return k < 0 ? null : k;
  }
  return prev.values.length == next.values.length ? 0 : null;
}

/// True when [next] can be tweened from [prev]: same series, each pair
/// aligned (see [chartShift]).
bool chartTweenable(List<ChartSeries> prev, List<ChartSeries> next) {
  if (prev.length != next.length) {
    return false;
  }
  for (var i = 0; i < prev.length; i++) {
    if (chartShift(prev[i], next[i]) == null) {
      return false;
    }
  }
  return true;
}

/// Lines between [prev] (t = 0) and [next] (t = 1). Every sample moves from
/// where it was to where it is now, which is the horizontal shift of a
/// rolling window; samples that did not exist yet grow out of the last old
/// point, which is the appended last segment.
List<ChartLine> tweenChartLines(
  Rect plot,
  List<ChartSeries> prev,
  List<ChartSeries> next,
  double top,
  double t, {
  double? prevTop,
}) {
  // Old samples keep their old y scale and move onto the new one with [t].
  final from = prevTop ?? top;
  double yOf(double value, double scale) =>
      plot.bottom - (value / scale).clamp(0.0, 1.0) * plot.height;
  double xOf(int i, int count) =>
      count == 1 ? plot.left : ChartGeometry.xAt(plot, i, count);
  final lines = <ChartLine>[];
  for (var s = 0; s < next.length; s++) {
    final a = prev[s].values;
    final b = next[s].values;
    final k = chartShift(prev[s], next[s]) ?? 0;
    final line = Path();
    final fill = Path();
    var end = Offset(plot.left, plot.bottom);
    for (var i = 0; i < b.length; i++) {
      final j = (i + k).clamp(0, a.length - 1);
      final ox = xOf(j, a.length);
      final oy = yOf(a[j], from);
      final p = Offset(
        ox + (xOf(i, b.length) - ox) * t,
        oy + (yOf(b[i], top) - oy) * t,
      );
      if (i == 0) {
        line.moveTo(p.dx, p.dy);
        fill.moveTo(p.dx, plot.bottom);
        fill.lineTo(p.dx, p.dy);
      } else {
        line.lineTo(p.dx, p.dy);
        fill.lineTo(p.dx, p.dy);
      }
      end = p;
    }
    if (b.length == 1) {
      line.lineTo(plot.right, end.dy);
      fill.lineTo(plot.right, end.dy);
      end = Offset(plot.right, end.dy);
    }
    fill
      ..lineTo(plot.right, plot.bottom)
      ..close();
    lines.add(ChartLine(line, fill, end));
  }
  return lines;
}

/// The chart as it is drawn [t] of the way from [prev] to [next]: the values
/// of [next]'s window blended with where those samples were, on the blended
/// scale. An interrupted tween starts from this, so nothing jumps.
List<ChartSeries> chartSnapshot(
  List<ChartSeries> prev,
  List<ChartSeries> next,
  double t,
) {
  double topOf(List<ChartSeries> l) =>
      l.map((s) => s.scaleMax).reduce((a, b) => a > b ? a : b);
  final scale = topOf(prev) + (topOf(next) - topOf(prev)) * t;
  return [
    for (var s = 0; s < next.length; s++)
      ChartSeries(
        values: [
          for (var i = 0; i < next[s].values.length; i++)
            () {
              final a = prev[s].values;
              final j = (i + (chartShift(prev[s], next[s]) ?? 0)).clamp(
                0,
                a.length - 1,
              );
              return a[j] + (next[s].values[i] - a[j]) * t;
            }(),
        ],
        timestamps: next[s].timestamps,
        maxValue: scale,
        name: next[s].name,
      ),
  ];
}

/// The [Paint]s of one chart, built once per style and series count (R-8).
class ChartPaints {
  ChartPaints(ChartStyle style, int seriesCount)
    : grid = Paint()
        ..color = style.gridColor
        ..strokeWidth = 1,
      ring = Paint()..color = style.surfaceColor,
      dash = Paint()
        ..color = style.labelColor
        ..strokeWidth = 1
        ..style = PaintingStyle.stroke {
    final width = style.lineWidth(seriesCount);
    for (var s = 0; s < seriesCount; s++) {
      final color = style.colors[s % style.colors.length];
      // One flat fill at 10%: no gradient shader.
      fills.add(Paint()..color = color.withValues(alpha: 0.10));
      strokes.add(
        Paint()
          ..color = color
          ..strokeWidth = width
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
      dots.add(Paint()..color = color);
    }
  }

  final Paint grid;
  final Paint ring;

  /// Crosshair dashes (stroked path).
  final Paint dash;
  final List<Paint> fills = <Paint>[];
  final List<Paint> strokes = <Paint>[];
  final List<Paint> dots = <Paint>[];
}

/// Holds the layout and the settled paths of one chart, keyed by series
/// versions, size and style. Lives in the chart's State; painters are
/// recreated every build but share this object, so a repaint caused by a
/// resize or the animation never re-lays-out text it already has.
class ChartCache {
  List<int>? _versions;
  Size? _size;
  ChartStyle? _style;
  ChartLayout? layout;
  List<ChartLine>? lines;
  ChartPaints? _paints;
  ChartStyle? _paintStyle;
  int _paintCount = -1;

  Path? _dashPath;
  Rect? _dashPlot;

  /// Dashes of a vertical line at x = 0 over [plot]'s height: one path,
  /// built once per plot size; the painter translates it to the sample.
  Path dashPath(Rect plot) {
    if (_dashPath == null || _dashPlot != plot) {
      final path = Path();
      for (var y = plot.top; y < plot.bottom; y += 6) {
        path
          ..moveTo(0, y)
          ..lineTo(0, (y + 3).clamp(plot.top, plot.bottom).toDouble());
      }
      _dashPath = path;
      _dashPlot = plot;
    }
    return _dashPath!;
  }

  /// Paints for [style] and [seriesCount], rebuilt only when either changes.
  ChartPaints paintsFor(ChartStyle style, int seriesCount) {
    if (_paints == null || _paintStyle != style || _paintCount != seriesCount) {
      _paints = ChartPaints(style, seriesCount);
      _paintStyle = style;
      _paintCount = seriesCount;
    }
    return _paints!;
  }

  bool _matches(List<ChartSeries> series, Size size, ChartStyle style) {
    final v = _versions;
    if (v == null ||
        v.length != series.length ||
        _size != size ||
        _style != style) {
      return false;
    }
    for (var i = 0; i < v.length; i++) {
      if (v[i] != series[i].version) {
        return false;
      }
    }
    return true;
  }

  void resolve(List<ChartSeries> series, Size size, ChartStyle style) {
    if (_matches(series, size, style)) {
      return;
    }
    layout?.dispose();
    final l = ChartLayout.build(size, series, style);
    layout = l;
    _versions = [for (final s in series) s.version];
    _size = size;
    _style = style;
    final top = series.isEmpty
        ? 1.0
        : series.map((s) => s.scaleMax).reduce((a, b) => a > b ? a : b);
    lines = buildChartLines(l.plot, series, [
      for (final s in series) s.values,
    ], top);
  }

  void dispose() => layout?.dispose();
}

/// Series layer: grid, labels, fill, line, end dot. Repaints when [progress]
/// ticks (live update) or when [series] versions / [style] change; never on
/// pointer moves (the crosshair is another layer).
class ChartPainter extends CustomPainter {
  ChartPainter({
    required this.series,
    required this.previous,
    required this.style,
    required this.cache,
    required this.progress,
  }) : super(repaint: progress);

  final List<ChartSeries> series;

  /// Data of the last settled frame; the animation tweens from it.
  final List<ChartSeries>? previous;
  final ChartStyle style;
  final ChartCache cache;
  final Animation<double> progress;

  @override
  void paint(Canvas canvas, Size size) {
    cache.resolve(series, size, style);
    final layout = cache.layout!;
    final plot = layout.plot;
    if (plot.width <= 0 || plot.height <= 0) {
      return;
    }
    final paints = cache.paintsFor(style, series.length);
    final grid = paints.grid;
    for (var i = 0; i <= ChartLayout._gridLines; i++) {
      final y = plot.top + plot.height * i / ChartLayout._gridLines;
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), grid);
    }
    for (final l in layout.yLabels) {
      l.painter.paint(canvas, l.offset);
    }
    for (final l in layout.xLabels) {
      l.painter.paint(canvas, l.offset);
    }

    final t = progress.value;
    final prev = previous;
    var lines = cache.lines!;
    if (t < 1 && prev != null && chartTweenable(prev, series)) {
      final top = series.map((s) => s.scaleMax).reduce((a, b) => a > b ? a : b);
      final from = prev.map((s) => s.scaleMax).reduce((a, b) => a > b ? a : b);
      lines = tweenChartLines(plot, prev, series, top, t, prevTop: from);
    }

    for (var s = 0; s < lines.length; s++) {
      if (series[s].values.isEmpty) {
        continue;
      }
      canvas.save();
      canvas.clipRect(plot.inflate(0.5));
      canvas.drawPath(lines[s].fill, paints.fills[s]);
      canvas.drawPath(lines[s].line, paints.strokes[s]);
      canvas.restore();
    }
    for (var s = 0; s < lines.length; s++) {
      if (series[s].values.isEmpty) {
        continue;
      }
      // r 4 dot with a 2 px ring in the panel colour.
      canvas.drawCircle(lines[s].end, 6, paints.ring);
      canvas.drawCircle(lines[s].end, 4, paints.dots[s]);
    }
  }

  @override
  bool shouldRepaint(ChartPainter old) {
    if (old.style != style || old.series.length != series.length) {
      return true;
    }
    for (var i = 0; i < series.length; i++) {
      if (old.series[i].version != series[i].version) {
        return true;
      }
    }
    return false;
  }
}

/// Pointer layer in its own RepaintBoundary: dashed vertical crosshair, one
/// dot per series and ONE tooltip listing every series at that X.
class ChartCrosshairPainter extends CustomPainter {
  ChartCrosshairPainter({
    required this.index,
    required this.series,
    required this.style,
    required this.cache,
    required this.tooltips,
  }) : super(repaint: index);

  final ValueListenable<int?> index;
  final List<ChartSeries> series;
  final ChartStyle style;
  final ChartCache cache;
  final ChartTooltipCache tooltips;

  @override
  void paint(Canvas canvas, Size size) {
    final i = index.value;
    final layout = cache.layout;
    if (i == null || layout == null || series.isEmpty) {
      return;
    }
    final count = series.first.values.length;
    if (count == 0) {
      return;
    }
    final at = i.clamp(0, count - 1);
    final plot = layout.plot;
    final x = ChartGeometry.xAt(plot, at, count);
    // Same Paints as the series layer (one per style and series count).
    final paints = cache.paintsFor(style, series.length);
    canvas
      ..save()
      ..translate(x, 0)
      ..drawPath(cache.dashPath(plot), paints.dash)
      ..restore();
    final top = series.map((s) => s.scaleMax).reduce((a, b) => a > b ? a : b);
    for (var s = 0; s < series.length; s++) {
      if (at >= series[s].values.length) {
        continue;
      }
      final y =
          plot.bottom -
          (series[s].values[at] / top).clamp(0.0, 1.0) * plot.height;
      canvas.drawCircle(Offset(x, y), 5, paints.ring);
      canvas.drawCircle(Offset(x, y), 3.5, paints.dots[s]);
    }
    tooltips.layoutFor(at, series, style).paint(canvas, plot, x);
  }

  @override
  bool shouldRepaint(ChartCrosshairPainter old) =>
      old.style != style ||
      !identical(old.series, series) && _versionsDiffer(old);

  bool _versionsDiffer(ChartCrosshairPainter old) {
    if (old.series.length != series.length) {
      return true;
    }
    for (var i = 0; i < series.length; i++) {
      if (old.series[i].version != series[i].version) {
        return true;
      }
    }
    return false;
  }
}

/// One cached tooltip layout (the last index shown).
class ChartTooltipCache {
  int? _index;
  List<int>? _versions;
  ChartStyle? _style;
  ChartTooltipLayout? _layout;

  ChartTooltipLayout layoutFor(
    int index,
    List<ChartSeries> series,
    ChartStyle style,
  ) {
    final versions = [for (final s in series) s.version];
    if (_layout == null ||
        _index != index ||
        !listEquals(_versions, versions) ||
        _style != style) {
      _layout?.dispose();
      _layout = ChartTooltipLayout.build(
        series: series,
        index: index,
        valueLabel: style.valueLabel,
        colors: style.colors,
        base: style.textStyle.copyWith(fontSize: 11),
        textScaler: style.textScaler,
        fill: style.tooltipFill,
        border: style.tooltipBorder,
        valueColor: style.valueColor,
        nameColor: style.labelColor,
      );
      _index = index;
      _versions = versions;
      _style = style;
    }
    return _layout!;
  }

  void dispose() => _layout?.dispose();
}
