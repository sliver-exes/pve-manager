import 'dart:async';

import 'package:flutter/material.dart';
import 'package:pve_manager/core/l10n/l10n_extensions.dart';
import 'package:pve_manager/core/settings/terminal_font.dart';
import 'package:pve_manager/core/terminal/extra_keys_mode.dart';
import 'package:pve_manager/core/ui/app_section.dart';
import 'package:pve_manager/core/ui/glass_chrome.dart';
import 'package:pve_manager/data/repositories/app_settings_repository.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';
import 'package:pve_manager/view/terminal_visuals.dart';

String terminalThemeLabel(AppLocalizations l10n, TerminalThemeChoice c) =>
    switch (c) {
      TerminalThemeChoice.terminalBlack => l10n.terminalThemeBlack,
      TerminalThemeChoice.ubuntu => l10n.terminalThemeUbuntu,
      TerminalThemeChoice.dark => l10n.terminalThemeDark,
      TerminalThemeChoice.app => l10n.terminalThemeApp,
    };

/// Small "user@host:~$" sample drawn with the chosen palette.
class TerminalThemePreview extends StatelessWidget {
  const TerminalThemePreview({super.key, required this.choice});

  final TerminalThemeChoice choice;

  @override
  Widget build(BuildContext context) {
    final theme = buildTerminalThemeFor(choice, Theme.of(context).colorScheme);
    final base = TextStyle(
      fontFamily: 'monospace',
      fontSize: 11,
      color: theme.foreground,
    );
    return Container(
      key: Key('terminalPreview_${choice.name}'),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: theme.background,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Text.rich(
        TextSpan(
          style: base,
          children: [
            TextSpan(
              text: 'user@host',
              style: TextStyle(
                color: theme.brightGreen,
                fontWeight: FontWeight.bold,
              ),
            ),
            const TextSpan(text: ':'),
            TextSpan(
              text: '~',
              style: TextStyle(
                color: theme.brightBlue,
                fontWeight: FontWeight.bold,
              ),
            ),
            const TextSpan(text: r'$ '),
          ],
        ),
      ),
    );
  }
}

class TerminalSettingsSection extends StatefulWidget {
  const TerminalSettingsSection({super.key});

  @override
  State<TerminalSettingsSection> createState() =>
      _TerminalSettingsSectionState();
}

