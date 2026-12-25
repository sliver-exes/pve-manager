import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:pve_manager/core/l10n/l10n_extensions.dart';
import 'package:pve_manager/core/settings/auto_refresh_settings.dart';
import 'package:pve_manager/data/repositories/app_settings_repository.dart';
import 'package:pve_manager/ui/b_theme_extensions.dart';
import 'package:pve_manager/ui/tokens.dart';
import 'package:pve_manager/ui/widgets/b_app_bar.dart';
import 'package:pve_manager/ui/widgets/b_row.dart';
import 'package:pve_manager/ui/widgets/b_section.dart';
import 'package:pve_manager/ui/widgets/b_sheet.dart';
import 'package:pve_manager/view/settings/alert_settings_section.dart';
import 'package:pve_manager/view/settings/appearance_settings_section.dart';
import 'package:pve_manager/view/settings/cache_settings_section.dart';
import 'package:pve_manager/view/settings/diagnostics_settings_section.dart';
import 'package:pve_manager/view/settings/security_settings_section.dart';
import 'package:pve_manager/view/settings/settings_rows.dart';
import 'package:pve_manager/view/settings/terminal_settings_section.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.autoRefreshIntervalListenable,
    required this.onAutoRefreshIntervalChanged,
    this.embedded = false,
  });

  final ValueListenable<Duration> autoRefreshIntervalListenable;
  final ValueChanged<Duration> onAutoRefreshIntervalChanged;
  final bool embedded;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late Duration _autoRefreshInterval;
  bool _hardwareProbeEnabled = true;

  @override
  void initState() {
    super.initState();
    _autoRefreshInterval = widget.autoRefreshIntervalListenable.value;
    widget.autoRefreshIntervalListenable.addListener(_syncAutoRefreshInterval);
    unawaited(_loadHardwareProbeSetting());
  }

  Future<void> _loadHardwareProbeSetting() async {
    try {
      final value = await AppSettingsRepository.instance
          .getHardwareProbeEnabled();
      if (mounted) {
        setState(() => _hardwareProbeEnabled = value);
      }
    } on Object {
      // Keep the default (on).
    }
  }

  Future<void> _setHardwareProbe(bool value) async {
    setState(() => _hardwareProbeEnabled = value);
    try {
      await AppSettingsRepository.instance.setHardwareProbeEnabled(value);
    } on Object {
      // The choice stays in memory for this session.
    }
  }

  @override
  void didUpdateWidget(SettingsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoRefreshIntervalListenable !=
        widget.autoRefreshIntervalListenable) {
      oldWidget.autoRefreshIntervalListenable.removeListener(
        _syncAutoRefreshInterval,
      );
      _autoRefreshInterval = widget.autoRefreshIntervalListenable.value;
      widget.autoRefreshIntervalListenable.addListener(
        _syncAutoRefreshInterval,
      );
    }
  }

  @override
  void dispose() {
    widget.autoRefreshIntervalListenable.removeListener(
      _syncAutoRefreshInterval,
    );
    super.dispose();
  }

  void _syncAutoRefreshInterval() {
    if (_autoRefreshInterval == widget.autoRefreshIntervalListenable.value) {
      return;
    }
    setState(() {
      _autoRefreshInterval = widget.autoRefreshIntervalListenable.value;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    final body = SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewPaddingOf(context).bottom + AppSpace.lg,
            ),
            children: [
              BSectionHeader(l10n.settingsGeneral),
              SettingsNavRow(
                icon: Icons.sync_rounded,
                title: l10n.autoRefreshInterval,
                subtitle: _refreshIntervalLabel(context, _autoRefreshInterval),
                onTap: () => _showRefreshIntervalPicker(context),
              ),
              SettingsSwitchRow(
                icon: Icons.thermostat_rounded,
                title: l10n.hardwareProbeSetting,
                subtitle: l10n.hardwareProbeSettingSubtitle,
                value: _hardwareProbeEnabled,
                onChanged: _setHardwareProbe,
              ),
              BSectionHeader(l10n.settingsAppearance),
              const AppearanceSettingsSection(),
              BSectionHeader(l10n.terminal),
              const TerminalSettingsSection(),
              const AlertSettingsSection(),
              BSectionHeader(l10n.settingsSecurity),
              const SecuritySettingsSection(),
              BSectionHeader(l10n.settingsData),
              const CacheSettingsSection(),
              const DiagnosticsSettingsSection(),
              BSectionHeader(l10n.settingsAbout),
              SettingsNavRow(
                icon: Icons.description_outlined,
                title: 'Open source licences',
                subtitle:
                    'Includes Termux terminal-emulator and terminal-view '
                    '(Apache-2.0)',
                onTap: () => showLicensePage(
                  context: context,
                  applicationName: 'PVE Manager',
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (widget.embedded) {
      return Material(
        type: MaterialType.transparency,
        child: Column(
          children: [
            SafeArea(
              bottom: false,
              child: SizedBox(
                height: kToolbarHeight,
                child: Row(
                  children: [
                    const SizedBox(width: 16),
                    Expanded(
                      child: Text(
                        l10n.settings,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    IconButton(
                      tooltip: l10n.close,
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                    const SizedBox(width: 8),
                  ],
                ),
              ),
            ),
            Expanded(child: body),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: BAppBar(title: Text(l10n.settings)),
      body: body,
    );
  }

  Future<void> _showRefreshIntervalPicker(BuildContext context) async {
    final selectedInterval = await showBSheet<Duration>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        final l10n = context.l10n;
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpace.lg,
                  0,
                  AppSpace.lg,
                  AppSpace.sm,
                ),
                child: Text(
                  l10n.selectAutoRefreshInterval,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              for (final interval in autoRefreshIntervalOptions)
                BRow(
                  selected: interval == _autoRefreshInterval,
                  title: Text(_refreshIntervalLabel(context, interval)),
                  trailing: interval == _autoRefreshInterval
                      ? Icon(
                          Icons.check_rounded,
                          color: context.b.accent,
                        )
                      : null,
                  onTap: () => Navigator.of(context).pop(interval),
                ),
            ],
          ),
        );
      },
    );

    if (selectedInterval == null || selectedInterval == _autoRefreshInterval) {
      return;
    }

    setState(() {
      _autoRefreshInterval = selectedInterval;
    });
    widget.onAutoRefreshIntervalChanged(selectedInterval);
  }

  String _refreshIntervalLabel(BuildContext context, Duration interval) {
    return context.l10n.secondsInterval(interval.inSeconds);
  }
}
