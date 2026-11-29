import 'dart:async';

import 'package:flutter/material.dart';

import 'package:pve_manager/core/security/app_lock_controller.dart';
import 'package:pve_manager/core/settings/app_preferences.dart';
import 'package:pve_manager/core/settings/auto_refresh_settings.dart';
import 'package:pve_manager/core/theme/platform_dynamic_color.dart';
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

  Future<void> _loadSettings() async {
    final autoRefreshInterval = await _settingsRepository
        .getAutoRefreshInterval();
    if (!mounted) {
      return;
    }
    _autoRefreshInterval.value = autoRefreshInterval;
  }

  Future<void> _setAutoRefreshInterval(Duration interval) async {
    if (_autoRefreshInterval.value == interval) {
      return;
    }
    _autoRefreshInterval.value = interval;
    await _settingsRepository.setAutoRefreshInterval(interval);
  }

  @override
  void dispose() {
    AppPreferences.instance.removeListener(_onPrefs);
    _autoRefreshInterval.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lightScheme =
        _lightDynamic ??
        ColorScheme.fromSeed(
          seedColor: const Color(0xff256f78),
          brightness: Brightness.light,
        );
    final darkScheme =
        _darkDynamic ??
        ColorScheme.fromSeed(
          seedColor: const Color(0xff256f78),
          brightness: Brightness.dark,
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
      theme: _buildTheme(lightScheme),
      darkTheme: _buildTheme(darkScheme),
      home: HomeScreen(
        autoRefreshIntervalListenable: _autoRefreshInterval,
        onAutoRefreshIntervalChanged: _setAutoRefreshInterval,
      ),
    );
  }

  ThemeData _buildTheme(ColorScheme colorScheme) {
    return ThemeData(
      colorScheme: colorScheme,
      useMaterial3: true,
      scaffoldBackgroundColor: colorScheme.surface,
      cardTheme: const CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(8)),
        ),
      ),
      inputDecorationTheme: const InputDecorationTheme(
        border: OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(8)),
        ),
      ),
    );
  }
}
