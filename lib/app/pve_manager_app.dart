import 'dart:async';

import 'package:flutter/material.dart';

import 'package:pve_manager/core/security/app_lock_controller.dart';
import 'package:pve_manager/core/settings/app_preferences.dart';
import 'package:pve_manager/core/settings/auto_refresh_settings.dart';
import 'package:pve_manager/core/theme/platform_dynamic_color.dart';
import 'package:pve_manager/core/ui/glass_tokens.dart';
import 'package:pve_manager/data/repositories/app_settings_repository.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';
import 'package:pve_manager/view/home/home_screen.dart';
import 'package:pve_manager/view/lock/app_lock_gate.dart';

class PveManagerApp extends StatefulWidget {
  const PveManagerApp({super.key});

  @override
  State<PveManagerApp> createState() => _PveManagerAppState();
}

class _PveManagerAppState extends State<PveManagerApp> {
  final AppSettingsRepository _settingsRepository =
      AppSettingsRepository.instance;

  final ValueNotifier<Duration> _autoRefreshInterval = ValueNotifier<Duration>(
    defaultAutoRefreshInterval,
  );
  ColorScheme? _lightDynamic;
  ColorScheme? _darkDynamic;

  @override
  void initState() {
    super.initState();
    _loadSettings();
    unawaited(AppPreferences.instance.load());
    AppPreferences.instance.addListener(_onPrefs);
    unawaited(_loadDynamicColors());
  }

  void _onPrefs() {
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _loadDynamicColors() async {
    final schemes = await loadPlatformColorSchemes();
    if (!mounted || schemes == null) {
      return;
    }
    setState(() {
      _lightDynamic = schemes.light;
      _darkDynamic = schemes.dark;
    });
  }

  // Set once the user picks an interval, so a slower initial load cannot
  // overwrite that choice.
  bool _settingsChanged = false;

  Future<void> _loadSettings() async {
    try {
      final autoRefreshInterval = await _settingsRepository
          .getAutoRefreshInterval();
      if (!mounted || _settingsChanged) {
        return;
      }
      _autoRefreshInterval.value = autoRefreshInterval;
    } on Object {
      // Keep the default interval when preferences cannot be read.
    }
  }

  Future<void> _setAutoRefreshInterval(Duration interval) async {
    if (_autoRefreshInterval.value == interval) {
      return;
    }
    final previous = _autoRefreshInterval.value;
    _settingsChanged = true;
    _autoRefreshInterval.value = interval;
    try {
      await _settingsRepository.setAutoRefreshInterval(interval);
    } on Object {
      // The save failed, so show what is actually stored.
      if (mounted && _autoRefreshInterval.value == interval) {
        _autoRefreshInterval.value = previous;
      }
    }
  }

  @override
  void dispose() {
    AppPreferences.instance.removeListener(_onPrefs);
    _autoRefreshInterval.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final prefs = AppPreferences.instance;
    ThemeData themeFor(Brightness brightness, ColorScheme? dynamicScheme) =>
        buildGlassTheme(
          brightness: brightness,
          accent: prefs.accent,
          reduceTransparency: prefs.reduceTransparency,
          dynamicScheme: dynamicScheme,
        );

    return MaterialApp(
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      debugShowCheckedModeBanner: false,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) {
        // "Display size": scales every Text. The terminal view opts out with
        // its own textScaler, so its font size is independent.
        final media = MediaQuery.of(context);
        return MediaQuery(
          data: media.copyWith(
            textScaler: TextScaler.linear(
              media.textScaler.scale(1) * AppPreferences.instance.displayScale,
            ),
          ),
          child: AppLockGate(
            controller: AppLockController.instance,
            child: child ?? const SizedBox.shrink(),
          ),
        );
      },
      theme: themeFor(Brightness.light, _lightDynamic),
      darkTheme: themeFor(Brightness.dark, _darkDynamic),
      home: HomeScreen(
        autoRefreshIntervalListenable: _autoRefreshInterval,
        onAutoRefreshIntervalChanged: _setAutoRefreshInterval,
      ),
    );
  }
}
