import 'package:flutter/material.dart';
import 'package:pve_manager/core/l10n/l10n_extensions.dart';
import 'package:pve_manager/ui/b_theme_extensions.dart';
import 'package:pve_manager/ui/tokens.dart';
import 'package:pve_manager/ui/widgets/b_dialog.dart';

/// Asks whether to trust a self-signed certificate, or a replacement for the
/// one pinned earlier.
class CertificateTrustDialog extends StatelessWidget {
  const CertificateTrustDialog({
    required this.host,
    required this.fingerprint,
    this.previousFingerprint,
    super.key,
  });

  final String host;
  final String fingerprint;

  /// The pinned fingerprint when the certificate changed, otherwise null.
  final String? previousFingerprint;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final previous = previousFingerprint;
    final changed = previous != null && previous.isNotEmpty;
    final mono = theme.textTheme.bodyMedium?.copyWith(
      fontFamily: kMonoFamily,
      color: context.b.fg2,
    );

    return BDialog(
      title: Text(
        changed ? l10n.certificateChangedTitle : l10n.trustCertificateTitle,
      ),
      scrollable: false,
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              changed
                  ? l10n.certificateChangedBody(host)
                  : l10n.trustCertificateBody(host),
            ),
            if (changed) ...[
              const SizedBox(height: 12),
              Text(l10n.certificatePinned, style: theme.textTheme.labelLarge),
              SelectableText(previous, style: mono),
            ],
            const SizedBox(height: 12),
            Text(
              changed ? l10n.certificatePresented : l10n.certificateFingerprint,
              style: theme.textTheme.labelLarge,
            ),
            SelectableText(fingerprint, style: mono),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.trustCertificate),
        ),
      ],
    );
  }
}
