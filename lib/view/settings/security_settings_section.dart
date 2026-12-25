import 'package:flutter/material.dart';
import 'package:pve_manager/core/l10n/l10n_extensions.dart';
import 'package:pve_manager/core/security/app_lock_controller.dart';
import 'package:pve_manager/core/security/app_lock_policy.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';
import 'package:pve_manager/view/settings/settings_rows.dart';

String appLockTimeoutLabel(AppLocalizations l10n, AppLockTimeout t) =>
    switch (t) {
      AppLockTimeout.immediately => l10n.appLockImmediately,
      AppLockTimeout.oneMinute => l10n.appLockOneMinute,
      AppLockTimeout.fiveMinutes => l10n.appLockFiveMinutes,
    };

/// Settings cards for the app lock and the recent-apps privacy switch.
class SecuritySettingsSection extends StatelessWidget {
  const SecuritySettingsSection({super.key, this.controller});

  /// Defaults to the app-wide controller.
  final AppLockController? controller;

  Future<void> _setLock(
    BuildContext context,
    AppLockController c,
    bool on,
  ) async {
    if (!on) {
      await c.disable();
      return;
    }
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    var available = false;
    try {
      available = await c.isAuthAvailable();
    } on Object {
      // Treated as unavailable.
    }
    if (!available) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.appLockUnavailable)));
      return;
    }
    if (!await c.enable(l10n.appLockReason)) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.appLockFailed)));
    }
  }

  Future<void> _pickTimeout(BuildContext context, AppLockController c) async {
    final l10n = context.l10n;
    final picked = await showChoiceDialog<AppLockTimeout>(
      context: context,
      title: l10n.appLockTimeout,
      selected: c.timeout,
      options: [
        for (final t in AppLockTimeout.values)
          ChoiceOption(value: t, title: appLockTimeoutLabel(l10n, t)),
      ],
    );
    if (picked != null) {
      await c.setTimeout(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = controller ?? AppLockController.instance;
    final l10n = context.l10n;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) => Column(
        children: [
          SettingsSwitchRow(
            key: const Key('appLockSwitch'),
            icon: Icons.lock_rounded,
            title: l10n.appLock,
            subtitle: l10n.appLockSubtitle,
            value: c.enabled,
            onChanged: (v) => _setLock(context, c, v),
          ),
          if (c.enabled)
            SettingsNavRow(
              key: const Key('appLockTimeoutTile'),
              icon: Icons.timer_outlined,
              title: l10n.appLockTimeout,
              subtitle: appLockTimeoutLabel(l10n, c.timeout),
              onTap: () => _pickTimeout(context, c),
            ),
          SettingsSwitchRow(
            key: const Key('hideInRecentsSwitch'),
            icon: Icons.visibility_off_rounded,
            title: l10n.hideInRecents,
            subtitle: l10n.hideInRecentsSubtitle,
            value: c.hideInRecents,
            onChanged: c.setHideInRecents,
          ),
        ],
      ),
    );
  }
}
