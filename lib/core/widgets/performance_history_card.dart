import 'package:flutter/material.dart';
import 'package:pve_manager/core/l10n/l10n_extensions.dart';
import 'package:pve_manager/core/utils/formatters.dart';
import 'package:pve_manager/core/widgets/cpu_history_chart.dart';
import 'package:pve_manager/ui/b_theme_extensions.dart';
import 'package:pve_manager/ui/charts/chart_data.dart';
import 'package:pve_manager/ui/tokens.dart';
import 'package:pve_manager/ui/widgets/b_section.dart';

class PerformanceHistoryPoint {
  const PerformanceHistoryPoint({
    required this.time,
    required this.cpu,
    required this.memoryUsed,
    required this.memoryTotal,
    required this.netIn,
    required this.netOut,
    required this.diskRead,
    required this.diskWrite,
  });

  final int time;
  final double cpu;
  final int memoryUsed;
  final int memoryTotal;
  final double netIn;
  final double netOut;
  final double diskRead;
  final double diskWrite;
}

/// The four charts of the card as prebuilt series. Build once per RRD change
/// (callers keep it in state) and pass it to [PerformanceHistoryCard.fromData].
class PerformanceHistoryData {
  PerformanceHistoryData._({
    required this.cpu,
    required this.memory,
    required this.network,
    required this.diskIo,
    required this.memoryTotal,
  });

  factory PerformanceHistoryData.fromPoints(List<PerformanceHistoryPoint> points) {
    final times = <int>[];
    final cpu = <double>[];
    final memory = <double>[];
    final network = <double>[];
    final disk = <double>[];
    var memoryTotal = 0;
    for (final p in points) {
      times.add(p.time);
      cpu.add(p.cpu);
      memory.add(
        p.memoryTotal <= 0
            ? 0.0
            : (p.memoryUsed / p.memoryTotal).clamp(0, 1).toDouble(),
      );
      network.add(p.netIn + p.netOut);
      disk.add(p.diskRead + p.diskWrite);
      if (p.memoryTotal > memoryTotal) {
        memoryTotal = p.memoryTotal;
      }
    }
    return PerformanceHistoryData._(
      cpu: ChartSeries(values: cpu, timestamps: times, maxValue: _max(cpu, 0.08, 1)),
      memory: ChartSeries(values: memory, timestamps: times, maxValue: _max(memory, 0.08, 1)),
      network: ChartSeries(values: network, timestamps: times, maxValue: _max(network, 1)),
      diskIo: ChartSeries(values: disk, timestamps: times, maxValue: _max(disk, 1)),
      memoryTotal: memoryTotal,
    );
  }

  final ChartSeries cpu;
  final ChartSeries memory;
  final ChartSeries network;
  final ChartSeries diskIo;
  final int memoryTotal;

  static double _max(List<double> values, double minimum, [double? maximum]) {
    final m = values.fold<double>(0, (a, v) => v > a ? v : a);
    return m.clamp(minimum, maximum ?? double.infinity).toDouble();
  }

  /// [next] with every series that did not change replaced by the one in
  /// [previous], so unchanged charts keep their painter caches.
  static PerformanceHistoryData reuse(
    PerformanceHistoryData? previous,
    PerformanceHistoryData next,
  ) {
    if (previous == null) {
      return next;
    }
    return PerformanceHistoryData._(
      cpu: ChartSeries.reuse(previous.cpu, next.cpu),
      memory: ChartSeries.reuse(previous.memory, next.memory),
      network: ChartSeries.reuse(previous.network, next.network),
      diskIo: ChartSeries.reuse(previous.diskIo, next.diskIo),
      memoryTotal: next.memoryTotal,
    );
  }
}

class PerformanceHistoryCard extends StatefulWidget {
  /// From raw points. Prefer [PerformanceHistoryCard.fromData] when the caller
  /// can keep the [PerformanceHistoryData] between builds.
  const PerformanceHistoryCard({
    required List<PerformanceHistoryPoint> this.points,
    this.showDiskIo = true,
    super.key,
  }) : data = null;

