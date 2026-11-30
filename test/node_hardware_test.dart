import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/data/models/node_hardware.dart';
import 'package:pve_manager/data/services/node_hardware_probe.dart';

const _intel = [
  'T|coretemp|temp1|Package id 0|52000',
  'T|coretemp|temp2|Core 0|50000',
  'T|coretemp|temp3|Core 1|55000',
  'T|cros_ec|temp1||41000',
  'T|nvme|temp1|Composite|38850',
  'T|nvme|temp1|Composite|44000',
  'T|acpitz|temp1||27800',
  'F|cros_ec|fan1||2400',
  'Z|x86_pkg_temp|52000',
  'Z|acpitz|27800',
  'Z|TSR0|45000',
  'Z|bogus|900000',
  'N|eno1|1000|full|up',
  'N|eno2|100|full|up',
  'N|enp5s0|10000|full|up',
  'N|eno3|-1||down',
  'N|bond0|2000|full|up',
  'N|eno4||| down',
];

void main() {
  probeRealLayoutTests();
  probeScriptOutputTest();
  test('Intel coretemp, cros_ec, nvme and zones', () {
    final hw = NodeHardware.parse(_intel);
    expect(hw.cpuPackage!.celsius, 52);
    expect(hw.hottestCore!.celsius, 55);
    expect(hw.cpuCores, hasLength(2));
    // x86_pkg_temp dropped because coretemp exists.
    expect(hw.cpu, hasLength(3));
    final nvme = hw.ofKind(HardwareTempKind.nvme);
    expect(nvme.map((t) => t.chip), ['nvme1', 'nvme2']);
    expect(nvme.first.celsius, closeTo(38.85, 0.001));
    final board = hw.ofKind(HardwareTempKind.board);
    // acpitz zone duplicates the acpitz hwmon chip; TSR0 is kept.
    expect(board.map((t) => t.chip), ['cros_ec', 'acpitz', 'TSR0']);
    // implausible value ignored
    expect(hw.temperatures.any((t) => t.chip == 'bogus'), isFalse);
    expect(hw.fans.single.rpm, 2400);
  });

  test('x86_pkg_temp zone is used when there is no coretemp', () {
    final hw = NodeHardware.parse(['Z|x86_pkg_temp|61000']);
    expect(hw.cpuPackage!.celsius, 61);
  });

  test('AMD k10temp', () {
    final hw = NodeHardware.parse([
      'T|k10temp|temp1|Tctl|67125',
      'T|k10temp|temp3|Tccd1|60000',
    ]);
    expect(hw.cpu, hasLength(2));
    expect(hw.cpuPackage!.label, 'Tctl');
    expect(hw.cpuPackage!.celsius, closeTo(67.125, 0.001));
  });

  test('NIC speeds, down and bond', () {
    final nics = NodeHardware.parse(_intel).nics;
    expect(nics.map((n) => n.name), [
      'eno1',
      'eno2',
      'enp5s0',
      'eno3',
      'bond0',
      'eno4',
    ]);
    expect(HardwareNic.formatSpeed(10000), '10 Gb/s');
    expect(HardwareNic.formatSpeed(1000), '1000 Mb/s');
    expect(nics[0].isSlow, isFalse);
    expect(nics[1].isSlow, isTrue);
    expect(nics[3].speedMbps, isNull);
    expect(nics[3].isSlow, isTrue);
    expect(nics[4].speedMbps, 2000);
  });

  group('marker extraction', () {
    test('strips ANSI and CR, ignores echoed command', () {
      const n = 'abc123';
      const raw =
          "\x1B[?2004hroot@pve:~# printf '\\n__PVEM_${n}_BEGIN__\\n'; x\r\n"
          '\x1B[0m\r\n__PVEM_${n}_BEGIN__\r\n'
          'T|coretemp|temp1|Package id 0|50000\r\n'
          '__PVEM_${n}_END__\r\n';
      final result = extractProbeBlock(raw, n);
      expect(result.sawBegin, isTrue);
      expect(result.lines, ['T|coretemp|temp1|Package id 0|50000']);
    });

    test('incomplete block keeps waiting', () {
      const n = 'x';
      final result = extractProbeBlock('\n__PVEM_${n}_BEGIN__\nT|a', n);
      expect(result.sawBegin, isTrue);
      expect(result.lines, isNull);
    });

    test('no marker', () {
      expect(extractProbeBlock('login: ', 'x').sawBegin, isFalse);
    });
  });

  group('probe session', () {
    test('parses output and re-sends the probe on one session', () async {
      final transport = _FakeTransport();
      var opened = 0;
      final probe = NodeHardwareProbe(
        nonce: 'n1',
        interval: const Duration(milliseconds: 30),
        transportFactory: () async {
          opened++;
          return transport;
        },
      );
      addTearDown(probe.dispose);
      await probe.start();
      await probe.start();
      transport.emit(
        '\n__PVEM_n1_BEGIN__\nT|coretemp|temp1|Package id 0|50000\n'
        '__PVEM_n1_END__\n',
      );
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(probe.state, NodeHardwareProbeState.available);
      expect(probe.hardware!.cpuPackage!.celsius, 50);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(opened, 1);
      expect(
        transport.sent.where((s) => s.contains('_BEGIN__')).length,
        greaterThan(1),
      );
      expect(transport.sent.first, startsWith('unset HISTFILE'));
      expect(transport.sent.first, nodeHardwareProbeInit);
      expect(transport.sent[1], contains('_BEGIN__'));
    });

    test('unavailable when no BEGIN marker arrives in time', () async {
      final transport = _FakeTransport();
      final probe = NodeHardwareProbe(
        nonce: 'n2',
        beginTimeout: const Duration(milliseconds: 40),
        transportFactory: () async => transport,
      );
      addTearDown(probe.dispose);
      await probe.start();
      transport.emit('login: ');
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(probe.state, NodeHardwareProbeState.unavailable);
      expect(transport.closed, isTrue);
      await probe.start();
      expect(probe.state, NodeHardwareProbeState.unavailable);
    });

    test('unavailable when the transport cannot open', () async {
      final probe = NodeHardwareProbe(
        transportFactory: () async => throw StateError('denied'),
      );
      addTearDown(probe.dispose);
      await probe.start();
      expect(probe.state, NodeHardwareProbeState.unavailable);
    });
  });
}

