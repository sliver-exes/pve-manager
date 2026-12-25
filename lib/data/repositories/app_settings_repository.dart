import 'package:pve_manager/core/alerts/hardware_alerts.dart';
import 'package:pve_manager/core/security/app_lock_policy.dart';
import 'package:pve_manager/core/settings/auto_refresh_settings.dart';
import 'package:pve_manager/core/settings/terminal_font.dart';
import 'package:pve_manager/core/terminal/extra_keys_mode.dart';
import 'package:pve_manager/core/ui/glass_tokens.dart' show AccentChoice;
import 'package:pve_manager/data/models/dashboard_prefs.dart';
import 'package:pve_manager/view/terminal_visuals.dart'
    show TerminalThemeChoice;
import 'package:shared_preferences/shared_preferences.dart';

class AppSettingsRepository {
  AppSettingsRepository._();

  static final AppSettingsRepository instance = AppSettingsRepository._();

  static const _autoRefreshSecondsKey = 'auto_refresh_seconds';

  /// The plugin hands back its own cached instance after the first call, so
  /// this is a map lookup, not disk. Not memoised here: tests swap the mock
  /// store between cases.
  Future<SharedPreferences> _prefs() => SharedPreferences.getInstance();

  Future<Duration> getAutoRefreshInterval() async {
    final preferences = await _prefs();
    final seconds = preferences.getInt(_autoRefreshSecondsKey);
    if (seconds == null) {
      return defaultAutoRefreshInterval;
    }

    final interval = Duration(seconds: seconds);
    if (!autoRefreshIntervalOptions.contains(interval)) {
      return defaultAutoRefreshInterval;
    }

    return interval;
  }

  Future<void> setAutoRefreshInterval(Duration interval) async {
    final preferences = await _prefs();
    if (!autoRefreshIntervalOptions.contains(interval)) {
      throw ArgumentError.value(interval, 'interval', 'Unsupported interval');
    }
    final saved = await preferences.setInt(
      _autoRefreshSecondsKey,
      interval.inSeconds,
    );
    if (!saved) {
      await preferences.reload();
      throw StateError('Could not save the auto-refresh interval.');
    }
  }

  static String preferDisplayKey(String serverId, int vmid) =>
      'prefer_display:$serverId:$vmid';

  /// Dashboard state per server; [serverKey] is origin + user.
  Future<DashboardPrefs> getDashboardPrefs(String serverKey) async {
    final p = await _prefs();
    return DashboardPrefs.decode(p.getString('dashboard_prefs|$serverKey'));
  }

  Future<void> setDashboardPrefs(String serverKey, DashboardPrefs prefs) async {
    final p = await _prefs();
    await p.setString('dashboard_prefs|$serverKey', prefs.encode());
  }

  /// Drops everything stored for a deleted server: its dashboard prefs and
  /// display preferences (keyed by [serverKey]) and alert state for
  /// [alertOrigin] (keys 'origin|node'). Pass a null [alertOrigin] when
  /// another saved server still uses the same origin.
  Future<void> forgetServer(String serverKey, {String? alertOrigin}) async {
    final p = await _prefs();
    await p.remove('dashboard_prefs|$serverKey');
    final displayPrefix = 'prefer_display:$serverKey:';
    for (final key in p.getKeys().where((k) => k.startsWith(displayPrefix)).toList()) {
      await p.remove(key);
    }
    if (alertOrigin == null) {
      return;
    }
    await p.reload();
    final prefix = '$alertOrigin|';
    for (final key in [_lastNotifiedKey, _mutedUntilKey]) {
      final map = decodeDedupeMap(p.getString(key));
      final before = map.length;
      map.removeWhere((k, _) => k.startsWith(prefix));
      if (map.length != before) {
        await p.setString(key, encodeDedupeMap(map));
      }
    }
  }

  Future<bool> getPreferDisplay(String serverId, int vmid) async {
    final preferences = await _prefs();
    return preferences.getBool(preferDisplayKey(serverId, vmid)) ?? false;
  }

  Future<void> setPreferDisplay(String serverId, int vmid, bool value) async {
    final preferences = await _prefs();
    await preferences.setBool(preferDisplayKey(serverId, vmid), value);
  }

  static const _hardwareProbeKey = 'hardware_probe_enabled';

  Future<bool> getHardwareProbeEnabled() async {
    final preferences = await _prefs();
    return preferences.getBool(_hardwareProbeKey) ?? true;
  }

  Future<void> setHardwareProbeEnabled(bool value) async {
    final preferences = await _prefs();
    await preferences.setBool(_hardwareProbeKey, value);
  }

  // Alerts.
  static const backgroundIntervalOptions = <int>[30, 60, 120];
  static const _cpuWarnKey = 'alert_cpu_warn_c';
  static const _boardWarnKey = 'alert_board_warn_c';
  static const _fanStallKey = 'alert_fan_stall';
  static const _bgEnabledKey = 'alert_background_enabled';
  static const _bgIntervalKey = 'alert_background_minutes';
  static const _lastNotifiedKey = 'alert_last_notified';
  static const _mutedUntilKey = 'alert_muted_until';