  const PerformanceHistoryCard.fromData({
    required PerformanceHistoryData this.data,
    this.showDiskIo = true,
    super.key,
  }) : points = null;

  final List<PerformanceHistoryPoint>? points;
  final PerformanceHistoryData? data;
  final bool showDiskIo;

  @override
  State<PerformanceHistoryCard> createState() => _PerformanceHistoryCardState();
}

class _PerformanceHistoryCardState extends State<PerformanceHistoryCard> {
  late PerformanceHistoryData _data = _build();

  PerformanceHistoryData _build() =>
      widget.data ?? PerformanceHistoryData.fromPoints(widget.points!);

  @override
  void didUpdateWidget(PerformanceHistoryCard old) {
    super.didUpdateWidget(old);
    if (widget.data != null) {
      _data = widget.data!;
    } else if (!identical(old.points, widget.points) || old.data != null) {
      _data = PerformanceHistoryData.reuse(_data, _build());
    }
  }

  @override
  Widget build(BuildContext context) {
    final cc = context.chartColors;
    final compact = MediaQuery.sizeOf(context).width < 360;
    final data = _data;
    final l10n = context.l10n;

    return BPanel(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? AppSpace.md : AppSpace.lg,
        vertical: AppSpace.lg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _PerformanceTitle(title: l10n.cpuUsage, icon: Icons.memory_rounded),
          const SizedBox(height: AppSpace.md),
          MetricHistoryChart.series(
            series: data.cpu,
            semanticTitle: l10n.cpuUsage,
            valueLabelBuilder: percent,
            lineColor: cc.series1,
          ),
          const SizedBox(height: AppSpace.lg),
          _PerformanceTitle(
            icon: Icons.sd_card_rounded,
            title: l10n.memoryHistory,
            trailing: l10n.totalMemory(bytes(data.memoryTotal)),
          ),
          const SizedBox(height: AppSpace.md),
          MetricHistoryChart.series(
            series: data.memory,
            semanticTitle: l10n.memoryHistory,
            valueLabelBuilder: percent,
            lineColor: cc.series2,
          ),
          const SizedBox(height: AppSpace.lg),
          _PerformanceTitle(title: l10n.networkIo, icon: Icons.swap_vert_rounded),
          const SizedBox(height: AppSpace.md),
          MetricHistoryChart.series(
            series: data.network,
            semanticTitle: l10n.networkIo,
            valueLabelBuilder: _bytesPerSecond,
            lineColor: cc.series1,
          ),
          if (widget.showDiskIo) ...[
            const SizedBox(height: AppSpace.lg),
            _PerformanceTitle(title: l10n.diskIo, icon: Icons.storage_rounded),
            const SizedBox(height: AppSpace.md),
            MetricHistoryChart.series(
              series: data.diskIo,
              semanticTitle: l10n.diskIo,
              valueLabelBuilder: _bytesPerSecond,
              lineColor: cc.series2,
            ),
          ],
        ],
      ),
    );
  }

  static String _bytesPerSecond(double value) {
    final text = bytes(value.round());
    return text == '-' ? '0 B/s' : '$text/s';
  }
}

class _PerformanceTitle extends StatelessWidget {
  const _PerformanceTitle({
    required this.title,
    required this.icon,
    this.trailing,
  });

  final String title;
  final IconData icon;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final b = context.b;
    final text = Theme.of(context).textTheme;
    return Row(
      children: [
        Icon(icon, size: 16, color: b.fg3Text),
        const SizedBox(width: AppSpace.sm),
        Expanded(
          child: Text(title, style: text.titleMedium?.copyWith(color: b.fg)),
        ),
        if (trailing != null) ...[
          const SizedBox(width: AppSpace.sm),
          Flexible(
            child: Text(
              trailing!,
              overflow: TextOverflow.ellipsis,
              style: text.labelSmall?.copyWith(color: b.fg3Text),
            ),
          ),
        ],
      ],
    );
  }
}
