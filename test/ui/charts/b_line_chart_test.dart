import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/core/widgets/cpu_history_chart.dart';
import 'package:pve_manager/core/widgets/performance_history_card.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';
import 'package:pve_manager/ui/charts/b_line_chart.dart';
import 'package:pve_manager/ui/charts/chart_data.dart';
import 'package:pve_manager/ui/charts/chart_legend.dart';
import 'package:pve_manager/ui/charts/chart_painter.dart';

Widget host(Widget child, {bool disableAnimations = false}) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('en'),
  builder: (context, c) => MediaQuery(
    data: MediaQuery.of(context).copyWith(disableAnimations: disableAnimations),
    child: c!,
  ),
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

String pct(double v) => '${(v * 100).round()} %';

ChartSeries series(List<double> v, {String? name, double? max}) => ChartSeries(
  values: v,
  timestamps: [for (var i = 0; i < v.length; i++) 1000 + i * 60],
  maxValue: max,
  name: name,
);

void main() {
  group('ChartSeries', () {
    test('peak, average and last are computed once', () {
      final s = series([0.2, 0.8, 0.5]);
      expect(s.peak, 0.8);
      expect(s.average, closeTo(0.5, 1e-9));
      expect(s.last, 0.5);
    });

    test('reuse keeps the version when the data is unchanged', () {
      final a = series([1, 2, 3]);
      final b = series([1, 2, 3]);
      final c = series([1, 2, 4]);
      expect(ChartSeries.reuse(a, b).version, a.version);
      expect(ChartSeries.reuse(a, c).version, c.version);
      expect(b.version, isNot(a.version));
    });

    test('scale never reaches zero', () {
      expect(series([0, 0]).scaleMax, greaterThan(0));
    });

    test('indexAt snaps to the nearest sample', () {
      const size = Size(400, 210);
      final plot = ChartGeometry.plot(size);
      expect(ChartGeometry.indexAt(plot, plot.left - 50, 5), 0);
      expect(ChartGeometry.indexAt(plot, plot.right + 50, 5), 4);
      expect(ChartGeometry.indexAt(plot, plot.left + plot.width / 2, 5), 2);
    });
  });

  group('BLineChart', () {
    testWidgets('empty data shows the no-data text', (t) async {
      await t.pumpWidget(
        host(
          BLineChart(
            series: [ChartSeries(values: const [])],
            valueLabelBuilder: pct,
          ),
        ),
      );
      expect(find.text('No data'), findsOneWidget);
    });

    testWidgets('legend only for 2+ named series', (t) async {
      await t.pumpWidget(
        host(
          BLineChart(
            series: [
              series([0.1, 0.4], name: 'CPU'),
            ],
            valueLabelBuilder: pct,
          ),
        ),
      );
      expect(find.byType(ChartLegend), findsNothing);

      await t.pumpWidget(
        host(
          BLineChart(
            series: [
              series([0.1, 0.4], name: 'CPU'),
              series([0.3, 0.2], name: 'Memory'),
            ],
            valueLabelBuilder: pct,
          ),
        ),
      );
      expect(find.byType(ChartLegend), findsOneWidget);
      expect(find.text('CPU'), findsOneWidget);
      expect(find.text('Memory'), findsOneWidget);
    });

    testWidgets('two series are announced one by one', (t) async {
      final handle = t.ensureSemantics();
      await t.pumpWidget(
        host(
          BLineChart(
            semanticTitle: 'Traffic',
            series: [
              series([0.2, 0.8, 0.5], name: 'in'),
              series([0.1, 0.1, 0.1], name: 'out'),
            ],
            valueLabelBuilder: pct,
          ),
        ),
      );
      expect(
        find.bySemanticsLabel(
          'Traffic in: now 50 %, peak 80 %, average 50 % over the period shown. '
          'Traffic out: now 10 %, peak 10 %, average 10 % over the period shown',
        ),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets(
      'tap paints a crosshair layer without rebuilding the series layer',
      (t) async {
        await t.pumpWidget(
          host(
            BLineChart(
              series: [
                series([0.2, 0.8, 0.5, 0.4], max: 1),
              ],
              valueLabelBuilder: pct,
            ),
          ),
        );
        await t.tapAt(t.getCenter(find.byType(BLineChart)));
        await t.pump();
        expect(exceptionOf(t), isNull);
        // Two stacked paint layers, each in its own repaint boundary.
        expect(
          find.descendant(
            of: find.byType(BLineChart),
            matching: find.byType(RepaintBoundary),
          ),
          findsAtLeastNWidgets(2),
        );
      },
    );

    group('crosshair dismissal', () {
      int? shown(WidgetTester t) {
        for (final p in t.widgetList<CustomPaint>(
          find.descendant(
            of: find.byType(BLineChart),
            matching: find.byType(CustomPaint),
          ),
        )) {
          final painter = p.painter;
          if (painter is ChartCrosshairPainter) {
            return painter.index.value;
          }
        }
        throw StateError('no crosshair painter');
      }

      Widget chart() => host(
        Column(
          children: [
            BLineChart(
              series: [
                series([0.2, 0.8, 0.5, 0.4], max: 1),
              ],
              valueLabelBuilder: pct,
            ),
            const SizedBox(
              key: Key('outside'),
              height: 100,
              width: 100,
              child: ColoredBox(color: Colors.red),
            ),
          ],
        ),
      );

      testWidgets('a second tap on the same sample clears it', (t) async {
        await t.pumpWidget(chart());
        final at = t.getCenter(find.byType(BLineChart));
        await t.tapAt(at);
        await t.pump(const Duration(milliseconds: 400));
        expect(shown(t), isNotNull);
        await t.tapAt(at);
        await t.pump(const Duration(milliseconds: 400));
        expect(shown(t), isNull);
      });

      testWidgets('a tap outside clears it', (t) async {
        await t.pumpWidget(chart());
        await t.tapAt(t.getCenter(find.byType(BLineChart)));
        await t.pump(const Duration(milliseconds: 400));
        expect(shown(t), isNotNull);
        await t.tap(find.byKey(const Key('outside')));
        await t.pump();
        expect(shown(t), isNull);
      });

      testWidgets('it clears itself a few seconds after the tap', (t) async {
        await t.pumpWidget(chart());
        await t.tapAt(t.getCenter(find.byType(BLineChart)));
        await t.pump(const Duration(milliseconds: 400));
        expect(shown(t), isNotNull);
        await t.pump(const Duration(seconds: 4));
        expect(shown(t), isNull);
      });
    });

    testWidgets('drag across the plot never throws on a short series', (
      t,
    ) async {
      await t.pumpWidget(
        host(
          BLineChart(
            series: [
              series([0.5]),
            ],
            valueLabelBuilder: pct,
          ),
        ),
      );
      final g = await t.startGesture(
        t.getTopLeft(find.byType(BLineChart)) + const Offset(60, 80),
      );
      await g.moveBy(const Offset(200, 0));
      await g.up();
      await t.pump();
      expect(exceptionOf(t), isNull);
    });

    testWidgets('a live update tweens for 220 ms and settles', (t) async {
      final data = ValueNotifier(series([0.2, 0.4, 0.6], max: 1));
      await t.pumpWidget(
        host(
          ValueListenableBuilder<ChartSeries>(
            valueListenable: data,
            builder: (_, s, _) =>
                BLineChart(series: [s], valueLabelBuilder: pct),
          ),
        ),
      );
      data.value = series([0.2, 0.4, 0.9], max: 1);
      await t.pump();
      expect(t.binding.hasScheduledFrame, isTrue);
      await t.pump(const Duration(milliseconds: 100));
      expect(t.binding.hasScheduledFrame, isTrue);
      await t.pump(const Duration(milliseconds: 150));
      await t.pumpAndSettle();
      expect(exceptionOf(t), isNull);
    });

    testWidgets('no tween when animations are disabled', (t) async {
      final data = ValueNotifier(series([0.2, 0.4, 0.6], max: 1));
      await t.pumpWidget(
        host(
          ValueListenableBuilder<ChartSeries>(
            valueListenable: data,
            builder: (_, s, _) =>
                BLineChart(series: [s], valueLabelBuilder: pct),
          ),
          disableAnimations: true,
        ),
      );
      data.value = series([0.2, 0.4, 0.9], max: 1);
      await t.pump();
      await t.pump();
      expect(t.binding.hasScheduledFrame, isFalse);
    });
  });

  group('MetricHistoryChart', () {
    testWidgets('same values in a new list keep the series version', (t) async {
      final key = GlobalKey();
      Widget build(List<double> v) => host(
        MetricHistoryChart(
          key: key,
          values: v,
          valueLabelBuilder: pct,
          maxValue: 1,
        ),
      );
      await t.pumpWidget(build([0.1, 0.2]));
      final first = t.widget<BLineChart>(find.byType(BLineChart)).series.single;
      await t.pumpWidget(build([0.1, 0.2]));
      final second = t
          .widget<BLineChart>(find.byType(BLineChart))
          .series
          .single;
      expect(second.version, first.version);
      await t.pumpWidget(build([0.1, 0.3]));
      final third = t.widget<BLineChart>(find.byType(BLineChart)).series.single;
      expect(third.version, isNot(first.version));
    });
  });

  group('PerformanceHistoryCard', () {
    List<PerformanceHistoryPoint> pts(int n) => [
      for (var i = 0; i < n; i++)
        PerformanceHistoryPoint(
          time: 1000 + i * 60,
          cpu: (i % 10) / 10,
          memoryUsed: 1,
          memoryTotal: 2,
          netIn: 10,
          netOut: 5,
          diskRead: 1,
          diskWrite: 2,
        ),
    ];

    testWidgets('renders four charts, three without disk I/O', (t) async {
      await t.pumpWidget(host(PerformanceHistoryCard(points: pts(20))));
      expect(find.byType(BLineChart), findsNWidgets(4));
      await t.pumpWidget(
        host(PerformanceHistoryCard(points: pts(20), showDiskIo: false)),
      );
      expect(find.byType(BLineChart), findsNWidgets(3));
    });

    testWidgets('a rebuild with equal points keeps every series version', (
      t,
    ) async {
      await t.pumpWidget(host(PerformanceHistoryCard(points: pts(20))));
      List<int> versions() => [
        for (final c in t.widgetList<BLineChart>(find.byType(BLineChart)))
          c.series.single.version,
      ];
      final before = versions();
      await t.pumpWidget(host(PerformanceHistoryCard(points: pts(20))));
      expect(versions(), before);
    });

    testWidgets('fromData takes prebuilt series', (t) async {
      final data = PerformanceHistoryData.fromPoints(pts(10));
      await t.pumpWidget(host(PerformanceHistoryCard.fromData(data: data)));
      final used = t
          .widgetList<BLineChart>(find.byType(BLineChart))
          .first
          .series
          .single;
      expect(used.version, data.cpu.version);
    });
  });
}

Object? exceptionOf(WidgetTester t) => t.takeException();
