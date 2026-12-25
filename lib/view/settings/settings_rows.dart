import 'package:flutter/material.dart';

import 'package:pve_manager/ui/b_theme_extensions.dart';
import 'package:pve_manager/ui/tokens.dart';
import 'package:pve_manager/ui/widgets/b_dialog.dart';
import 'package:pve_manager/ui/widgets/b_row.dart';

/// A flat settings row with a switch on the right. The whole row toggles; the
/// [key] sits on the row, so a tap on it flips the value.
class SettingsSwitchRow extends StatelessWidget {
  const SettingsSwitchRow({
    super.key,
    required this.icon,
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final b = context.b;
    final toggle = onChanged;
    return MergeSemantics(
      child: Semantics(
        container: true,
        toggled: value,
        enabled: toggle != null,
        child: BRow(
          leading: Icon(icon),
          title: Text(title),
          subtitle: subtitle == null ? null : Text(subtitle!),
          trailing: ExcludeSemantics(
            child: IgnorePointer(
              child: Switch(
                value: value,
                onChanged: toggle,
                activeThumbColor: b.onAccent,
                activeTrackColor: b.accent,
              ),
            ),
          ),
          onTap: toggle == null ? null : () => toggle(!value),
        ),
      ),
    );
  }
}

/// A flat row that opens something: icon, title, value line, chevron.
class SettingsNavRow extends StatelessWidget {
  const SettingsNavRow({
    super.key,
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.trailing,
    this.mono = false,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback onTap;
  final bool mono;

  @override
  Widget build(BuildContext context) {
    return BRow(
      leading: Icon(icon),
      title: Text(title),
      subtitle: subtitle == null
          ? null
          : Text(
              subtitle!,
              style: mono ? const TextStyle(fontFamily: kMonoFamily) : null,
            ),
      trailing: trailing ?? const Icon(Icons.chevron_right_rounded),
      onTap: onTap,
    );
  }
}

/// A flat row that carries its own control (slider, segmented buttons) under
/// the title.
class SettingsControlRow extends StatelessWidget {
  const SettingsControlRow({
    super.key,
    required this.icon,
    required this.title,
    required this.hint,
    required this.control,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final String hint;
  final Widget control;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return BRow(
      leading: Icon(icon),
      title: Text(title),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [Text(hint), control],
      ),
      trailing: trailing,
    );
  }
}

/// One choice in [showChoiceDialog].
class ChoiceOption<T> {
  const ChoiceOption({
    required this.value,
    required this.title,
    this.subtitle,
    this.key,
  });

  final T value;
  final String title;
  final Widget? subtitle;
  final Key? key;
}

/// A B dialog listing [options] as hairline rows; the current one shows a
/// check. Pops with the chosen value.
Future<T?> showChoiceDialog<T>({
  required BuildContext context,
  required String title,
  required List<ChoiceOption<T>> options,
  required T? selected,
}) {
  return showBDialog<T>(
    context: context,
    builder: (dialogContext) => BDialog(
      title: Text(title),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final o in options)
              BRow(
                key: o.key,
                title: Text(o.title),
                subtitle: o.subtitle,
                selected: o.value == selected,
                trailing: o.value == selected
                    ? const Icon(Icons.check_rounded)
                    : null,
                onTap: () => Navigator.of(dialogContext).pop(o.value),
              ),
          ],
        ),
      ),
    ),
  );
}
