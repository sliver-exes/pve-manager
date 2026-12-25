import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:pve_manager/ui/charts/chart_data.dart';

/// Tooltip text for one X, built once per index (cached by the crosshair
/// painter) so pointer moves never lay out text twice for the same sample.
class ChartTooltipLayout {
  ChartTooltipLayout._(this.header, this.rows, Color fill, Color border)
    : _fill = Paint()..color = fill,
      _border = Paint()
        ..color = border
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
      _keys = [
        for (final r in rows)
          Paint()
            ..color = r.color
            ..strokeWidth = 2
            ..strokeCap = StrokeCap.round,
      ];

  // Built once with the layout; the layout is rebuilt when a colour changes.
  final Paint _fill;
  final Paint _border;
  final List<Paint> _keys;

  final TextPainter? header;
  final List<ChartTooltipRow> rows;

  /// Builds header (time) and one row per series: short stroke key, strong
  /// value, secondary name.
  factory ChartTooltipLayout.build({
    required List<ChartSeries> series,
    required int index,
    required String Function(double) valueLabel,
    required List<Color> colors,
    required TextStyle base,
    required Color valueColor,
    required Color nameColor,
    required Color fill,
    required Color border,
    TextScaler textScaler = TextScaler.noScaling,
  }) {
    TextPainter text(String s, TextStyle style) => TextPainter(
      text: TextSpan(text: s, style: style),
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
      maxLines: 1,
    )..layout();

    final stamps = series.first.timestamps;
    final header = index < stamps.length && stamps[index] > 0
        ? text(
            ChartGeometry.timeLabel(stamps[index], twoLines: false),
            base.copyWith(color: nameColor),
          )
        : null;
    final rows = <ChartTooltipRow>[];
    for (var i = 0; i < series.length; i++) {
      final s = series[i];
      if (index >= s.values.length) {
        continue;
      }
      rows.add(
        ChartTooltipRow(
          color: colors[i % colors.length],
          value: text(
            valueLabel(s.values[index]),
            base.copyWith(color: valueColor, fontWeight: FontWeight.w600),
          ),
          name: s.name == null || series.length == 1
              ? null
              : text(s.name!, base.copyWith(color: nameColor)),
        ),
      );
    }
    return ChartTooltipLayout._(header, rows, fill, border);
  }

  static const double _pad = 8;
  static const double _keyWidth = 12;
  static const double _gap = 6;
  static const double _rowGap = 3;

  Size get size {
    var w = header?.width ?? 0;
    var h = header == null ? 0.0 : header!.height + _rowGap;
    for (final r in rows) {
      w = math.max(w, r.width);
      h += r.height + _rowGap;
    }
    // One gap too many after the last line.
    return Size(w + _pad * 2, h - _rowGap + _pad * 2);
  }

  /// Draws the box near [anchor] (the crosshair x), kept inside [bounds].
  void paint(Canvas canvas, Rect bounds, double anchor) {
    final s = size;
    var left = anchor + 12;
    if (left + s.width > bounds.right) {
      left = anchor - 12 - s.width;
    }
    left = left.clamp(
      bounds.left,
      math.max(bounds.left, bounds.right - s.width),
    );
    final box = Rect.fromLTWH(left, bounds.top + 4, s.width, s.height);
    final rrect = RRect.fromRectAndRadius(box, const Radius.circular(8));
    canvas
      ..drawRRect(rrect, _fill)
      ..drawRRect(rrect, _border);
    var y = box.top + _pad;
    header?.paint(canvas, Offset(box.left + _pad, y));
    y += (header?.height ?? 0) + (header == null ? 0 : _rowGap);
    for (var i = 0; i < rows.length; i++) {
      final r = rows[i];
      canvas.drawLine(
        Offset(box.left + _pad, y + r.height / 2),
        Offset(box.left + _pad + _keyWidth, y + r.height / 2),
        _keys[i],
      );
      var x = box.left + _pad + _keyWidth + _gap;
      r.value.paint(canvas, Offset(x, y));
      x += r.value.width + _gap;
      r.name?.paint(canvas, Offset(x, y));
      y += r.height + _rowGap;
    }
  }

  void dispose() {
    header?.dispose();
    for (final r in rows) {
      r.value.dispose();
      r.name?.dispose();
    }
  }
}

class ChartTooltipRow {
  const ChartTooltipRow({required this.color, required this.value, this.name});

  final Color color;
  final TextPainter value;
  final TextPainter? name;

  double get height => math.max(value.height, name?.height ?? 0);
  double get width =>
      ChartTooltipLayout._keyWidth +
      ChartTooltipLayout._gap +
      value.width +
      (name == null ? 0 : ChartTooltipLayout._gap + name!.width);
}
