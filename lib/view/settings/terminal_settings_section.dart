import 'dart:async';

import 'package:flutter/material.dart';
import 'package:pve_manager/core/l10n/l10n_extensions.dart';
import 'package:pve_manager/core/settings/terminal_font.dart';
import 'package:pve_manager/core/terminal/extra_keys_mode.dart';
import 'package:pve_manager/data/repositories/app_settings_repository.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';
import 'package:pve_manager/ui/b_theme_extensions.dart';
import 'package:pve_manager/ui/tokens.dart';
import 'package:pve_manager/view/settings/settings_rows.dart';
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
      fontFamily: kMonoFamily,
      fontSize: 11,
      color: theme.foreground,
    );
    return Container(
      key: Key('terminalPreview_${choice.name}'),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: theme.background,
        borderRadius: BorderRadius.circular(AppRadius.key),
        border: Border.all(color: context.b.line),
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
  final _fontSize = ValueNotifier<double>(terminalFontSizeDefault);
  var _scrollback = terminalScrollbackDefault;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _fontSize.dispose();
    super.dispose();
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
          _fontSize.value = fontSize;
          _scrollback = scrollback;
        });
      }
    } on Object {
      // Keep the defaults.
    }
  }

  Future<void> _pick() async {
    final l10n = context.l10n;
    final picked = await showChoiceDialog<TerminalThemeChoice>(
      context: context,
      title: l10n.terminalThemeSetting,
      selected: _choice,
      options: [
        for (final c in TerminalThemeChoice.values)
          ChoiceOption(
            value: c,
            title: terminalThemeLabel(l10n, c),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Align(
                alignment: Alignment.centerLeft,
                child: TerminalThemePreview(choice: c),
              ),
            ),
          ),
      ],
    );
    if (picked == null || picked == _choice || !mounted) {
      return;
    }
    final previous = _choice;
    setState(() => _choice = picked);
    await guardedSave(
      context,
      () => _repo.setTerminalTheme(picked),
      revert: () => setState(() => _choice = previous),
    );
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
    final picked = await showChoiceDialog<TerminalFont>(
      context: context,
      title: l10n.terminalFontSetting,
      selected: _font,
      options: [
        for (final f in TerminalFont.values)
          ChoiceOption(
            key: Key('terminalFont_${f.name}'),
            value: f,
            title: _fontLabel(f),
            subtitle: Text(
              l10n.terminalFontPreview,
              style: TextStyle(fontFamily: f.family, fontSize: 13),
            ),
          ),
      ],
    );
    if (picked == null || picked == _font || !mounted) {
      return;
    }
    final previous = _font;
    setState(() => _font = picked);
    await guardedSave(
      context,
      () => _repo.setTerminalFont(picked),
      revert: () => setState(() => _font = previous),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsNavRow(
          key: const Key('terminalThemeTile'),
          icon: Icons.terminal_rounded,
          title: l10n.terminalThemeSetting,
          subtitle: terminalThemeLabel(l10n, _choice),
          // The sample is dropped at large text scales: the subtitle already
          // names the theme and the sample would squeeze the title.
          trailing: MediaQuery.textScalerOf(context).scale(1) > 1.3
              ? const SizedBox.shrink()
              : TerminalThemePreview(choice: _choice),
          onTap: _pick,
        ),
        SettingsNavRow(
          key: const Key('terminalFontTile'),
          icon: Icons.font_download_outlined,
          title: l10n.terminalFontSetting,
          subtitle: _fontLabel(_font),
          onTap: _pickFont,
        ),
        ValueListenableBuilder<double>(
          valueListenable: _fontSize,
          builder: (context, size, _) => SettingsControlRow(
            icon: Icons.format_size_rounded,
            title: l10n.terminalFontSizeSetting,
            hint: l10n.terminalFontSizeSubtitle,
            trailing: Text(
              l10n.terminalFontSizeValue(size.round().toString()),
            ),
            control: Slider(
              key: const Key('terminalFontSizeSlider'),
              min: terminalFontSizeMin,
              max: terminalFontSizeMax,
              divisions: (terminalFontSizeMax - terminalFontSizeMin).round(),
              value: size,
              label: l10n.terminalFontSizeValue(size.round().toString()),
              onChanged: (v) => _fontSize.value = v,
              onChangeEnd: (v) => unawaited(
                guardedSave(context, () => _repo.setTerminalFontSize(v)),
              ),
            ),
          ),
        ),
        SettingsControlRow(
          icon: Icons.history_rounded,
          title: l10n.terminalScrollbackSetting,
          hint: l10n.terminalScrollbackSubtitle,
          control: Padding(
            padding: const EdgeInsets.only(top: AppSpace.sm),
            child: FittedSegments(
              child: SegmentedButton<int>(
                key: const Key('terminalScrollbackButtons'),
                showSelectedIcon: false,
                segments: [
                  for (final n in terminalScrollbackOptions)
                    ButtonSegment(value: n, label: Text('$n')),
                ],
                selected: {_scrollback},
                onSelectionChanged: (v) {
                  final previous = _scrollback;
                  setState(() => _scrollback = v.first);
                  unawaited(
                    guardedSave(
                      context,
                      () => _repo.setTerminalScrollback(v.first),
                      revert: () => setState(() => _scrollback = previous),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
        SettingsSwitchRow(
          key: const Key('ubuntuPromptSwitch'),
          icon: Icons.format_color_text_rounded,
          title: l10n.ubuntuPromptSetting,
          subtitle: l10n.ubuntuPromptSettingSubtitle,
          value: _prompt,
          onChanged: (v) {
            final previous = _prompt;
            setState(() => _prompt = v);
            unawaited(
              guardedSave(
                context,
                () => _repo.setUbuntuPrompt(v),
                revert: () => setState(() => _prompt = previous),
              ),
            );
          },
        ),
        SettingsSwitchRow(
          key: const Key('brightBoldSwitch'),
          icon: Icons.format_bold_rounded,
          title: l10n.brightBoldSetting,
          subtitle: l10n.brightBoldSettingSubtitle,
          value: _brightBold,
          onChanged: (v) {
            final previous = _brightBold;
            setState(() => _brightBold = v);
            unawaited(
              guardedSave(
                context,
                () => _repo.setBrightBold(v),
                revert: () => setState(() => _brightBold = previous),
              ),
            );
          },
        ),
        SettingsSwitchRow(
          key: const Key('bellVibrateSwitch'),
          icon: Icons.vibration_rounded,
          title: l10n.bellVibrateSetting,
          subtitle: l10n.bellVibrateSettingSubtitle,
          value: _bellVibrate,
          onChanged: (v) {
            final previous = _bellVibrate;
            setState(() => _bellVibrate = v);
            unawaited(
              guardedSave(
                context,
                () => _repo.setBellVibrate(v),
                revert: () => setState(() => _bellVibrate = previous),
              ),
            );
          },
        ),
        SettingsControlRow(
          icon: Icons.keyboard_alt_outlined,
          title: l10n.extraKeysBarSetting,
          hint: l10n.extraKeysBarSubtitle,
          control: Padding(
            padding: const EdgeInsets.only(top: AppSpace.sm),
            child: FittedSegments(
              child: SegmentedButton<ExtraKeysBarMode>(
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
                  final previous = _extraKeys;
                  setState(() => _extraKeys = v.first);
                  unawaited(
                    guardedSave(
                      context,
                      () => _repo.setExtraKeysBarMode(v.first),
                      revert: () => setState(() => _extraKeys = previous),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}
