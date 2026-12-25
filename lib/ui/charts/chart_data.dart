import 'dart:ui' show Rect, Size;

import 'package:flutter/foundation.dart';

/// One line of a chart: prebuilt, immutable, with an int [version].
///
/// Build it once per data change (callers hold it in state) and pass it to
/// `BLineChart`. The painter compares [version] instead of walking the lists,
/// and caches its paths and labels per version.
@immutable
class ChartSeries {
  ChartSeries({
    required List<double> values,
    List<int> timestamps = const <int>[],
    this.maxValue,
    this.name,
  }) : values = List<double>.unmodifiable(values),
       timestamps = List<int>.unmodifiable(timestamps),
       version = _nextVersion++ {
    var max = 0.0;
    var sum = 0.0;
    for (final v in this.values) {
      if (v > max) {
        max = v;
      }
      sum += v;
    }
    peak = max;
    average = this.values.isEmpty ? 0 : sum / this.values.length;
  }

  static int _nextVersion = 1;

  final List<double> values;

  /// Unix seconds, same length as [values] (or empty: no time axis).
  final List<int> timestamps;

  /// Fixed top of the scale; the peak of the data when null.
  final double? maxValue;

  /// Short name for the legend and the tooltip.
  final String? name;

  /// Unique per instance; equal data in two instances still differs.
  final int version;

  late final double peak;
  late final double average;

  double get last => values.isEmpty ? 0 : values.last;

  /// Top of the y scale, never zero.
  double get scaleMax => (maxValue ?? peak).clamp(0.0001, double.infinity);

  bool get isEmpty => values.isEmpty;

  /// Same numbers, same scale: a refresh with this result needs no repaint.
  bool sameData(ChartSeries other) =>
      maxValue == other.maxValue &&
      listEquals(values, other.values) &&
      listEquals(timestamps, other.timestamps);

  /// Reuses [previous] when [next] holds the same data, so [version] (and so
  /// the painter caches) survive a refresh that changed nothing.
  static ChartSeries reuse(ChartSeries? previous, ChartSeries next) =>
      previous != null && previous.sameData(next) && previous.name == next.name
      ? previous
      : next;
}

/// Plot-area maths shared by the series painter and the crosshair.
class ChartGeometry {
  const ChartGeometry._();

  static bool isCompact(Size size) => size.width < 360;

  /// Default gutter widths; [left] and [bottom] grow with measured labels.
  static double minLeft(Size size) => isCompact(size) ? 38.0 : 46.0;
  static const double minBottom = 46;

  static Rect plot(Size size, {double? left, double? bottom}) {
    final compact = isCompact(size);
    final l = left ?? minLeft(size);
    final right = compact ? 2.0 : 10.0;
    return Rect.fromLTWH(
      l,
      12,
      size.width - l - right,
      size.height - 12 - (bottom ?? minBottom),
    );
  }

  /// x of sample [i] of [count].
  static double xAt(Rect plot, int i, int count) =>
      count <= 1 ? plot.left : plot.left + plot.width * i / (count - 1);

  /// Nearest sample for a pointer at [dx].
  static int indexAt(Rect plot, double dx, int count) {
    if (count <= 1 || plot.width <= 0) {
      return 0;
    }
    final i = ((dx - plot.left) / plot.width * (count - 1)).round();
    return i.clamp(0, count - 1);
  }

  static String timeLabel(int seconds, {bool twoLines = true}) {
    final t = DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(t.month)}-${two(t.day)}${twoLines ? '\n' : ' '}'
        '${two(t.hour)}:${two(t.minute)}';
  }
}
