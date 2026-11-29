import 'package:flutter/material.dart';

import 'package:pve_manager/core/alerts/hardware_alerts.dart';
import 'package:pve_manager/core/l10n/l10n_extensions.dart';
import 'package:pve_manager/core/ui/status_glow_chip.dart';
import 'package:pve_manager/data/services/background_alerts.dart'
    show describeAlert;

/// Red (fan stall or CPU over its limit) or amber (board sensors) banner at
/// the top of the node screen. Renders nothing without alerts.
class HardwareAlertBanner extends StatelessWidget {
  const HardwareAlertBanner({
    super.key,
    required this.alerts,
    required this.thresholds,
  });

  final List<HardwareAlert> alerts;
  final AlertThresholds thresholds;

  @override
  Widget build(BuildContext context) {
    if (alerts.isEmpty) {
      return const SizedBox.shrink();
    }
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final critical = alerts.any((a) => a.isCritical);
    final tint = critical ? GlassStatusColors.error : GlassStatusColors.warning;
    final foreground = scheme.onSurface;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: DecoratedBox(
        key: Key(critical ? 'alertBannerRed' : 'alertBannerAmber'),
        decoration: BoxDecoration(
          color: tint.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: tint.withValues(alpha: 0.55)),
          boxShadow: [
            BoxShadow(color: tint.withValues(alpha: 0.28), blurRadius: 16),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                critical ? Icons.warning_rounded : Icons.warning_amber_rounded,
                color: tint,
                semanticLabel: l10n.alertBadgeTooltip,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  alerts
                      .map((a) => describeAlert(l10n, a, thresholds))
                      .join('\n'),
                  style: TextStyle(
                    color: foreground,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
