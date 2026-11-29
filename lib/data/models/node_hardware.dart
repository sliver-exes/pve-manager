enum HardwareTempKind { cpuPackage, cpuCore, cpuOther, nvme, board, other }

class HardwareTemperature {
  const HardwareTemperature({
    required this.chip,
    required this.label,
    required this.celsius,
    required this.kind,
    this.fromThermalZone = false,
  });

  final String chip;
  final String label;
  final double celsius;
  final HardwareTempKind kind;
  final bool fromThermalZone;

  bool get isCpu =>
      kind == HardwareTempKind.cpuPackage ||
      kind == HardwareTempKind.cpuCore ||
      kind == HardwareTempKind.cpuOther;
}

class HardwareFan {
  const HardwareFan({
    required this.chip,
    required this.label,
    required this.rpm,
    this.fault = false,
  });

  final String chip;
  final String label;

  /// 0 when the fan reports no reading (for example while faulted).
  final int rpm;

  /// True when hwmon reports `fanN_fault` = 1.
  final bool fault;
}

class HardwareNic {
  const HardwareNic({
    required this.name,
    required this.speedMbps,
    required this.duplex,
    required this.operstate,
  });

  final String name;

  /// Null means no link (empty or -1 in sysfs).
  final int? speedMbps;
  final String duplex;
  final String operstate;

  bool get hasLink => speedMbps != null;

  /// A wired port that is down or linked below 1 Gb/s.
  bool get isSlow => speedMbps == null || speedMbps! < 1000;

  /// "10 Gb/s" for round multiples of 1000 from 10000 up, else "1000 Mb/s".
  static String formatSpeed(int mbps) {
    if (mbps >= 10000 && mbps % 1000 == 0) {
      return '${mbps ~/ 1000} Gb/s';
    }
    return '$mbps Mb/s';
  }
}

/// Hardware readings parsed from the node shell sysfs probe.
class NodeHardware {
  const NodeHardware({
    this.temperatures = const <HardwareTemperature>[],
    this.fans = const <HardwareFan>[],
    this.nics = const <HardwareNic>[],
  });

  /// Parses the lines printed between the probe markers.
  factory NodeHardware.parse(Iterable<String> lines) {
    final hwmon = <HardwareTemperature>[];
    final zones = <HardwareTemperature>[];
    final fans = <HardwareFan>[];
    final nics = <HardwareNic>[];

    // Several hwmon devices can share one chip name (for example nvme).
    final chipIndex = <String, int>{};
    final seenIds = <String, Set<String>>{};

    for (final raw in lines) {
      final parts = raw.trim().split('|');
      if (parts.isEmpty) {
        continue;
      }
      switch (parts[0]) {
        case 'T' when parts.length >= 5:
          final celsius = _celsius(parts[4]);
          if (celsius == null) {
            continue;
          }
          final chip = parts[1];
          final id = parts[2];
          final ids = seenIds.putIfAbsent(chip, () => <String>{});
          if (!ids.add(id)) {
            chipIndex[chip] = (chipIndex[chip] ?? 0) + 1;
            ids
              ..clear()
              ..add(id);
          }
          final label = parts[3].trim().isEmpty ? id : parts[3].trim();
          final kind = _classify(chip, label);
          final index = chipIndex[chip] ?? 0;
          hwmon.add(
            HardwareTemperature(
              chip: kind == HardwareTempKind.nvme ? 'nvme${index + 1}' : chip,
              label: label,
              celsius: celsius,
              kind: kind,
            ),
          );
        case 'Z' when parts.length >= 3:
          final celsius = _celsius(parts[2]);
          if (celsius == null) {
            continue;
          }
          final type = parts[1].trim().isEmpty ? 'zone' : parts[1].trim();
          zones.add(
            HardwareTemperature(
              chip: type,
              label: type,
              celsius: celsius,
              kind: _classifyZone(type),
              fromThermalZone: true,
            ),
          );
        case 'F' when parts.length >= 5:
          final rpm = int.tryParse(parts[4].trim());
          final fault = parts.length >= 6 && parts[5].trim() == '1';
          if (!fault && (rpm == null || rpm < 0)) {
            continue;
          }
          fans.add(
            HardwareFan(
              chip: parts[1],
              label: parts[3].trim().isEmpty ? parts[2] : parts[3].trim(),
              rpm: rpm == null || rpm < 0 ? 0 : rpm,
              fault: fault,
            ),
          );
        case 'N' when parts.length >= 5:
          final speed = int.tryParse(parts[2].trim());
          nics.add(
            HardwareNic(
              name: parts[1],
              speedMbps: speed == null || speed <= 0 ? null : speed,
              duplex: parts[3].trim(),
              operstate: parts[4].trim(),
            ),
          );
      }
    }

    final hwmonHasCpu = hwmon.any((t) => t.isCpu);
    final hwmonChips = hwmon.map((t) => t.chip).toSet();
    for (final zone in zones) {
      if (zone.isCpu && hwmonHasCpu) {
        continue;
      }
      if (hwmonChips.contains(zone.chip)) {
        continue;
      }
      if (zone.kind == HardwareTempKind.nvme &&
          hwmon.any((t) => t.kind == HardwareTempKind.nvme)) {
        continue;
      }
      hwmon.add(zone);
    }

    return NodeHardware(temperatures: hwmon, fans: fans, nics: nics);
  }

