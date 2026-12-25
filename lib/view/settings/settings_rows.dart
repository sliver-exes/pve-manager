import 'package:flutter/material.dart';

import 'package:pve_manager/core/l10n/l10n_extensions.dart';
import 'package:pve_manager/ui/b_theme_extensions.dart';
import 'package:pve_manager/ui/tokens.dart';
import 'package:pve_manager/ui/widgets/b_dialog.dart';
import 'package:pve_manager/ui/widgets/b_row.dart';
import 'package:pve_manager/ui/widgets/b_sheet.dart';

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

/// Runs a settings write; on failure calls [revert] and shows a snackbar with
/// the localized error, so the UI never shows a value that was not saved.
Future<void> guardedSave(
  BuildContext context,
  Future<void> Function() write, {
  VoidCallback? revert,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final l10n = context.l10n;
  try {
    await write();
  } on Object catch (error) {
    if (context.mounted) {
      revert?.call();
    }
    messenger.showSnackBar(
      SnackBar(content: Text(localizedError(l10n, error))),
    );
  }
}

/// A [SegmentedButton] that shrinks to the row width instead of overflowing
/// at large text scales.
class FittedSegments extends StatelessWidget {
  const FittedSegments({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: child,
    );
  }
}

/// Above this text scale a [FittedBox] would shrink the segments under the
/// 48 dp touch target, so [SettingsSegments] switches to a picker row.
const double segmentsMaxTextScale = 1.3;

/// A choice of a few short options. At text scale 1.3 or below it is a
/// [SegmentedButton] (shrunk to fit by [FittedSegments]); above that it is a
/// [BRow] showing the current value that opens a [showBSheet] picker with one
/// 48 dp row per option.
class SettingsSegments<T> extends StatelessWidget {
  const SettingsSegments({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
    required this.pickerTitle,
  });

  /// Value and label, in display order.
  final List<(T, String)> options;
  final T selected;
  final ValueChanged<T> onChanged;
  final String pickerTitle;

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(1);
    if (scale <= segmentsMaxTextScale) {
      return FittedSegments(
        child: SegmentedButton<T>(
          showSelectedIcon: false,
          segments: [
            for (final (value, label) in options)
              ButtonSegment(value: value, label: Text(label)),
          ],
          selected: {selected},
          onSelectionChanged: (v) => onChanged(v.first),
        ),
      );
    }
    final current = [
      for (final (value, label) in options)
        if (value == selected) label,
    ].firstOrNull;
    return BRow(
      key: const Key('segmentsPickerRow'),
      divider: false,
      title: Text(current ?? ''),
      trailing: const Icon(Icons.unfold_more_rounded),
      onTap: () async {
        final picked = await showBSheet<T>(
          context: context,
          showDragHandle: true,
          builder: (sheetContext) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.all(AppSpace.lg),
                  child: Text(
                    pickerTitle,
                    style: Theme.of(sheetContext).textTheme.titleMedium,
                  ),
                ),
                for (final (value, label) in options)
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: BRow(
                      key: Key('segmentsOption_$label'),
                      title: Text(label),
                      selected: value == selected,
                      trailing: value == selected
                          ? const Icon(Icons.check_rounded)
                          : null,
                      onTap: () => Navigator.of(sheetContext).pop(value),
                    ),
                  ),
              ],
            ),
          ),
        );
        if (picked != null && picked != selected) {
          onChanged(picked);
        }
      },
    );
  }
}
