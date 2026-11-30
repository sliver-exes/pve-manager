import 'package:flutter/material.dart';

import 'package:pve_manager/core/l10n/l10n_extensions.dart';
import 'package:pve_manager/core/ui/status_glow_chip.dart';

class StatusPill extends StatelessWidget {
  const StatusPill({required this.status, super.key});

  final String status;

  @override
  Widget build(BuildContext context) {
    final running = status == 'online' || status == 'running';
    final color = switch (status) {
      'online' || 'running' || 'OK' => GlassStatusColors.running,
      final String w when w.startsWith('WARNINGS') => GlassStatusColors.warning,
      'stopped' => GlassStatusColors.stopped,
      'permissionDenied' => Theme.of(context).colorScheme.onSurfaceVariant,
      _ => GlassStatusColors.error,
    };
    final icon = switch (status) {
      'online' || 'running' => Icons.play_circle_rounded,
      'OK' => Icons.check_circle_rounded,
      final String w when w.startsWith('WARNINGS') => Icons.warning_rounded,
      'stopped' => Icons.stop_circle_rounded,
      'permissionDenied' => Icons.lock_rounded,
      _ => Icons.error_rounded,
    };
    return StatusGlowChip(
      label: localizedStatus(context.l10n, status),
      color: color,
      icon: icon,
      // Only live/problem states glow; "stopped" stays calm.
      glow:
          running ||
          (status != 'stopped' &&
              status != 'permissionDenied' &&
              status != 'OK'),
    );
  }
}