  final List<HardwareTemperature> temperatures;
  final List<HardwareFan> fans;
  final List<HardwareNic> nics;

  bool get isEmpty => temperatures.isEmpty && fans.isEmpty && nics.isEmpty;

  List<HardwareTemperature> ofKind(HardwareTempKind kind) =>
      temperatures.where((t) => t.kind == kind).toList();

  /// Fans that report a fault (not spinning).
  List<HardwareFan> get faultedFans => fans.where((f) => f.fault).toList();

  List<HardwareTemperature> get cpu =>
      temperatures.where((t) => t.isCpu).toList();

  /// The package reading, else the hottest CPU reading.
  HardwareTemperature? get cpuPackage {
    final cpus = cpu;
    if (cpus.isEmpty) {
      return null;
    }
    final packages = cpus.where((t) => t.kind == HardwareTempKind.cpuPackage);
    if (packages.isNotEmpty) {
      return packages.reduce((a, b) => a.celsius >= b.celsius ? a : b);
    }
    return cpus.reduce((a, b) => a.celsius >= b.celsius ? a : b);
  }

  List<HardwareTemperature> get cpuCores => ofKind(HardwareTempKind.cpuCore);

  HardwareTemperature? get hottestCore {
    final cores = cpuCores;
    if (cores.isEmpty) {
      return null;
    }
    return cores.reduce((a, b) => a.celsius >= b.celsius ? a : b);
  }

  static double? _celsius(String raw) {
    final milli = int.tryParse(raw.trim());
    if (milli == null) {
      return null;
    }
    final value = milli / 1000;
    return value < 5 || value > 150 ? null : value;
  }

  static HardwareTempKind _classify(String chip, String label) {
    if (chip == 'coretemp') {
      if (label.startsWith('Package')) {
        return HardwareTempKind.cpuPackage;
      }
      if (label.startsWith('Core')) {
        return HardwareTempKind.cpuCore;
      }
      return HardwareTempKind.cpuOther;
    }
    if (chip == 'k10temp' || chip == 'zenpower') {
      if (label.startsWith('Tccd') || label.startsWith('Core')) {
        return HardwareTempKind.cpuCore;
      }
      return HardwareTempKind.cpuPackage;
    }
    if (chip == 'nvme') {
      return HardwareTempKind.nvme;
    }
    return _isBoardChip(chip) ? HardwareTempKind.board : HardwareTempKind.other;
  }

  static HardwareTempKind _classifyZone(String type) {
    if (type == 'x86_pkg_temp') {
      return HardwareTempKind.cpuPackage;
    }
    return _isBoardChip(type) ? HardwareTempKind.board : HardwareTempKind.other;
  }

  static bool _isBoardChip(String chip) {
    return chip == 'cros_ec' ||
        chip == 'acpitz' ||
        chip.startsWith('pch_') ||
        chip.startsWith('TSR') ||
        chip.startsWith('nct') ||
        chip.startsWith('it8') ||
        chip.startsWith('w83');
  }
}
