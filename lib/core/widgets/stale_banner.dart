import 'package:flutter/material.dart';

import 'package:pve_manager/core/l10n/l10n_extensions.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';

/// "3 min ago" style text for how old the data is.
String formatAgo(AppLocalizations l10n, Duration age) {
  if (age.inMinutes < 1) {
    return l10n.agoJustNow;
  }
  if (age.inHours < 1) {
    return l10n.agoMinutes(age.inMinutes);
  }
  if (age.inDays < 1) {
    return l10n.agoHours(age.inHours);
  }
  return l10n.agoDays(age.inDays);
}

/// Banner shown above data that could not be refreshed. One tap retries.
class StaleBanner extends StatelessWidget {
  const StaleBanner({
    required this.onRetry,
    this.lastUpdated,
    this.now,
    super.key,
  });

  /// When the shown data was loaded; null when only a saved copy is shown.
  final DateTime? lastUpdated;
  final VoidCallback onRetry;

  /// Replaceable clock for tests.
  final DateTime Function()? now;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final updated = lastUpdated;
    final text = updated == null
        ? l10n.staleDataBannerUnknown
        : l10n.staleDataBanner(
            formatAgo(l10n, (now ?? DateTime.now)().difference(updated)),
          );
    return Material(
      color: scheme.errorContainer,
      child: InkWell(
        key: const Key('staleBanner'),
        onTap: onRetry,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              Icon(
                Icons.cloud_off_rounded,
                size: 20,
                color: scheme.onErrorContainer,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  text,
                  style: TextStyle(color: scheme.onErrorContainer),
                ),
              ),
              Icon(
                Icons.refresh_rounded,
                size: 20,
                color: scheme.onErrorContainer,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
