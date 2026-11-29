/// Serial-console related facts read from a QEMU VM configuration.
class GuestTerminalInfo {
  const GuestTerminalInfo({this.serialPort, this.vga});

  /// Reads the first existing serial port (preferring `serial0`) and the
  /// `vga` value from a VM config map.
  factory GuestTerminalInfo.fromConfig(Map<String, dynamic> config) {
    String? serialPort;
    for (final key in const ['serial0', 'serial1', 'serial2', 'serial3']) {
      final value = config[key];
      if (value != null && value.toString().trim().isNotEmpty) {
        serialPort = key;
        break;
      }
    }
    final vga = config['vga']?.toString().trim();
    return GuestTerminalInfo(
      serialPort: serialPort,
      vga: vga == null || vga.isEmpty ? null : vga,
    );
  }

  final String? serialPort;
  final String? vga;

  bool get hasSerial => serialPort != null;

  /// A `vga` value starting with `serial` means the VM has no graphics.
  bool get hasNoGraphics => vga?.startsWith('serial') ?? false;
}
