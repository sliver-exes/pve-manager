import 'dart:async';

import 'package:flutter/material.dart';

import 'package:pve_manager/core/alerts/hardware_alerts.dart';
import 'package:pve_manager/core/l10n/l10n_extensions.dart';
import 'package:pve_manager/data/repositories/app_settings_repository.dart';
import 'package:pve_manager/data/services/background_alerts.dart';

const alertThresholdMin = 30;
const alertThresholdMax = 120;

/// Settings cards for the hardware alerts (thresholds, fan stall, background
/// checks).
class AlertSettingsSection extends StatefulWidget {
  const AlertSettingsSection({super.key});

  @override
  State<AlertSettingsSection> createState() => _AlertSettingsSectionState();
}

class _AlertSettingsSectionState extends State<AlertSettingsSection> {
  final _repo = AppSettingsRepository.instance;
  var _thresholds = const AlertThresholds();
  var _backgroundEnabled = false;
  var _intervalMinutes = 60;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final thresholds = await _repo.getAlertThresholds();
      final enabled = await _repo.getBackgroundChecksEnabled();
      final minutes = await _repo.getBackgroundIntervalMinutes();
      if (mounted) {
        setState(() {
          _thresholds = thresholds;
          _backgroundEnabled = enabled;
          _intervalMinutes = minutes;
        });
      }
    } on Object {
      // Keep the defaults.
    }
  }

  Future<void> _editThreshold({
    required String title,
    required int current,
    required Future<void> Function(int) save,
    required void Function(int) apply,
  }) async {
    final value = await showDialog<int>(
      context: context,
      builder: (_) => _ThresholdDialog(title: title, initial: current),
    );
    if (value == null || value == current) {
      return;
    }
    apply(value);
    await save(value);
  }

  Future<void> _setBackground(bool value) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    if (value && !await AlertNotifications.requestPermission()) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.notificationsDenied)));
      return;
    }
    if (!mounted) {
      return;
    }
    setState(() => _backgroundEnabled = value);
    await _repo.setBackgroundChecksEnabled(value);
    await _reschedule();
  }

  Future<void> _pickInterval() async {
    final l10n = context.l10n;
    final picked = await showDialog<int>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(l10n.backgroundCheckInterval),
        children: [
          for (final m in AppSettingsRepository.backgroundIntervalOptions)
            ListTile(
              title: Text(l10n.minutesInterval(m)),
              trailing: m == _intervalMinutes
                  ? const Icon(Icons.check_rounded)
                  : null,
              onTap: () => Navigator.of(context).pop(m),
            ),
        ],
      ),
    );
    if (picked == null || picked == _intervalMinutes) {
      return;
    }
    setState(() => _intervalMinutes = picked);
    await _repo.setBackgroundIntervalMinutes(picked);
    await _reschedule();
  }

  Future<void> _reschedule() async {
    try {
      await BackgroundAlertScheduler.apply(
        enabled: _backgroundEnabled,
        intervalMinutes: _intervalMinutes,
      );
    } on Object {
      // Scheduling is best effort; the next app start retries.
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final color = Theme.of(context).colorScheme.surfaceContainer;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
          child: Text(
            l10n.alertsSection,
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
        Card(
          color: color,
          child: ListTile(
            key: const Key('cpuWarnTile'),
            leading: const Icon(Icons.memory_rounded),
            title: Text(l10n.alertCpuWarn),
            subtitle: Text(l10n.alertTempValue(_thresholds.cpuWarnC)),
            onTap: () => _editThreshold(
              title: l10n.alertCpuWarn,
              current: _thresholds.cpuWarnC,
              save: _repo.setCpuWarnC,
              apply: (v) => setState(
                () => _thresholds = AlertThresholds(
                  cpuWarnC: v,
                  boardWarnC: _thresholds.boardWarnC,
                  fanStallEnabled: _thresholds.fanStallEnabled,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Card(
          color: color,
          child: ListTile(
            key: const Key('boardWarnTile'),
            leading: const Icon(Icons.developer_board_rounded),
            title: Text(l10n.alertBoardWarn),
            subtitle: Text(l10n.alertTempValue(_thresholds.boardWarnC)),
            onTap: () => _editThreshold(
              title: l10n.alertBoardWarn,
              current: _thresholds.boardWarnC,
              save: _repo.setBoardWarnC,
              apply: (v) => setState(
                () => _thresholds = AlertThresholds(
                  cpuWarnC: _thresholds.cpuWarnC,
                  boardWarnC: v,
                  fanStallEnabled: _thresholds.fanStallEnabled,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Card(
          color: color,
          child: SwitchListTile(
            key: const Key('fanStallSwitch'),
            secondary: const Icon(Icons.mode_fan_off_rounded),
            title: Text(l10n.alertFanStall),
            subtitle: Text(l10n.alertFanStallSubtitle),
            value: _thresholds.fanStallEnabled,
            onChanged: (v) {
              setState(
                () => _thresholds = AlertThresholds(
                  cpuWarnC: _thresholds.cpuWarnC,
                  boardWarnC: _thresholds.boardWarnC,
                  fanStallEnabled: v,
                ),
              );
              unawaited(_repo.setFanStallEnabled(v));
            },
          ),
        ),
        const SizedBox(height: 8),
        Card(
          color: color,
          child: SwitchListTile(
            key: const Key('backgroundChecksSwitch'),
            secondary: const Icon(Icons.notifications_active_rounded),
            title: Text(l10n.backgroundChecks),
            subtitle: Text(l10n.backgroundChecksSubtitle),
            value: _backgroundEnabled,
            onChanged: _setBackground,
          ),
        ),
        if (_backgroundEnabled) ...[
          const SizedBox(height: 8),
          Card(
            color: color,
            child: ListTile(
              leading: const Icon(Icons.schedule_rounded),
              title: Text(l10n.backgroundCheckInterval),
              subtitle: Text(l10n.minutesInterval(_intervalMinutes)),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: _pickInterval,
            ),
          ),
        ],
      ],
    );
  }
}

class _ThresholdDialog extends StatefulWidget {
  const _ThresholdDialog({required this.title, required this.initial});

  final String title;
  final int initial;

  @override
  State<_ThresholdDialog> createState() => _ThresholdDialogState();
}

class _ThresholdDialogState extends State<_ThresholdDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial.toString(),
  );
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final value = int.tryParse(_controller.text.trim());
    if (value == null ||
        value < alertThresholdMin ||
        value > alertThresholdMax) {
      setState(
        () => _error = context.l10n.alertThresholdRange(
          alertThresholdMin,
          alertThresholdMax,
        ),
      );
      return;
    }
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(
          labelText: l10n.alertThresholdDialogTitle,
          errorText: _error,
        ),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(onPressed: _submit, child: Text(l10n.confirm)),
      ],
    );
  }
}
