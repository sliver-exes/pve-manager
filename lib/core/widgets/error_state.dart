import 'package:flutter/material.dart';

import 'package:pve_manager/core/l10n/l10n_extensions.dart';
import 'package:pve_manager/ui/b_theme_extensions.dart';
import 'package:pve_manager/ui/widgets/b_button.dart';
import 'package:pve_manager/ui/widgets/b_empty_state.dart';

class ErrorState extends StatelessWidget {
  const ErrorState({required this.message, required this.onRetry, super.key});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return BEmptyState(
      icon: Icons.cloud_off_rounded,
      iconColor: context.statusColors.bad,
      text: message,
      action: BButton(
        label: context.l10n.retry,
        icon: Icons.refresh_rounded,
        onPressed: onRetry,
      ),
    );
  }
}
