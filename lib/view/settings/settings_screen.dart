import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:pve_manager/core/l10n/l10n_extensions.dart';
import 'package:pve_manager/core/settings/auto_refresh_settings.dart';
import 'package:pve_manager/data/repositories/app_settings_repository.dart';
import 'package:pve_manager/view/settings/alert_settings_section.dart';
import 'package:pve_manager/view/settings/appearance_settings_section.dart';
import 'package:pve_manager/view/settings/security_settings_section.dart';
import 'package:pve_manager/view/settings/terminal_settings_section.dart';
import 'package:pve_manager/core/ui/app_section.dart';
import 'package:pve_manager/core/ui/glass_chrome.dart';
import 'package:pve_manager/view/settings/cache_settings_section.dart';
import 'package:pve_manager/view/settings/diagnostics_settings_section.dart';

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
            padding: const EdgeInsets.all(16),
            children: [
              AppSection(
                child: ListTile(
                  leading: const Icon(Icons.sync_rounded),
                  title: Text(l10n.autoRefreshInterval),
                  subtitle: Text(
                    _refreshIntervalLabel(context, _autoRefreshInterval),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _showRefreshIntervalPicker(context),
                ),
              ),
              const SizedBox(height: 8),
              AppSection(
                child: SwitchListTile(
                  secondary: const Icon(Icons.thermostat_rounded),
                  title: Text(l10n.hardwareProbeSetting),
                  subtitle: Text(l10n.hardwareProbeSettingSubtitle),
                  value: _hardwareProbeEnabled,
                  onChanged: _setHardwareProbe,
                ),
              ),
              const SizedBox(height: 8),
              const AppearanceSettingsSection(),
              const SizedBox(height: 8),
              const TerminalSettingsSection(),
              const AlertSettingsSection(),
              const SizedBox(height: 16),
              const SecuritySettingsSection(),
              const SizedBox(height: 8),
              const CacheSettingsSection(),
              const SizedBox(height: 8),
              const DiagnosticsSettingsSection(),
              const SizedBox(height: 8),
              AppSection(
                child: ListTile(
                  leading: const Icon(Icons.description_outlined),
                  title: const Text('Open source licences'),
                  subtitle: const Text(
                    'Includes Termux terminal-emulator and terminal-view '
                    '(Apache-2.0)',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => showLicensePage(
                    context: context,
                    applicationName: 'PVE Manager',
                  ),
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
      appBar: GlassAppBar(title: Text(l10n.settings)),
      body: body,
    );
  }

  Future<void> _showRefreshIntervalPicker(BuildContext context) async {
    final selectedInterval = await showGlassSheet<Duration>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        final colorScheme = Theme.of(context).colorScheme;
        final l10n = context.l10n;

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                  child: Text(
                    l10n.selectAutoRefreshInterval,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                ...autoRefreshIntervalOptions.map((interval) {
                  final isSelected = interval == _autoRefreshInterval;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(
                          color: isSelected
                              ? colorScheme.primary
                              : colorScheme.outlineVariant,
                        ),
                      ),
                      tileColor: isSelected
                          ? colorScheme.primaryContainer.withValues(alpha: 0.45)
                          : colorScheme.surfaceContainerHighest.withValues(
                              alpha: 0.55,
                            ),
                      title: Text(_refreshIntervalLabel(context, interval)),
                      trailing: isSelected
                          ? Icon(
                              Icons.check_circle_rounded,
                              color: colorScheme.primary,
                            )
                          : null,
                      onTap: () => Navigator.of(context).pop(interval),
                    ),
                  );
                }),
              ],
            ),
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
