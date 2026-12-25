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
    return StatusGlowChip(
      label: localizedStatus(context.l10n, status),
      color: color,
      // Only live/problem states glow; "stopped" stays calm.
      glow:
          running ||
          (status != 'stopped' &&
              status != 'permissionDenied' &&
              status != 'OK'),
    );
  }
}
