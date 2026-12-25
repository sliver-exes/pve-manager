import 'package:flutter/material.dart';
import 'package:pve_manager/core/l10n/l10n_extensions.dart';
import 'package:pve_manager/core/ui/motion.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';
import 'package:pve_manager/ui/tokens.dart';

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
      shape: Border(
        bottom: BorderSide(color: scheme.error.withValues(alpha: 0.4)),
      ),
      child: Semantics(
        button: true,
        onTapHint: l10n.retry,
        child: InkWell(
          key: const Key('staleBanner'),
          onTap: onRetry,
          splashFactory: NoSplash.splashFactory,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: kBMinHit),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  Icon(
                    Icons.cloud_off_rounded,
                    size: 20,
                    color: scheme.onErrorContainer,
                  ),
                  const SizedBox(width: 8),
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
        ),
      ),
    );
  }
}

/// Consecutive refresh failures before the "offline" banner is shown. One
/// failed tick is usually a blip; the next successful one clears it.
const int staleAfterFailures = 2;

/// Shows [child] with an optional [StaleBanner] above it. The child keeps the
/// same position in the tree whether the banner is shown or not, so scroll
/// offsets and filters inside it survive; it is never dimmed.
class StaleBannerFrame extends StatelessWidget {
  const StaleBannerFrame({
    required this.stale,
    required this.onRetry,
    required this.child,
    this.lastUpdated,
    super.key,
  });

  final bool stale;
  final DateTime? lastUpdated;
  final VoidCallback onRetry;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SmoothReveal(
          show: stale,
          child: StaleBanner(lastUpdated: lastUpdated, onRetry: onRetry),
        ),
        Expanded(child: child),
      ],
    );
  }
}
