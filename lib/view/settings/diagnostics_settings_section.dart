import 'package:flutter/material.dart';

import 'package:pve_manager/core/diagnostics/diagnostics_log.dart';
import 'package:pve_manager/core/l10n/l10n_extensions.dart';
import 'package:pve_manager/core/ui/app_section.dart';
import 'package:pve_manager/core/widgets/copyable_text.dart';

/// One tap copies version, OS, PVE version and the last error. No secrets.
class DiagnosticsSettingsSection extends StatelessWidget {
  const DiagnosticsSettingsSection({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AppSection(
      child: ListTile(
        key: const Key('copyDiagnostics'),
        leading: const Icon(Icons.bug_report_rounded),
        title: Text(l10n.copyDiagnostics),
        subtitle: Text(l10n.copyDiagnosticsHint),
        trailing: const Icon(Icons.copy_rounded),
        onTap: () =>
            copyToClipboard(context, DiagnosticsLog.instance.report()),
      ),
    );
  }
}
