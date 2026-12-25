import 'package:flutter/material.dart';
import 'package:pve_manager/core/alerts/hardware_alerts.dart';
import 'package:pve_manager/core/l10n/l10n_extensions.dart';
import 'package:pve_manager/core/theme/app_tokens.dart';
import 'package:pve_manager/data/services/background_alerts.dart'
    show describeAlert;
import 'package:pve_manager/ui/b_theme_extensions.dart';
import 'package:pve_manager/ui/widgets/b_section.dart';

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
    final b = context.b;
    final critical = alerts.any((a) => a.isCritical);
    // b.* status tokens already hold contrast in both themes.
    final status = context.statusColors;
    final tint = critical ? status.bad : status.warn;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.lg),
      child: SizedBox(
        width: double.infinity,
        child: BPanel(
          key: Key(critical ? 'alertBannerRed' : 'alertBannerAmber'),
          color: tint,
          padding: const EdgeInsets.all(AppSpace.md),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                critical ? Icons.warning_rounded : Icons.warning_amber_rounded,
                color: tint,
                semanticLabel: l10n.alertBadgeTooltip,
              ),
              const SizedBox(width: AppSpace.md),
              Expanded(
                child: Text(
                  alerts
                      .map((a) => describeAlert(l10n, a, thresholds))
                      .join('\n'),
                  style: TextStyle(color: b.fg, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
