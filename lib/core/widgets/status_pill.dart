import 'package:flutter/material.dart';

import 'package:pve_manager/core/l10n/l10n_extensions.dart';
import 'package:pve_manager/core/theme/app_tokens.dart';
import 'package:pve_manager/ui/b_theme_extensions.dart';
import 'package:pve_manager/ui/widgets/b_status_dot.dart';

/// Status chip (running, stopped, warning, error): a 6 px dot, with a static
/// glow for live and problem states, and the state as text in a 1 px
/// bordered 5 dp box. Colours come from the b.* status tokens, so they hold
/// contrast in both themes.
class StatusPill extends StatelessWidget {
  const StatusPill({required this.status, super.key});

  final String status;

  @override
  Widget build(BuildContext context) {
    final b = context.b;
    final sc = context.statusColors;
    final running = status == 'online' || status == 'running';
    final color = switch (status) {
      'online' || 'running' || 'OK' => sc.ok,
      final String w when w.startsWith('WARNINGS') => sc.warn,
      'stopped' => b.fg3Text,
      'permissionDenied' => b.fg2,
      _ => sc.bad,
    };
    // Only live/problem states glow; "stopped" stays calm.
    final glow =
        running ||
        (status != 'stopped' && status != 'permissionDenied' && status != 'OK');
    final fill = color.withValues(alpha: 0.12);
    // AA: the label reaches 4.5:1 on the tinted chip.
    final text = ensureContrast(color, Color.alphaBlend(fill, b.bg));
    return DecoratedBox(
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(AppRadius.chip),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 2, AppSpace.sm, 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            BStatusDot(color: color, glow: glow),
            const SizedBox(width: 2),
            Flexible(
              child: Text(
                localizedStatus(context.l10n, status),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(
                  context,
                ).textTheme.labelSmall?.copyWith(color: text),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