class _TerminalSettingsSectionState extends State<TerminalSettingsSection> {
  final _repo = AppSettingsRepository.instance;
  var _choice = TerminalThemeChoice.terminalBlack;
  var _prompt = true;
  var _brightBold = true;
  var _bellVibrate = false;
  var _extraKeys = ExtraKeysBarMode.always;
  var _font = TerminalFont.defaultFont;
  var _fontSize = terminalFontSizeDefault;
  var _scrollback = terminalScrollbackDefault;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final choice = await _repo.getTerminalTheme();
      final prompt = await _repo.getUbuntuPrompt();
      final brightBold = await _repo.getBrightBold();
      final bellVibrate = await _repo.getBellVibrate();
      final extraKeys = await _repo.getExtraKeysBarMode();
      final font = await _repo.getTerminalFont();
      final fontSize = await _repo.getTerminalFontSize();
      final scrollback = await _repo.getTerminalScrollback();
      if (mounted) {
        setState(() {
          _choice = choice;
          _prompt = prompt;
          _brightBold = brightBold;
          _bellVibrate = bellVibrate;
          _extraKeys = extraKeys;
          _font = font;
          _fontSize = fontSize;
          _scrollback = scrollback;
        });
      }
    } on Object {
      // Keep the defaults.
    }
  }

  Future<void> _pick() async {
    final l10n = context.l10n;
    final picked = await showGlassDialog<TerminalThemeChoice>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(l10n.terminalThemeSetting),
        children: [
          for (final c in TerminalThemeChoice.values)
            ListTile(
              title: Text(terminalThemeLabel(l10n, c)),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: TerminalThemePreview(choice: c),
                ),
              ),
              trailing: c == _choice ? const Icon(Icons.check_rounded) : null,
              onTap: () => Navigator.of(context).pop(c),
            ),
        ],
      ),
    );
    if (picked == null || picked == _choice) {
      return;
    }
    setState(() => _choice = picked);
    await _repo.setTerminalTheme(picked);
  }

  String _fontLabel(TerminalFont f) => switch (f) {
    TerminalFont.ubuntuMono => 'Ubuntu Mono',
    TerminalFont.jetBrainsMono => 'JetBrains Mono',
    TerminalFont.firaCode => 'Fira Code',
    TerminalFont.sourceCodePro => 'Source Code Pro',
    TerminalFont.system => context.l10n.terminalFontSystem,
  };

  Future<void> _pickFont() async {
    final l10n = context.l10n;
    final picked = await showGlassDialog<TerminalFont>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(l10n.terminalFontSetting),
        children: [
          for (final f in TerminalFont.values)
            ListTile(
              key: Key('terminalFont_${f.name}'),
              title: Text(_fontLabel(f)),
              subtitle: Text(
                l10n.terminalFontPreview,
                style: TextStyle(fontFamily: f.family, fontSize: 13),
              ),
              trailing: f == _font ? const Icon(Icons.check_rounded) : null,
              onTap: () => Navigator.of(context).pop(f),
            ),
        ],
      ),
    );
    if (picked == null || picked == _font) {
      return;
    }
    setState(() => _font = picked);
    await _repo.setTerminalFont(picked);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppSection(
          child: ListTile(
            key: const Key('terminalThemeTile'),
            leading: const Icon(Icons.terminal_rounded),
            title: Text(l10n.terminalThemeSetting),
            subtitle: Text(terminalThemeLabel(l10n, _choice)),
            trailing: TerminalThemePreview(choice: _choice),
            onTap: _pick,
          ),
        ),
        const SizedBox(height: 8),
        AppSection(
          child: ListTile(
            key: const Key('terminalFontTile'),
            leading: const Icon(Icons.font_download_outlined),
            title: Text(l10n.terminalFontSetting),
            subtitle: Text(_fontLabel(_font)),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: _pickFont,
          ),
        ),
        const SizedBox(height: 8),
        AppSection(
          child: ListTile(
            leading: const Icon(Icons.format_size_rounded),
            title: Text(l10n.terminalFontSizeSetting),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.terminalFontSizeSubtitle),
                Slider(
                  key: const Key('terminalFontSizeSlider'),
                  min: terminalFontSizeMin,
                  max: terminalFontSizeMax,
                  divisions: (terminalFontSizeMax - terminalFontSizeMin)
                      .round(),
                  value: _fontSize,
                  label: l10n.terminalFontSizeValue(
                    _fontSize.round().toString(),
                  ),
                  onChanged: (v) => setState(() => _fontSize = v),
                  onChangeEnd: (v) => unawaited(_repo.setTerminalFontSize(v)),
                ),
              ],
            ),
            trailing: Text(
              l10n.terminalFontSizeValue(_fontSize.round().toString()),
            ),
          ),
        ),
        const SizedBox(height: 8),
        AppSection(
          child: ListTile(
            leading: const Icon(Icons.history_rounded),
            title: Text(l10n.terminalScrollbackSetting),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.terminalScrollbackSubtitle),
                const SizedBox(height: 8),
                SegmentedButton<int>(
                  key: const Key('terminalScrollbackButtons'),
                  showSelectedIcon: false,
                  segments: [
                    for (final n in terminalScrollbackOptions)
                      ButtonSegment(value: n, label: Text('$n')),
                  ],
                  selected: {_scrollback},
                  onSelectionChanged: (v) {
                    setState(() => _scrollback = v.first);
                    unawaited(_repo.setTerminalScrollback(v.first));
                  },
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        AppSection(
          child: SwitchListTile(
            key: const Key('ubuntuPromptSwitch'),
            secondary: const Icon(Icons.format_color_text_rounded),
            title: Text(l10n.ubuntuPromptSetting),
            subtitle: Text(l10n.ubuntuPromptSettingSubtitle),
            value: _prompt,
            onChanged: (v) {
              setState(() => _prompt = v);
              unawaited(_repo.setUbuntuPrompt(v));
            },
          ),
        ),
        const SizedBox(height: 8),
        AppSection(
          child: SwitchListTile(
            key: const Key('brightBoldSwitch'),
            secondary: const Icon(Icons.format_bold_rounded),
            title: Text(l10n.brightBoldSetting),
            subtitle: Text(l10n.brightBoldSettingSubtitle),
            value: _brightBold,
            onChanged: (v) {
              setState(() => _brightBold = v);
              unawaited(_repo.setBrightBold(v));
            },
          ),
        ),
        const SizedBox(height: 8),
        AppSection(
          child: SwitchListTile(
            key: const Key('bellVibrateSwitch'),
            secondary: const Icon(Icons.vibration_rounded),
            title: Text(l10n.bellVibrateSetting),
            subtitle: Text(l10n.bellVibrateSettingSubtitle),
            value: _bellVibrate,
            onChanged: (v) {
              setState(() => _bellVibrate = v);
              unawaited(_repo.setBellVibrate(v));
            },
          ),
        ),
        const SizedBox(height: 8),
        AppSection(
          child: ListTile(
            leading: const Icon(Icons.keyboard_alt_outlined),
            title: Text(l10n.extraKeysBarSetting),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.extraKeysBarSubtitle),
                const SizedBox(height: 8),
                SegmentedButton<ExtraKeysBarMode>(
                  key: const Key('extraKeysBarButtons'),
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(
                      value: ExtraKeysBarMode.auto,
                      label: Text(l10n.extraKeysBarAuto),
                    ),
                    ButtonSegment(
                      value: ExtraKeysBarMode.always,
                      label: Text(l10n.extraKeysBarAlways),
                    ),
                    ButtonSegment(
                      value: ExtraKeysBarMode.never,
                      label: Text(l10n.extraKeysBarNever),
                    ),
                  ],
                  selected: {_extraKeys},
                  onSelectionChanged: (v) {
                    setState(() => _extraKeys = v.first);
                    unawaited(_repo.setExtraKeysBarMode(v.first));
                  },
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
