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
      valueColor == other.valueColor;

  @override
  int get hashCode => Object.hash(
    Object.hashAll(colors),
    gridColor,
    labelColor,
    surfaceColor,
    textStyle,
    tooltipFill,
    valueColor,
  );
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
    final plot = ChartGeometry.plot(size);
    final compact = ChartGeometry.isCompact(size);
    final labelStyle = style.textStyle.copyWith(
      color: style.labelColor,
      fontSize: compact ? 10 : style.textStyle.fontSize,
    );
    final yLabels = <ChartLabel>[];
    final xLabels = <ChartLabel>[];
    if (plot.width <= 0 || plot.height <= 0 || series.isEmpty) {
      return ChartLayout._(plot, yLabels, xLabels);
    }
    final top = series.map((s) => s.scaleMax).reduce((a, b) => a > b ? a : b);
    for (var i = 0; i <= _gridLines; i++) {
      final y = plot.top + plot.height * i / _gridLines;
      final p = TextPainter(
        text: TextSpan(text: style.valueLabel(top * (1 - i / _gridLines)), style: labelStyle),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      final py = (y - p.height / 2).clamp(0.0, plot.bottom - p.height);
      yLabels.add(ChartLabel(p, Offset(plot.left - 8 - p.width, py)));
    }
    final stamps = series.first.timestamps;
    if (stamps.isNotEmpty) {
      final last = stamps.length - 1;
      final indexes = last <= 0 ? const <int>[0] : (<int>{0, last ~/ 2, last}.toList()..sort());
      for (final index in indexes) {
        if (stamps[index] <= 0) {
          continue;
        }
        final ratio = stamps.length == 1 ? 0.5 : index / last;
        final x = plot.left + plot.width * ratio;
        final p = TextPainter(
          text: TextSpan(text: ChartGeometry.timeLabel(stamps[index]), style: labelStyle),
          textDirection: TextDirection.ltr,
          maxLines: 2,
          textAlign: TextAlign.center,
        )..layout(maxWidth: compact ? 46 : 58);
        final left = (x - p.width / 2).clamp(plot.left, plot.right - p.width);
        xLabels.add(ChartLabel(p, Offset(left, plot.bottom + 8)));
      }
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

List<ChartLine> buildChartLines(Rect plot, List<ChartSeries> series, List<List<double>> values, double top) {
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

  bool _matches(List<ChartSeries> series, Size size, ChartStyle style) {
    final v = _versions;
    if (v == null || v.length != series.length || _size != size || _style != style) {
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
    lines = buildChartLines(l.plot, series, [for (final s in series) s.values], top);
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
    final grid = Paint()
      ..color = style.gridColor
      ..strokeWidth = 1;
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
    if (t < 1 && prev != null && prev.length == series.length) {
      final top = series.map((s) => s.scaleMax).reduce((a, b) => a > b ? a : b);
      final tweened = <List<double>>[];
      var ok = true;
      for (var s = 0; s < series.length; s++) {
        final a = prev[s].values;
        final b = series[s].values;
        if (a.length != b.length) {
          ok = false;
          break;
        }
        tweened.add([for (var i = 0; i < b.length; i++) a[i] + (b[i] - a[i]) * t]);
      }
      if (ok) {
        lines = buildChartLines(plot, series, tweened, top);
      }
    }

    final width = style.lineWidth(series.length);
    for (var s = 0; s < lines.length; s++) {
      if (series[s].values.isEmpty) {
        continue;
      }
      final color = style.colors[s % style.colors.length];
      canvas.save();
      canvas.clipRect(plot.inflate(0.5));
      // One flat fill at 10%: no gradient shader.
      canvas.drawPath(
        lines[s].fill,
        Paint()..color = color.withValues(alpha: 0.10),
      );
      canvas.drawPath(
        lines[s].line,
        Paint()
          ..color = color
          ..strokeWidth = width
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
      canvas.restore();
    }
    for (var s = 0; s < lines.length; s++) {
      if (series[s].values.isEmpty) {
        continue;
      }
      final color = style.colors[s % style.colors.length];
      // r 4 dot with a 2 px ring in the panel colour.
      canvas.drawCircle(lines[s].end, 6, Paint()..color = style.surfaceColor);
      canvas.drawCircle(lines[s].end, 4, Paint()..color = color);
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
    final paint = Paint()
      ..color = style.labelColor
      ..strokeWidth = 1;
    for (var y = plot.top; y < plot.bottom; y += 6) {
      canvas.drawLine(Offset(x, y), Offset(x, (y + 3).clamp(plot.top, plot.bottom)), paint);
    }
    final top = series.map((s) => s.scaleMax).reduce((a, b) => a > b ? a : b);
    for (var s = 0; s < series.length; s++) {
      if (at >= series[s].values.length) {
        continue;
      }
      final y = plot.bottom - (series[s].values[at] / top).clamp(0.0, 1.0) * plot.height;
      canvas.drawCircle(Offset(x, y), 5, Paint()..color = style.surfaceColor);
      canvas.drawCircle(Offset(x, y), 3.5, Paint()..color = style.colors[s % style.colors.length]);
    }
    tooltips
        .layoutFor(at, series, style)
        .paint(canvas, plot, x, fill: style.tooltipFill, border: style.tooltipBorder);
  }

  @override
  bool shouldRepaint(ChartCrosshairPainter old) =>
      old.style != style || !identical(old.series, series) && _versionsDiffer(old);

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

  ChartTooltipLayout layoutFor(int index, List<ChartSeries> series, ChartStyle style) {
    final versions = [for (final s in series) s.version];
    if (_layout == null || _index != index || !listEquals(_versions, versions) || _style != style) {
      _layout?.dispose();
      _layout = ChartTooltipLayout.build(
        series: series,
        index: index,
        valueLabel: style.valueLabel,
        colors: style.colors,
        base: style.textStyle.copyWith(fontSize: 11),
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
