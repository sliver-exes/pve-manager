import 'package:flutter/material.dart';

import 'package:pve_manager/core/l10n/l10n_extensions.dart';
import 'package:pve_manager/ui/b_theme_extensions.dart';
import 'package:pve_manager/ui/charts/chart_data.dart';
import 'package:pve_manager/ui/charts/chart_legend.dart';
import 'package:pve_manager/ui/charts/chart_painter.dart';
import 'package:pve_manager/ui/tokens.dart';

/// Direction B line chart: hairline solid grid, 2 px lines (1.5 px from three
/// series), flat 10% fill, end dot with a surface ring, legend for 2+ series
/// and a crosshair with one tooltip for every series at the nearest sample.
///
/// Perf: the series layer is one `CustomPainter` in its own `RepaintBoundary`;
/// paths and labels are built once per `ChartSeries.version`. The crosshair is
/// a second boundary driven by a `ValueNotifier`, so pointer moves never
/// repaint the series. A live update tweens the last values for 220 ms through
/// the painter's `repaint` listenable (no setState, no rebuild); skipped when
/// the system turns animations off or when the data did not change.
class BLineChart extends StatefulWidget {
  const BLineChart({
    required this.series,
    required this.valueLabelBuilder,
    this.colors,
    this.semanticTitle,
    this.height = 210,
    super.key,
  });

  final List<ChartSeries> series;
  final String Function(double value) valueLabelBuilder;

  /// One colour per series; defaults to the theme's chart series colours.
  final List<Color>? colors;

  /// Spoken name; when set, TalkBack reads a text summary instead of the plot.
  final String? semanticTitle;
  final double height;

  @override
  State<BLineChart> createState() => _BLineChartState();
}

class _BLineChartState extends State<BLineChart>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final CurvedAnimation _curve;
  final ChartCache _cache = ChartCache();
  final ChartTooltipCache _tooltips = ChartTooltipCache();
  final ValueNotifier<int?> _selected = ValueNotifier<int?>(null);
  List<ChartSeries>? _previous;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
      value: 1,
    );
    _curve = CurvedAnimation(parent: _controller, curve: BMotion.curve);
  }

  @override
  void didUpdateWidget(BLineChart old) {
    super.didUpdateWidget(old);
    if (!_sameVersions(old.series, widget.series)) {
      final animate =
          !MediaQuery.disableAnimationsOf(context) &&
          _tweenable(old.series, widget.series);
      if (animate) {
        _previous = old.series;
        _controller.forward(from: 0);
      } else {
        _previous = null;
        _controller.value = 1;
      }
      final sel = _selected.value;
      if (sel != null && widget.series.isNotEmpty && sel >= widget.series.first.values.length) {
        _selected.value = null;
      }
    }
  }

  static bool _sameVersions(List<ChartSeries> a, List<ChartSeries> b) {
    if (a.length != b.length) {
      return false;
    }
    for (var i = 0; i < a.length; i++) {
      if (a[i].version != b[i].version) {
        return false;
      }
    }
    return true;
  }

  /// Only same-shaped data with different numbers is worth tweening.
  static bool _tweenable(List<ChartSeries> a, List<ChartSeries> b) {
    if (a.length != b.length) {
      return false;
    }
    for (var i = 0; i < a.length; i++) {
      if (a[i].values.length != b[i].values.length || a[i].isEmpty) {
        return false;
      }
    }
    return true;
  }

  @override
  void dispose() {
    _curve.dispose();
    _controller.dispose();
    _selected.dispose();
    _cache.dispose();
    _tooltips.dispose();
    super.dispose();
  }

  void _pointer(double dx, Size size) {
    final s = widget.series;
    if (s.isEmpty || s.first.values.isEmpty) {
      return;
    }
    _selected.value = ChartGeometry.indexAt(
      ChartGeometry.plot(size),
      dx,
      s.first.values.length,
    );
  }

  @override
  Widget build(BuildContext context) {
    final series = widget.series;
    final b = context.b;
    final theme = Theme.of(context);
    if (series.isEmpty || series.every((s) => s.isEmpty)) {
      return SizedBox(
        height: widget.height,
        child: Center(
          child: Text(
            context.l10n.noData,
            style: theme.textTheme.bodyMedium?.copyWith(color: b.fg2),
          ),
        ),
      );
    }

    final cc = context.chartColors;
    final colors = widget.colors ?? <Color>[cc.series1, cc.series2];
    final style = ChartStyle(
      colors: colors,
      gridColor: b.line,
      labelColor: b.fg3Text,
      surfaceColor: b.surf,
      valueLabel: widget.valueLabelBuilder,
      textStyle: theme.textTheme.labelSmall ?? const TextStyle(fontSize: 11),
      tooltipFill: b.surf2,
      tooltipBorder: b.line,
      valueColor: b.fg,
    );

    final title = widget.semanticTitle;
    String? summary;
    if (title != null) {
      final parts = <String>[];
      for (final s in series) {
        if (s.isEmpty) {
          continue;
        }
        parts.add(
          context.l10n.chartSummary(
            series.length > 1 && s.name != null ? '$title ${s.name}' : title,
            widget.valueLabelBuilder(s.last),
            widget.valueLabelBuilder(s.peak),
            widget.valueLabelBuilder(s.average),
          ),
        );
      }
      summary = parts.join('. ');
    }

    final named = series.length > 1 && series.every((s) => s.name != null);
    final chart = SizedBox(
      width: double.infinity,
      height: widget.height,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = Size(constraints.maxWidth, widget.height);
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => _pointer(d.localPosition.dx, size),
            onHorizontalDragStart: (d) => _pointer(d.localPosition.dx, size),
            onHorizontalDragUpdate: (d) => _pointer(d.localPosition.dx, size),
            child: Stack(
              fit: StackFit.expand,
              children: [
                RepaintBoundary(
                  child: CustomPaint(
                    painter: ChartPainter(
                      series: series,
                      previous: _previous,
                      style: style,
                      cache: _cache,
                      progress: _curve,
                    ),
                  ),
                ),
                RepaintBoundary(
                  child: CustomPaint(
                    painter: ChartCrosshairPainter(
                      index: _selected,
                      series: series,
                      style: style,
                      cache: _cache,
                      tooltips: _tooltips,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );

    return Semantics(
      container: summary != null,
      label: summary,
      excludeSemantics: summary != null,
      child: named
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ChartLegend(
                  names: [for (final s in series) s.name!],
                  colors: colors,
                ),
                const SizedBox(height: AppSpace.sm),
                chart,
              ],
            )
          : chart,
    );
  }
}
