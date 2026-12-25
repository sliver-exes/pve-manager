import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/core/alerts/hardware_alerts.dart';
import 'package:pve_manager/core/alerts/node_alert_store.dart';
import 'package:pve_manager/core/theme/accent_choice.dart';
import 'package:pve_manager/core/widgets/hardware_alert_banner.dart';
import 'package:pve_manager/data/models/node_hardware.dart';
import 'package:pve_manager/data/models/pve_node.dart';
import 'package:pve_manager/data/services/node_hardware_probe.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';
import 'package:pve_manager/ui/theme.dart';
import 'package:pve_manager/ui/tokens.dart';
import 'package:pve_manager/ui/widgets/b_section.dart';
import 'package:pve_manager/view/dashboard/widgets/node_grid.dart';

NodeHardware hw({
  int? cpuMilli,
  int? boardMilli,
  int? nvmeMilli,
  Map<String, int> fans = const {},
}) {
  final lines = <String>[
    if (cpuMilli != null) 'T|coretemp|temp1|Package id 0|$cpuMilli',
    if (boardMilli != null) 'T|acpitz|temp1||$boardMilli',
    if (nvmeMilli != null) 'T|nvme|temp1|Composite|$nvmeMilli',
    for (final e in fans.entries) 'F|nct6798|fan1|${e.key}|${e.value}',
  ];
  return NodeHardware.parse(lines);
}

const t = AlertThresholds();

