import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:pve_manager/core/utils/formatters.dart';
import 'package:pve_manager/data/models/node_rrd_point.dart';
import 'package:pve_manager/ui/charts/b_line_chart.dart';
import 'package:pve_manager/ui/charts/chart_data.dart';

class CpuHistoryChart extends StatefulWidget {
  const CpuHistoryChart({required this.points, super.key});

  final List<NodeRrdPoint> points;

  @override
  State<CpuHistoryChart> createState() => _CpuHistoryChartState();
}

class _CpuHistoryChartState extends State<CpuHistoryChart> {
  late ChartSeries _series = _build();

  ChartSeries _build() {
    final points = widget.points;
    final values = [for (final p in points) p.cpu];
    final peak = values.fold<double>(0, (m, v) => v > m ? v : m);
    return ChartSeries(
      values: values,
      timestamps: [for (final p in points) p.time],
      maxValue: peak.clamp(0.08, 1).toDouble(),
    );
  }

  @override
  void didUpdateWidget(CpuHistoryChart old) {
    super.didUpdateWidget(old);
    if (!identical(old.points, widget.points)) {
      // Same numbers keep the same series (and its painter caches).
      _series = ChartSeries.reuse(_series, _build());
    }
  }

  @override
  Widget build(BuildContext context) =>
      BLineChart(series: [_series], valueLabelBuilder: percent);
}

/// One metric over time. Takes plain lists (kept API) or a prebuilt
/// [ChartSeries] via [MetricHistoryChart.series], which skips the copy.
class MetricHistoryChart extends StatefulWidget {
  const MetricHistoryChart({
    required this.values,
    required this.valueLabelBuilder,
    this.timestamps = const <int>[],
    this.maxValue,
    this.lineColor,
    this.fillColor,
    this.semanticTitle,
    super.key,
  }) : prebuilt = null;

  const MetricHistoryChart.series({
    required ChartSeries series,
    required this.valueLabelBuilder,
    this.lineColor,
    this.semanticTitle,
    super.key,
  }) : prebuilt = series,
       values = const <double>[],
       timestamps = const <int>[],
       maxValue = null,
       fillColor = null;

  /// Spoken name of the chart; when set, TalkBack reads a text summary.
  final String? semanticTitle;
  final List<double> values;
  final List<int> timestamps;
  final String Function(double value) valueLabelBuilder;
  final double? maxValue;
  final Color? lineColor;

  /// Kept for API compatibility. Direction B draws one flat 10% fill in the
  /// line colour, so this is ignored.
  final Color? fillColor;
  final ChartSeries? prebuilt;

  @override
  State<MetricHistoryChart> createState() => _MetricHistoryChartState();
}

class _MetricHistoryChartState extends State<MetricHistoryChart> {
  late ChartSeries _series = _build();

  ChartSeries _build() =>
      widget.prebuilt ??
      ChartSeries(
        values: widget.values,
        timestamps: widget.timestamps,
        maxValue: widget.maxValue,
      );

  @override
  void didUpdateWidget(MetricHistoryChart old) {
    super.didUpdateWidget(old);
    final p = widget.prebuilt;
    if (p != null) {
      _series = p;
    } else if (old.prebuilt != null ||
        old.maxValue != widget.maxValue ||
        !listEquals(old.values, widget.values) ||
        !listEquals(old.timestamps, widget.timestamps)) {
      _series = _build();
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.lineColor;
    return BLineChart(
      series: [_series],
      valueLabelBuilder: widget.valueLabelBuilder,
      semanticTitle: widget.semanticTitle,
      colors: color == null ? null : [color],
    );
  }
}
