import 'dart:convert';

import 'package:pve_manager/data/models/node_hardware.dart';

/// User-chosen limits for the hardware alerts.
class AlertThresholds {
  const AlertThresholds({
    this.cpuWarnC = defaultCpuWarnC,
    this.boardWarnC = defaultBoardWarnC,
    this.fanStallEnabled = true,
  });

  static const defaultCpuWarnC = 85;
  static const defaultBoardWarnC = 70;

  final int cpuWarnC;
  final int boardWarnC;
  final bool fanStallEnabled;
}

enum HardwareAlertKind { cpuHot, boardHot, fanStall }

class HardwareAlert {
  const HardwareAlert({
    required this.kind,
    required this.subject,
    this.celsius,
    this.cpuCelsius,
  });

  final HardwareAlertKind kind;

  /// Sensor or fan name, for example "coretemp/Package id 0" or "cpu_fan".
  final String subject;

  /// Reading for the temperature alerts.
  final double? celsius;

  /// CPU reading at the time of a fan stall, when known.
  final double? cpuCelsius;

  /// Red for a stall or a CPU over its limit; amber for board sensors.
  bool get isCritical => kind != HardwareAlertKind.boardHot;

  /// Stable id used for de-duplication.
  String get key => '${kind.name}:$subject';
}

/// A fan below this CPU reading may legitimately be stopped.
const fanStallCpuCelsius = 50.0;

String fanId(HardwareFan fan) => '${fan.chip}/${fan.label}';

/// Pure evaluation of one reading. [spinningBefore] holds the ids of fans that
/// read above 0 RPM in an earlier probe of the same visit.
List<HardwareAlert> evaluateHardware(
  NodeHardware hardware,
  AlertThresholds thresholds, {
  Set<String> spinningBefore = const <String>{},
}) {
  final alerts = <HardwareAlert>[];

  double? cpuMax;
  for (final t in hardware.cpu) {
    if (cpuMax == null || t.celsius > cpuMax) {
      cpuMax = t.celsius;
    }
  }
  if (cpuMax != null && cpuMax >= thresholds.cpuWarnC) {
    alerts.add(
      HardwareAlert(
        kind: HardwareAlertKind.cpuHot,
        subject: 'cpu',
        celsius: cpuMax,
      ),
    );
  }

  for (final t in hardware.temperatures) {
    if ((t.kind == HardwareTempKind.board ||
            t.kind == HardwareTempKind.other) &&
        t.celsius >= thresholds.boardWarnC) {
      alerts.add(
        HardwareAlert(
          kind: HardwareAlertKind.boardHot,
          subject: '${t.chip}/${t.label}',
          celsius: t.celsius,
        ),
      );
    }
  }

  if (thresholds.fanStallEnabled) {
    final cpuWarm = cpuMax != null && cpuMax >= fanStallCpuCelsius;
    for (final fan in hardware.fans) {
      if (fan.rpm == 0 && (cpuWarm || spinningBefore.contains(fanId(fan)))) {
        alerts.add(
          HardwareAlert(
            kind: HardwareAlertKind.fanStall,
            subject: fanId(fan),
            cpuCelsius: cpuMax,
          ),
        );
      }
    }
  }
  return alerts;
}

/// Evaluates successive probe readings of one node screen visit and remembers
/// which fans have been seen spinning.
class HardwareAlertTracker {
  final Set<String> _spinning = <String>{};

  List<HardwareAlert> evaluate(
    NodeHardware hardware,
    AlertThresholds thresholds,
  ) {
    final alerts = evaluateHardware(
      hardware,
      thresholds,
      spinningBefore: _spinning,
    );
    for (final fan in hardware.fans) {
      if (fan.rpm > 0) {
        _spinning.add(fanId(fan));
      }
    }
    return alerts;
  }
}

/// How long the same alert on the same node stays silent after a notification.
const alertDedupeWindow = Duration(hours: 6);

class DedupeResult {
  const DedupeResult({required this.fresh, required this.updated});

  /// Alerts that should produce a notification now.
  final List<HardwareAlert> fresh;

  /// New "last notified" map (epoch milliseconds), with stale entries dropped.
  final Map<String, int> updated;
}

/// [lastNotified] maps "nodeKey|alertKey" to epoch milliseconds.
DedupeResult dedupeAlerts(
  Map<String, int> lastNotified,
  String nodeKey,
  List<HardwareAlert> alerts,
  DateTime now,
) {
  final nowMs = now.millisecondsSinceEpoch;
  final windowMs = alertDedupeWindow.inMilliseconds;
  final updated = <String, int>{
    for (final e in lastNotified.entries)
      if (nowMs - e.value < windowMs) e.key: e.value,
  };
  final fresh = <HardwareAlert>[];
  for (final alert in alerts) {
    final key = '$nodeKey|${alert.key}';
    final last = updated[key];
    if (last == null || nowMs - last >= windowMs) {
      fresh.add(alert);
      updated[key] = nowMs;
    }
  }
  return DedupeResult(fresh: fresh, updated: updated);
}

Map<String, int> decodeDedupeMap(String? raw) {
  if (raw == null || raw.isEmpty) {
    return <String, int>{};
  }
  try {
    final decoded = jsonDecode(raw);
    if (decoded is Map) {
      return {
        for (final e in decoded.entries)
          if (e.value is num) e.key.toString(): (e.value as num).toInt(),
      };
    }
  } on FormatException {
    // Fall through to an empty map.
  }
  return <String, int>{};
}

String encodeDedupeMap(Map<String, int> map) => jsonEncode(map);