  Future<AlertThresholds> getAlertThresholds() async {
    final p = await _prefs();
    return AlertThresholds(
      cpuWarnC: p.getInt(_cpuWarnKey) ?? AlertThresholds.defaultCpuWarnC,
      boardWarnC: p.getInt(_boardWarnKey) ?? AlertThresholds.defaultBoardWarnC,
      fanStallEnabled: p.getBool(_fanStallKey) ?? true,
    );
  }

  Future<void> setCpuWarnC(int value) async =>
      (await _prefs()).setInt(_cpuWarnKey, value);

  Future<void> setBoardWarnC(int value) async =>
      (await _prefs()).setInt(_boardWarnKey, value);

  Future<void> setFanStallEnabled(bool value) async =>
      (await _prefs()).setBool(_fanStallKey, value);

  Future<bool> getBackgroundChecksEnabled() async =>
      (await _prefs()).getBool(_bgEnabledKey) ?? false;

  Future<void> setBackgroundChecksEnabled(bool value) async =>
      (await _prefs()).setBool(_bgEnabledKey, value);

  Future<int> getBackgroundIntervalMinutes() async {
    final value = (await _prefs()).getInt(
      _bgIntervalKey,
    );
    return backgroundIntervalOptions.contains(value) ? value! : 60;
  }

  Future<void> setBackgroundIntervalMinutes(int value) async =>
      (await _prefs()).setInt(_bgIntervalKey, value);

  Future<Map<String, int>> getLastNotified() async {
    final p = await _prefs();
    await p.reload();
    return decodeDedupeMap(p.getString(_lastNotifiedKey));
  }

  Future<void> setLastNotified(Map<String, int> value) async =>
      (await _prefs()).setString(
        _lastNotifiedKey,
        encodeDedupeMap(value),
      );

  /// Alert keys (server|node) that are muted, with the time (ms since epoch)
  /// the mute ends.
  Future<Map<String, int>> getAlertMutedUntil() async {
    final p = await _prefs();
    await p.reload();
    return decodeDedupeMap(p.getString(_mutedUntilKey));
  }

  Future<void> _muteQueue = Future<void>.value();

  /// Adds one mute under a lock, so two taps (or a tap during another write)
  /// in this isolate cannot overwrite each other's entry. The map is re-read
  /// right before the write, which also narrows the race with the other
  /// isolate.
  Future<void> muteAlert(String key, int untilMs) {
    final run = _muteQueue.then((_) async {
      final muted = await getAlertMutedUntil();
      muted[key] = untilMs;
      await setAlertMutedUntil(muted);
    });
    _muteQueue = run.then<void>((_) {}, onError: (_) {});
    return run;
  }

  Future<void> setAlertMutedUntil(Map<String, int> value) async =>
      (await _prefs()).setString(
        _mutedUntilKey,
        encodeDedupeMap(value),
      );

  // App lock and privacy.
  static const _lockEnabledKey = 'app_lock_enabled';
  static const _lockTimeoutKey = 'app_lock_timeout';
  static const _hideRecentsKey = 'hide_in_recents';

  Future<bool> getAppLockEnabled() async =>
      (await _prefs()).getBool(_lockEnabledKey) ?? false;

  Future<void> setAppLockEnabled(bool value) async =>
      (await _prefs()).setBool(_lockEnabledKey, value);

  Future<AppLockTimeout> getAppLockTimeout() async => AppLockTimeout.fromName(
    (await _prefs()).getString(_lockTimeoutKey),
  );

  Future<void> setAppLockTimeout(AppLockTimeout value) async =>
      (await _prefs()).setString(
        _lockTimeoutKey,
        value.name,
      );

  Future<bool> getHideInRecents() async =>
      (await _prefs()).getBool(_hideRecentsKey) ?? false;

  Future<void> setHideInRecents(bool value) async =>
      (await _prefs()).setBool(_hideRecentsKey, value);

  // Terminal.
  static const _terminalThemeKey = 'terminal_theme';
  static const _ubuntuPromptKey = 'terminal_ubuntu_prompt';

  static const _brightBoldKey = 'terminal_bright_bold';
  static const _bellVibrateKey = 'terminal_bell_vibrate';
  static const _themeMigratedKey = 'terminal_theme_black_default';

