import 'package:flutter/material.dart';

import 'package:pve_manager/core/l10n/l10n_extensions.dart';
import 'package:pve_manager/core/settings/app_preferences.dart';
import 'package:pve_manager/core/settings/terminal_font.dart';

class AppearanceSettingsSection extends StatelessWidget {
  const AppearanceSettingsSection({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final prefs = AppPreferences.instance;
    final color = Theme.of(context).colorScheme.surfaceContainer;
    return ListenableBuilder(
      listenable: prefs,
      builder: (context, _) {
        final percent = (prefs.displayScale * 100).round();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Card(
              color: color,
              child: ListTile(
                leading: const Icon(Icons.zoom_in_rounded),
                title: Text(l10n.displaySizeSetting),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l10n.displaySizeSubtitle),
                    Slider(
                      key: const Key('displaySizeSlider'),
                      min: displayScaleMin,
                      max: displayScaleMax,
                      divisions: 9,
                      value: prefs.displayScale,
                      label: l10n.displaySizeValue('$percent'),
                      onChanged: prefs.setDisplayScale,
                    ),
                  ],
                ),
                trailing: Text(l10n.displaySizeValue('$percent')),
              ),
            ),
          ],
        );
      },
    );
  }
}
