import 'dart:async';

import 'package:flutter/material.dart';

import 'package:pve_manager/core/security/app_lock_controller.dart';
import 'package:pve_manager/core/settings/app_preferences.dart';
import 'package:pve_manager/core/settings/auto_refresh_settings.dart';
import 'package:pve_manager/core/theme/accent_choice.dart';
import 'package:pve_manager/core/theme/platform_dynamic_color.dart';
import 'package:pve_manager/data/repositories/app_settings_repository.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';
import 'package:pve_manager/ui/theme.dart';
import 'package:pve_manager/view/home/home_screen.dart';
import 'package:pve_manager/view/lock/app_lock_gate.dart';

class PveManagerApp extends StatefulWidget {
  const PveManagerApp({super.key});

  @override
  State<PveManagerApp> createState() => _PveManagerAppState();
}

class _PveManagerAppState extends State<PveManagerApp>
    with WidgetsBindingObserver {
  final AppSettingsRepository _settingsRepository =
      AppSettingsRepository.instance;

  final ValueNotifier<Duration> _autoRefreshInterval = ValueNotifier<Duration>(
    defaultAutoRefreshInterval,
  );
  ColorScheme? _lightDynamic;
  ColorScheme? _darkDynamic;

  // The only preferences that change the ThemeData. Anything else (display
  // size, a saved value that did not change) must not rebuild the app root.
  AccentChoice _accent = AppPreferences.instance.accent;

  @override
  void initState() {
    super.initState();
    // Registered here, before MaterialApp's own observer (a parent's
    // initState runs first), so this one sees the system back first.
    WidgetsBinding.instance.addObserver(this);
    _loadSettings();
    AppPreferences.instance.addListener(_onPrefs);
    unawaited(_loadDynamicColors());
  }

  void _onPrefs() {
    final prefs = AppPreferences.instance;
    if (!mounted || prefs.accent == _accent) {
      return;
    }
    setState(() {
      _accent = prefs.accent;
    });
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

  /// Back while the lock screen is up is consumed here. The lock gate lives
  /// above the Navigator, so without this the back press would pop a route
  /// hidden underneath it.
  @override
  Future<bool> didPopRoute() async => AppLockGate.isLocked;

  final _navigatorKey = GlobalKey<NavigatorState>();

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AppPreferences.instance.removeListener(_onPrefs);
    _autoRefreshInterval.dispose();
    super.dispose();
  }

  // Both themes come from BThemeCache: the same arguments give the identical
  // ThemeData, so a rebuild here never rebuilds the theme.
  ThemeData _themeFor(Brightness brightness, ColorScheme? dynamicScheme) {
    final scheme = _accent == AccentChoice.dynamic ? dynamicScheme : null;
    return BThemeCache.instance.putIfAbsent(
      (brightness, _accent, scheme),
      () => buildBTheme(
        brightness: brightness,
        accent: _accent.color,
        dynamicScheme: scheme,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigatorKey,
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      debugShowCheckedModeBanner: false,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => _DisplayScale(
        child: AppLockGate(
          navigatorKey: _navigatorKey,
          controller: AppLockController.instance,
          child: child ?? const SizedBox.shrink(),
        ),
      ),
      theme: _themeFor(Brightness.light, _lightDynamic),
      darkTheme: _themeFor(Brightness.dark, _darkDynamic),
      home: HomeScreen(
        autoRefreshIntervalListenable: _autoRefreshInterval,
        onAutoRefreshIntervalChanged: _setAutoRefreshInterval,
      ),
    );
  }
}

/// "Display size": scales every Text by the live display scale. It is the
/// only widget that listens to the scale, so dragging the slider rebuilds this
/// subtree's MediaQuery and nothing above it. The terminal view opts out with
/// its own textScaler, so its font size is independent.
class _DisplayScale extends StatelessWidget {
  const _DisplayScale({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final system = MediaQuery.textScalerOf(context);
    return ValueListenableBuilder<double>(
      valueListenable: AppPreferences.instance.displayScaleListenable,
      child: child,
      // copyWith needs the whole MediaQuery; this leaf is the one place that
      // reads it (R-10 exception). `child` is passed through unrebuilt.
      builder: (context, scale, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(system.scale(1) * scale),
        ),
        child: child!,
      ),
    );
  }
}
