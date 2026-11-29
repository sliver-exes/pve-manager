import 'package:flutter/material.dart';

enum GuestAction {
  start('start', Icons.play_arrow_rounded),
  shutdown('shutdown', Icons.power_settings_new_rounded),
  reboot('reboot', Icons.restart_alt_rounded),
  stop('stop', Icons.stop_rounded),
  suspend('suspend', Icons.pause_circle_outline_rounded, qemuOnly: true),
  resume('resume', Icons.play_circle_outline_rounded, qemuOnly: true),
  reset('reset', Icons.refresh_rounded, qemuOnly: true);

  const GuestAction(this.api, this.icon, {this.qemuOnly = false});

  final String api;
  final IconData icon;

  /// Offered for VMs only (containers have no suspend, resume or reset).
  final bool qemuOnly;

  /// Needs a confirm dialog: the guest is cut off without a clean shutdown.
  bool get needsConfirm => this == stop || this == reset;

  bool isAvailableFor(String guestType) => !qemuOnly || guestType == 'qemu';
}