void main() {
  group('evaluateHardware', () {
    test('defaults are 85 / 70 / fan stall on', () {
      expect(t.cpuWarnC, 85);
      expect(t.boardWarnC, 70);
      expect(t.fanStallEnabled, isTrue);
    });

    test('CPU at the threshold alerts, just below does not', () {
      expect(evaluateHardware(hw(cpuMilli: 84900), t), isEmpty);
      final alerts = evaluateHardware(hw(cpuMilli: 85000), t);
      expect(alerts.single.kind, HardwareAlertKind.cpuHot);
      expect(alerts.single.isCritical, isTrue);
    });

    test('custom thresholds are used', () {
      const low = AlertThresholds(cpuWarnC: 60, boardWarnC: 40);
      final alerts = evaluateHardware(
        hw(cpuMilli: 61000, boardMilli: 41000),
        low,
      );
      expect(alerts.map((a) => a.kind), [
        HardwareAlertKind.cpuHot,
        HardwareAlertKind.boardHot,
      ]);
    });

    test('board sensors are amber; nvme is not a board sensor', () {
      final alerts = evaluateHardware(
        hw(boardMilli: 70000, nvmeMilli: 90000),
        t,
      );
      expect(alerts.single.kind, HardwareAlertKind.boardHot);
      expect(alerts.single.isCritical, isFalse);
      expect(alerts.single.subject, 'acpitz/temp1');
    });

    test('fan at 0 RPM with CPU at 50 C or more is a stall', () {
      final alerts = evaluateHardware(
        hw(cpuMilli: 50000, fans: {'cpu_fan': 0}),
        t,
      );
      expect(alerts.single.kind, HardwareAlertKind.fanStall);
      expect(alerts.single.isCritical, isTrue);
    });

    test('fan at 0 RPM with a cool CPU is not a stall (idle stop)', () {
      expect(
        evaluateHardware(hw(cpuMilli: 49000, fans: {'cpu_fan': 0}), t),
        isEmpty,
      );
      expect(evaluateHardware(hw(fans: {'cpu_fan': 0}), t), isEmpty);
    });

    test('a fan seen spinning earlier is a stall even when cool', () {
      final alerts = evaluateHardware(
        hw(cpuMilli: 30000, fans: {'cpu_fan': 0}),
        t,
        spinningBefore: {'nct6798/cpu_fan'},
      );
      expect(alerts.single.kind, HardwareAlertKind.fanStall);
    });

    test('a spinning fan never alerts; stall alerts can be switched off', () {
      expect(
        evaluateHardware(hw(cpuMilli: 70000, fans: {'cpu_fan': 1200}), t),
        isEmpty,
      );
      expect(
        evaluateHardware(
          hw(cpuMilli: 70000, fans: {'cpu_fan': 0}),
          const AlertThresholds(fanStallEnabled: false),
        ),
        isEmpty,
      );
    });

    test('tracker remembers spinning fans across probes of one visit', () {
      final tracker = HardwareAlertTracker();
      expect(
        tracker.evaluate(hw(cpuMilli: 30000, fans: {'cpu_fan': 900}), t),
        isEmpty,
      );
      // Cool CPU, fan now 0: only the "was spinning" clause can fire.
      expect(
        tracker
            .evaluate(hw(cpuMilli: 30000, fans: {'cpu_fan': 0}), t)
            .single
            .kind,
        HardwareAlertKind.fanStall,
      );
      // A new visit starts clean.
      expect(
        HardwareAlertTracker().evaluate(
          hw(cpuMilli: 30000, fans: {'cpu_fan': 0}),
          t,
        ),
        isEmpty,
      );
    });
  });

  group('dedupeAlerts', () {
    final now = DateTime(2026, 11, 29, 12);
    const alert = HardwareAlert(
      kind: HardwareAlertKind.cpuHot,
      subject: 'cpu',
      celsius: 90,
    );
    const other = HardwareAlert(
      kind: HardwareAlertKind.fanStall,
      subject: 'nct6798/cpu_fan',
    );

    test('first time is fresh, repeat inside 6 hours is silent', () {
      final first = dedupeAlerts({}, 'node1', [alert], now);
      expect(first.fresh, [alert]);
      final again = dedupeAlerts(first.updated, 'node1', [
        alert,
      ], now.add(const Duration(hours: 5, minutes: 59)));
      expect(again.fresh, isEmpty);
    });

    test('fresh again after 6 hours', () {
      final first = dedupeAlerts({}, 'node1', [alert], now);
      final later = dedupeAlerts(first.updated, 'node1', [
        alert,
      ], now.add(const Duration(hours: 6)));
      expect(later.fresh, [alert]);
    });

    test('is per node and per alert', () {
      final first = dedupeAlerts({}, 'node1', [alert], now);
      expect(dedupeAlerts(first.updated, 'node2', [alert], now).fresh, [alert]);
      expect(dedupeAlerts(first.updated, 'node1', [alert, other], now).fresh, [
        other,
      ]);
    });

    test('drops stale entries and survives a JSON round trip', () {
      final old = {
        'n|cpuHot:cpu': now.millisecondsSinceEpoch - 7 * 3600 * 1000,
      };
      final result = dedupeAlerts(old, 'node1', [], now);
      expect(result.updated, isEmpty);
      final map = {'a': 1, 'b': 2};
      expect(decodeDedupeMap(encodeDedupeMap(map)), map);
      expect(decodeDedupeMap('not json'), isEmpty);
      expect(decodeDedupeMap(null), isEmpty);
    });
  });

  group('readHardwareOnce', () {
    test('opens one session, reads once, closes it', () async {
      final transport = _OneShotTransport(
        '\n__PVEM_z_BEGIN__\nT|coretemp|temp1|Package id 0|88000\n'
        '__PVEM_z_END__\n',
      );
      var opened = 0;
      final result = await readHardwareOnce(() async {
        opened++;
        return transport;
      }, nonce: 'z');
      expect(opened, 1);
      expect(result!.cpuPackage!.celsius, 88);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(transport.closed, isTrue);
      expect(transport.sent.where((s) => s.contains('_BEGIN__')).length, 1);
    });

    test('returns null when the probe is unavailable', () async {
      final result = await readHardwareOnce(
        () async => throw StateError('no shell'),
      );
      expect(result, isNull);
    });
  });

  group('widgets', () {
    Widget app(Widget child) => MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: Scaffold(body: child),
    );

    testWidgets(
      'banner is red for critical, amber for board, empty otherwise',
      (tester) async {
        await tester.pumpWidget(
          app(
            HardwareAlertBanner(
              alerts: evaluateHardware(hw(cpuMilli: 90000), t),
              thresholds: t,
            ),
          ),
        );
        expect(find.byKey(const Key('alertBannerRed')), findsOneWidget);
        expect(find.textContaining('CPU at 90'), findsOneWidget);

        await tester.pumpWidget(
          app(
            HardwareAlertBanner(
              alerts: evaluateHardware(hw(boardMilli: 75000), t),
              thresholds: t,
            ),
          ),
        );
        expect(find.byKey(const Key('alertBannerAmber')), findsOneWidget);

        await tester.pumpWidget(
          app(const HardwareAlertBanner(alerts: [], thresholds: t)),
        );
        expect(find.byKey(const Key('alertBannerRed')), findsNothing);
        expect(find.byKey(const Key('alertBannerAmber')), findsNothing);
      },
    );

    testWidgets('banner uses the b.* status tokens in the light theme', (
      tester,
    ) async {
      for (final (hot, key, token) in [
        (90000, 'alertBannerRed', BPalette.light.bad),
        (null, 'alertBannerAmber', BPalette.light.warn),
      ]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: buildBTheme(
              brightness: Brightness.light,
              accent: AccentChoice.crimson.color,
            ),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('en'),
            home: Scaffold(
              body: HardwareAlertBanner(
                alerts: evaluateHardware(
                  hot == null ? hw(boardMilli: 75000) : hw(cpuMilli: hot),
                  t,
                ),
                thresholds: t,
              ),
            ),
          ),
        );
        expect(find.byKey(Key(key)), findsOneWidget);
        expect(find.byType(BPanel), findsOneWidget);
        expect(tester.widget<BPanel>(find.byType(BPanel)).color, token);
        expect(tester.widget<Icon>(find.byType(Icon)).color, token);
      }
    });

    testWidgets('node list shows a badge from the latest result', (
      tester,
    ) async {
      const node = PveNode(
        name: 'node1',
        status: 'online',
        cpu: 0.1,
        memoryUsed: 1,
        memoryTotal: 2,
      );
      await tester.pumpWidget(
        app(
          CustomScrollView(
            slivers: [
              NodeGrid(
                nodes: const [node],
                permissionDenied: false,
                onNodeTap: (_) {},
                serverOrigin: 'https://pve:8006',
              ),
            ],
          ),
        ),
      );
      expect(find.byKey(const Key('nodeAlertBadge')), findsNothing);

      NodeAlertStore.instance.update(
        'https://pve:8006',
        'node1',
        evaluateHardware(hw(cpuMilli: 90000), t),
      );
      await tester.pump();
      expect(find.byKey(const Key('nodeAlertBadge')), findsOneWidget);

      NodeAlertStore.instance.update('https://pve:8006', 'node1', const []);
      await tester.pump();
      expect(find.byKey(const Key('nodeAlertBadge')), findsNothing);
    });
  });
}

class _OneShotTransport implements ProbeTransport {
  _OneShotTransport(this.reply);

  final String reply;
  final _controller = StreamController<String>();
  final sent = <String>[];
  var closed = false;

  @override
  Stream<String> get output => _controller.stream;

  @override
  void send(String data) {
    sent.add(data);
    if (data.contains('_BEGIN__')) {
      scheduleMicrotask(() => _controller.add(reply));
    }
  }

  @override
  Future<void> close() async {
    closed = true;
  }
}