class _FakeTransport implements ProbeTransport {
  final _controller = StreamController<String>();
  final sent = <String>[];
  var closed = false;

  void emit(String data) => _controller.add(data);

  @override
  Stream<String> get output => _controller.stream;

  @override
  void send(String data) => sent.add(data);

  @override
  Future<void> close() async {
    closed = true;
  }
}

void probeRealLayoutTests() {
  const real = [
    'T|coretemp|temp1|Package id 0|53000',
    'T|coretemp|temp2|Core 0|52000',
    'T|coretemp|temp3|Core 1|53000',
    'T|coretemp|temp4|Core 2|52000',
    'T|coretemp|temp5|Core 3|51000',
    'T|pch_skylake|temp1||52000',
    'T|cros_ec|temp1|TMP431_Internal|49900',
    'T|cros_ec|temp2|TMP431_Sensor_1|49900',
    'F|cros_ec|fan1|||1',
    'T|nvme|temp1|Composite|39900',
    'T|iwlwifi_1|temp1||',
    'Z|x86_pkg_temp|53000',
    'Z|acpitz|',
  ];
  test('real Chromebox layout: package 53, fan fault, unreadable skipped', () {
    final hw = NodeHardware.parse(real);
    expect(hw.cpuPackage!.celsius, 53);
    expect(hw.cpuCores, hasLength(4));
    expect(hw.faultedFans, hasLength(1));
    expect(hw.faultedFans.single.rpm, 0);
    expect(hw.ofKind(HardwareTempKind.nvme).single.celsius, closeTo(39.9, .01));
    expect(hw.temperatures.any((t) => t.chip == 'iwlwifi_1'), isFalse);
    expect(hw.temperatures.any((t) => t.chip == 'pch_skylake'), isTrue);
  });

  test('probe failure reasons', () {
    expect(classifyProbeError(TimeoutException('x')), ProbeFailure.timeout);
    expect(
      classifyProbeError(const ProbeException(ProbeFailure.auth)),
      ProbeFailure.auth,
    );
    expect(
      classifyProbeError(Exception('CERTIFICATE_VERIFY_FAILED')),
      ProbeFailure.tls,
    );
    expect(classifyProbeError(Exception('boom')), ProbeFailure.connect);
  });
}

/// Output of the real probe script run in debian:stable-slim against a fake
/// sysfs tree with an unreadable fan1_input (fault) and unreadable iwlwifi.
void probeScriptOutputTest() {
  test('probe script output on fake sysfs parses to package 53 + fan fault', () {
    final hw = NodeHardware.parse(const [
      'T|coretemp|temp1|Package id 0|53000',
      'T|coretemp|temp2|Core 0|52000',
      'T|coretemp|temp3|Core 1|51900',
      'T|cros_ec|temp1|TMP431_Internal|49900',
      'F|cros_ec|fan1|||1',
      'T|nvme|temp1|Composite|39900',
      'Z|x86_pkg_temp|53000',
    ]);
    expect(hw.cpuPackage!.celsius, 53);
    expect(hw.faultedFans, hasLength(1));
  });
}
