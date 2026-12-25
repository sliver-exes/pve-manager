import 'package:flutter/material.dart';

import 'package:pve_manager/core/l10n/l10n_extensions.dart';
import 'package:pve_manager/core/settings/app_preferences.dart';
import 'package:pve_manager/core/settings/terminal_font.dart';
import 'package:pve_manager/core/ui/glass_card.dart' show lightHaptic;
import 'package:pve_manager/core/ui/glass_tokens.dart' show AccentChoice;
import 'package:pve_manager/l10n/generated/app_localizations.dart';
import 'package:pve_manager/ui/b_theme_extensions.dart';
import 'package:pve_manager/ui/tokens.dart';
import 'package:pve_manager/ui/widgets/b_row.dart';
import 'package:pve_manager/view/settings/settings_rows.dart';

String accentLabel(AppLocalizations l10n, AccentChoice a) => switch (a) {
  AccentChoice.crimson => l10n.accentCrimson,
  AccentChoice.cyan => l10n.accentCyan,
  AccentChoice.purple => l10n.accentPurple,
  AccentChoice.green => l10n.accentGreen,
  AccentChoice.dynamic => l10n.accentDynamic,
};

class AppearanceSettingsSection extends StatefulWidget {
  const AppearanceSettingsSection({super.key});

  @override
  State<AppearanceSettingsSection> createState() =>
      _AppearanceSettingsSectionState();
}

class _AppearanceSettingsSectionState extends State<AppearanceSettingsSection> {
  /// The slider's own value while a drag is running. The app only sees it
  /// through [AppPreferences.previewDisplayScale]; the single write happens
  /// when the drag ends.
  double _dragValue = 1;
  bool _dragging = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final prefs = AppPreferences.instance;
    return ListenableBuilder(
      listenable: prefs,
      builder: (context, _) {
        final scale = _dragging ? _dragValue : prefs.displayScale;
        final percent = (scale * 100).round();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            BRow(
              leading: const Icon(Icons.palette_outlined),
              title: Text(l10n.accentSetting),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: AppSpace.sm),
                child: Wrap(
                  spacing: AppSpace.sm,
                  runSpacing: AppSpace.sm,
                  children: [
                    for (final a in AccentChoice.values)
                      _AccentChoiceChip(
                        key: Key('accent_${a.name}'),
                        color: a == AccentChoice.dynamic
                            ? Theme.of(context).colorScheme.tertiary
                            : a.color,
                        label: accentLabel(l10n, a),
                        selected: prefs.accent == a,
                        onTap: () {
                          lightHaptic();
                          prefs.setAccent(a);
                        },
                      ),
                  ],
                ),
              ),
            ),
            SettingsSwitchRow(
              key: const Key('reduceTransparencySwitch'),
              icon: Icons.blur_off_rounded,
              title: l10n.reduceTransparencySetting,
              subtitle: l10n.reduceTransparencySettingSubtitle,
              value: prefs.reduceTransparency,
              onChanged: prefs.setReduceTransparency,
            ),
            SettingsControlRow(
              icon: Icons.zoom_in_rounded,
              title: l10n.displaySizeSetting,
              hint: l10n.displaySizeSubtitle,
              trailing: Text(l10n.displaySizeValue('$percent')),
              control: Slider(
                key: const Key('displaySizeSlider'),
                min: displayScaleMin,
                max: displayScaleMax,
                divisions: 9,
                value: scale.clamp(displayScaleMin, displayScaleMax),
                label: l10n.displaySizeValue('$percent'),
                onChangeStart: (v) {
                  _dragging = true;
                  _dragValue = v;
                },
                onChanged: (v) {
                  if (!_dragging) {
                    // Keyboard and accessibility steps send onChanged without
                    // a drag, so there is no release to wait for.
                    prefs.commitDisplayScale(v);
                    return;
                  }
                  setState(() => _dragValue = v);
                  prefs.previewDisplayScale(v);
                },
                onChangeEnd: (v) {
                  setState(() {
                    _dragging = false;
                    _dragValue = v;
                  });
                  prefs.commitDisplayScale(v);
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

class _AccentChoiceChip extends StatelessWidget {
  const _AccentChoiceChip({
    super.key,
    required this.color,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final Color color;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final b = context.b;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.chip),
        splashFactory: NoSplash.splashFactory,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: kBMinHit),
          child: Center(
            widthFactor: 1,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: selected ? b.accentSoft : null,
                borderRadius: BorderRadius.circular(AppRadius.chip),
                border: Border.all(color: selected ? b.accent : b.line),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpace.md,
                  vertical: 6,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                      ),
                      child: const SizedBox(width: 10, height: 10),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(color: selected ? b.fg : b.fg2),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
