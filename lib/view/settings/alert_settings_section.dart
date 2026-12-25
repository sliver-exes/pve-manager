import 'dart:async';

import 'package:flutter/material.dart';
import 'package:pve_manager/core/alerts/hardware_alerts.dart';
import 'package:pve_manager/core/l10n/l10n_extensions.dart';
import 'package:pve_manager/data/repositories/app_settings_repository.dart';
import 'package:pve_manager/data/services/background_alerts.dart';
import 'package:pve_manager/ui/widgets/b_dialog.dart';
import 'package:pve_manager/ui/widgets/b_input.dart';
import 'package:pve_manager/ui/widgets/b_section.dart';
import 'package:pve_manager/view/settings/settings_rows.dart';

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
    final previous = current;
    final value = await showBDialog<int>(
      context: context,
      builder: (_) => _ThresholdDialog(title: title, initial: current),
    );
    if (value == null || value == current || !mounted) {
      return;
    }
    apply(value);
    await guardedSave(
      context,
      () => save(value),
      revert: () => apply(previous),
    );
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
    final previous = _backgroundEnabled;
    setState(() => _backgroundEnabled = value);
    await guardedSave(
      context,
      () => _repo.setBackgroundChecksEnabled(value),
      revert: () => setState(() => _backgroundEnabled = previous),
    );
    if (mounted && _backgroundEnabled == value) {
      await _reschedule();
    }
  }

  Future<void> _pickInterval() async {
    final l10n = context.l10n;
    final picked = await showChoiceDialog<int>(
      context: context,
      title: l10n.backgroundCheckInterval,
      selected: _intervalMinutes,
      options: [
        for (final m in AppSettingsRepository.backgroundIntervalOptions)
          ChoiceOption(value: m, title: l10n.minutesInterval(m)),
      ],
    );
    if (picked == null || picked == _intervalMinutes || !mounted) {
      return;
    }
    final previous = _intervalMinutes;
    setState(() => _intervalMinutes = picked);
    await guardedSave(
      context,
      () => _repo.setBackgroundIntervalMinutes(picked),
      revert: () => setState(() => _intervalMinutes = previous),
    );
    if (mounted && _intervalMinutes == picked) {
      await _reschedule();
    }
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BSectionHeader(l10n.alertsSection),
        SettingsNavRow(
          key: const Key('cpuWarnTile'),
          icon: Icons.memory_rounded,
          title: l10n.alertCpuWarn,
          subtitle: l10n.alertTempValue(_thresholds.cpuWarnC),
          trailing: const SizedBox.shrink(),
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
        SettingsNavRow(
          key: const Key('boardWarnTile'),
          icon: Icons.developer_board_rounded,
          title: l10n.alertBoardWarn,
          subtitle: l10n.alertTempValue(_thresholds.boardWarnC),
          trailing: const SizedBox.shrink(),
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
        SettingsSwitchRow(
          key: const Key('fanStallSwitch'),
          icon: Icons.mode_fan_off_rounded,
          title: l10n.alertFanStall,
          subtitle: l10n.alertFanStallSubtitle,
          value: _thresholds.fanStallEnabled,
          onChanged: (v) {
            final previous = _thresholds;
            setState(
              () => _thresholds = AlertThresholds(
                cpuWarnC: _thresholds.cpuWarnC,
                boardWarnC: _thresholds.boardWarnC,
                fanStallEnabled: v,
              ),
            );
            unawaited(
              guardedSave(
                context,
                () => _repo.setFanStallEnabled(v),
                revert: () => setState(() => _thresholds = previous),
              ),
            );
          },
        ),
        SettingsSwitchRow(
          key: const Key('backgroundChecksSwitch'),
          icon: Icons.notifications_active_rounded,
          title: l10n.backgroundChecks,
          subtitle: l10n.backgroundChecksSubtitle,
          value: _backgroundEnabled,
          onChanged: _setBackground,
        ),
        if (_backgroundEnabled)
          SettingsNavRow(
            icon: Icons.schedule_rounded,
            title: l10n.backgroundCheckInterval,
            subtitle: l10n.minutesInterval(_intervalMinutes),
            onTap: _pickInterval,
          ),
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
    return BDialog(
      title: Text(widget.title),
      content: BInput(
        controller: _controller,
        autofocus: true,
        keyboardType: TextInputType.number,
        label: l10n.alertThresholdDialogTitle,
        errorText: _error,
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