  /// Runs the one-time default migrations (idempotent, flag-guarded) at startup.
  ///
  /// The old terminal default was "ubuntu" (aubergine); users who still have
  /// it never chose it, so they move to the black default. A later explicit
  /// pick of Ubuntu is kept. Installs on the old "Auto" extra-keys default
  /// move to "Always".
  Future<void> migrateLegacyDefaults() async {
    final prefs = await _prefs();
    if (prefs.getBool(_themeMigratedKey) != true) {
      if (prefs.getString(_terminalThemeKey) ==
          TerminalThemeChoice.ubuntu.name) {
        await prefs.setString(
          _terminalThemeKey,
          TerminalThemeChoice.terminalBlack.name,
        );
      }
      await prefs.setBool(_themeMigratedKey, true);
    }
    if (prefs.getBool(extraKeysDefaultV2Key) != true) {
      if (prefs.getString(_extraKeysBarKey) == ExtraKeysBarMode.auto.name) {
        await prefs.setString(_extraKeysBarKey, ExtraKeysBarMode.always.name);
      }
      await prefs.setBool(extraKeysDefaultV2Key, true);
    }
  }

  /// Terminal theme. The one-time move off the old default lives in
  /// [migrateLegacyDefaults]; a getter never writes.
  Future<TerminalThemeChoice> getTerminalTheme() async {
    final prefs = await _prefs();
    return TerminalThemeChoice.fromName(prefs.getString(_terminalThemeKey));
  }

  Future<bool> getBrightBold() async =>
      (await _prefs()).getBool(_brightBoldKey) ?? true;

  Future<void> setBrightBold(bool value) async =>
      (await _prefs()).setBool(_brightBoldKey, value);

  /// Whether BEL vibrates the phone. Off by default: BEL only flashes.
  Future<bool> getBellVibrate() async =>
      (await _prefs()).getBool(_bellVibrateKey) ?? false;

  Future<void> setBellVibrate(bool value) async =>
      (await _prefs()).setBool(_bellVibrateKey, value);

  static const _extraKeysBarKey = 'terminal_extra_keys_bar';

  /// Flag set once the "Always" default has been applied to installs that
  /// were on the old "Auto" default.
  static const extraKeysDefaultV2Key = 'extra_keys_default_v2';

  Future<ExtraKeysBarMode> getExtraKeysBarMode() async {
    final prefs = await _prefs();
    return ExtraKeysBarMode.fromName(prefs.getString(_extraKeysBarKey));
  }

  Future<void> setExtraKeysBarMode(ExtraKeysBarMode value) async =>
      (await _prefs()).setString(
        _extraKeysBarKey,
        value.name,
      );

  Future<void> setTerminalTheme(TerminalThemeChoice value) async =>
      (await _prefs()).setString(
        _terminalThemeKey,
        value.name,
      );

  Future<bool> getUbuntuPrompt() async =>
      (await _prefs()).getBool(_ubuntuPromptKey) ?? true;

  Future<void> setUbuntuPrompt(bool value) async =>
      (await _prefs()).setBool(_ubuntuPromptKey, value);

  // Terminal font, size and scrollback.
  static const _fontKey = 'terminal_font';
  static const _fontSizeKey = 'terminal_font_size';
  static const _scrollbackKey = 'terminal_scrollback';

  Future<TerminalFont> getTerminalFont() async => TerminalFont.fromName(
    (await _prefs()).getString(_fontKey),
  );

  Future<void> setTerminalFont(TerminalFont value) async =>
      (await _prefs()).setString(_fontKey, value.name);

  Future<double> getTerminalFontSize() async {
    final v = (await _prefs()).getDouble(_fontSizeKey);
    return v == null ? terminalFontSizeDefault : clampTerminalFontSize(v);
  }

  Future<void> setTerminalFontSize(double value) async =>
      (await _prefs()).setDouble(
        _fontSizeKey,
        clampTerminalFontSize(value),
      );

  Future<int> getTerminalScrollback() async => sanitizeScrollback(
    (await _prefs()).getInt(_scrollbackKey),
  );

  Future<void> setTerminalScrollback(int value) async =>
      (await _prefs()).setInt(
        _scrollbackKey,
        sanitizeScrollback(value),
      );

  // Appearance.
  static const _accentKey = 'accent_colour';
  static const _reduceTransparencyKey = 'reduce_transparency';

  Future<AccentChoice> getAccent() async => AccentChoice.fromName(
    (await _prefs()).getString(_accentKey),
  );

  Future<void> setAccent(AccentChoice value) async =>
      (await _prefs()).setString(_accentKey, value.name);

  Future<bool> getReduceTransparency() async =>
      (await _prefs()).getBool(_reduceTransparencyKey) ??
      false;

  Future<void> setReduceTransparency(bool value) async =>
      (await _prefs()).setBool(
        _reduceTransparencyKey,
        value,
      );

  static const _displayScaleKey = 'display_scale';

  Future<double> getDisplayScale() async {
    final v = (await _prefs()).getDouble(
      _displayScaleKey,
    );
    return v == null ? 1.0 : clampDisplayScale(v);
  }

  Future<void> setDisplayScale(double value) async =>
      (await _prefs()).setDouble(
        _displayScaleKey,
        clampDisplayScale(value),
      );
}
