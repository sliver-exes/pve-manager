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

  Future<Duration> getAutoRefreshInterval() async {
    final preferences = await SharedPreferences.getInstance();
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
    final preferences = await SharedPreferences.getInstance();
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
    final p = await SharedPreferences.getInstance();
    return DashboardPrefs.decode(p.getString('dashboard_prefs|$serverKey'));
  }

  Future<void> setDashboardPrefs(String serverKey, DashboardPrefs prefs) async {
    final p = await SharedPreferences.getInstance();
    await p.setString('dashboard_prefs|$serverKey', prefs.encode());
  }

  Future<bool> getPreferDisplay(String serverId, int vmid) async {
    final preferences = await SharedPreferences.getInstance();
    return preferences.getBool(preferDisplayKey(serverId, vmid)) ?? false;
  }

  Future<void> setPreferDisplay(String serverId, int vmid, bool value) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(preferDisplayKey(serverId, vmid), value);
  }

  static const _hardwareProbeKey = 'hardware_probe_enabled';

  Future<bool> getHardwareProbeEnabled() async {
    final preferences = await SharedPreferences.getInstance();
    return preferences.getBool(_hardwareProbeKey) ?? true;
  }

  Future<void> setHardwareProbeEnabled(bool value) async {
    final preferences = await SharedPreferences.getInstance();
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
    final p = await SharedPreferences.getInstance();
    return AlertThresholds(
      cpuWarnC: p.getInt(_cpuWarnKey) ?? AlertThresholds.defaultCpuWarnC,
      boardWarnC: p.getInt(_boardWarnKey) ?? AlertThresholds.defaultBoardWarnC,
      fanStallEnabled: p.getBool(_fanStallKey) ?? true,
    );
  }

  Future<void> setCpuWarnC(int value) async =>
      (await SharedPreferences.getInstance()).setInt(_cpuWarnKey, value);

  Future<void> setBoardWarnC(int value) async =>
      (await SharedPreferences.getInstance()).setInt(_boardWarnKey, value);

  Future<void> setFanStallEnabled(bool value) async =>
      (await SharedPreferences.getInstance()).setBool(_fanStallKey, value);

  Future<bool> getBackgroundChecksEnabled() async =>
      (await SharedPreferences.getInstance()).getBool(_bgEnabledKey) ?? false;

  Future<void> setBackgroundChecksEnabled(bool value) async =>
      (await SharedPreferences.getInstance()).setBool(_bgEnabledKey, value);

  Future<int> getBackgroundIntervalMinutes() async {
    final value = (await SharedPreferences.getInstance()).getInt(
      _bgIntervalKey,
    );
    return backgroundIntervalOptions.contains(value) ? value! : 60;
  }

  Future<void> setBackgroundIntervalMinutes(int value) async =>
      (await SharedPreferences.getInstance()).setInt(_bgIntervalKey, value);

  Future<Map<String, int>> getLastNotified() async {
    final p = await SharedPreferences.getInstance();
    await p.reload();
    return decodeDedupeMap(p.getString(_lastNotifiedKey));
  }

  Future<void> setLastNotified(Map<String, int> value) async =>
      (await SharedPreferences.getInstance()).setString(
        _lastNotifiedKey,
        encodeDedupeMap(value),
      );

  /// Alert keys (server|node) that are muted, with the time (ms since epoch)
  /// the mute ends.
  Future<Map<String, int>> getAlertMutedUntil() async {
    final p = await SharedPreferences.getInstance();
    await p.reload();
    return decodeDedupeMap(p.getString(_mutedUntilKey));
  }

  Future<void> setAlertMutedUntil(Map<String, int> value) async =>
      (await SharedPreferences.getInstance()).setString(
        _mutedUntilKey,
        encodeDedupeMap(value),
      );

  // App lock and privacy.
  static const _lockEnabledKey = 'app_lock_enabled';
  static const _lockTimeoutKey = 'app_lock_timeout';
  static const _hideRecentsKey = 'hide_in_recents';

  Future<bool> getAppLockEnabled() async =>
      (await SharedPreferences.getInstance()).getBool(_lockEnabledKey) ?? false;

  Future<void> setAppLockEnabled(bool value) async =>
      (await SharedPreferences.getInstance()).setBool(_lockEnabledKey, value);

  Future<AppLockTimeout> getAppLockTimeout() async => AppLockTimeout.fromName(
    (await SharedPreferences.getInstance()).getString(_lockTimeoutKey),
  );

  Future<void> setAppLockTimeout(AppLockTimeout value) async =>
      (await SharedPreferences.getInstance()).setString(
        _lockTimeoutKey,
        value.name,
      );

  Future<bool> getHideInRecents() async =>
      (await SharedPreferences.getInstance()).getBool(_hideRecentsKey) ?? false;

  Future<void> setHideInRecents(bool value) async =>
      (await SharedPreferences.getInstance()).setBool(_hideRecentsKey, value);

  // Terminal.
  static const _terminalThemeKey = 'terminal_theme';
  static const _ubuntuPromptKey = 'terminal_ubuntu_prompt';

  static const _brightBoldKey = 'terminal_bright_bold';
  static const _bellVibrateKey = 'terminal_bell_vibrate';
  static const _themeMigratedKey = 'terminal_theme_black_default';

  /// The old default was "ubuntu" (aubergine); users who still have it never
  /// chose it, so the first read moves them to the black default. A later
  /// explicit pick of Ubuntu is kept.
  Future<TerminalThemeChoice> getTerminalTheme() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(_terminalThemeKey);
    if (prefs.getBool(_themeMigratedKey) != true) {
      await prefs.setBool(_themeMigratedKey, true);
      if (stored == TerminalThemeChoice.ubuntu.name) {
        await prefs.setString(
          _terminalThemeKey,
          TerminalThemeChoice.terminalBlack.name,
        );
        return TerminalThemeChoice.terminalBlack;
      }
    }
    return TerminalThemeChoice.fromName(stored);
  }

  Future<bool> getBrightBold() async =>
      (await SharedPreferences.getInstance()).getBool(_brightBoldKey) ?? true;

  Future<void> setBrightBold(bool value) async =>
      (await SharedPreferences.getInstance()).setBool(_brightBoldKey, value);

  /// Whether BEL vibrates the phone. Off by default: BEL only flashes.
  Future<bool> getBellVibrate() async =>
      (await SharedPreferences.getInstance()).getBool(_bellVibrateKey) ?? false;

  Future<void> setBellVibrate(bool value) async =>
      (await SharedPreferences.getInstance()).setBool(_bellVibrateKey, value);

  static const _extraKeysBarKey = 'terminal_extra_keys_bar';

  /// Flag set once the "Always" default has been applied to installs that
  /// were on the old "Auto" default.
  static const extraKeysDefaultV2Key = 'extra_keys_default_v2';

  Future<ExtraKeysBarMode> getExtraKeysBarMode() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(extraKeysDefaultV2Key) != true) {
      if (prefs.getString(_extraKeysBarKey) == ExtraKeysBarMode.auto.name) {
        await prefs.setString(_extraKeysBarKey, ExtraKeysBarMode.always.name);
      }
      await prefs.setBool(extraKeysDefaultV2Key, true);
    }
    return ExtraKeysBarMode.fromName(prefs.getString(_extraKeysBarKey));
  }

  Future<void> setExtraKeysBarMode(ExtraKeysBarMode value) async =>
      (await SharedPreferences.getInstance()).setString(
        _extraKeysBarKey,
        value.name,
      );

  Future<void> setTerminalTheme(TerminalThemeChoice value) async =>
      (await SharedPreferences.getInstance()).setString(
        _terminalThemeKey,
        value.name,
      );

  Future<bool> getUbuntuPrompt() async =>
      (await SharedPreferences.getInstance()).getBool(_ubuntuPromptKey) ?? true;

  Future<void> setUbuntuPrompt(bool value) async =>
      (await SharedPreferences.getInstance()).setBool(_ubuntuPromptKey, value);

  // Terminal font, size and scrollback.
  static const _fontKey = 'terminal_font';
  static const _fontSizeKey = 'terminal_font_size';
  static const _scrollbackKey = 'terminal_scrollback';

  Future<TerminalFont> getTerminalFont() async => TerminalFont.fromName(
    (await SharedPreferences.getInstance()).getString(_fontKey),
  );

  Future<void> setTerminalFont(TerminalFont value) async =>
      (await SharedPreferences.getInstance()).setString(_fontKey, value.name);

  Future<double> getTerminalFontSize() async {
    final v = (await SharedPreferences.getInstance()).getDouble(_fontSizeKey);
    return v == null ? terminalFontSizeDefault : clampTerminalFontSize(v);
  }

  Future<void> setTerminalFontSize(double value) async =>
      (await SharedPreferences.getInstance()).setDouble(
        _fontSizeKey,
        clampTerminalFontSize(value),
      );

  Future<int> getTerminalScrollback() async => sanitizeScrollback(
    (await SharedPreferences.getInstance()).getInt(_scrollbackKey),
  );

  Future<void> setTerminalScrollback(int value) async =>
      (await SharedPreferences.getInstance()).setInt(
        _scrollbackKey,
        sanitizeScrollback(value),
      );

  // Appearance.
  static const _accentKey = 'accent_colour';
  static const _reduceTransparencyKey = 'reduce_transparency';

  Future<AccentChoice> getAccent() async => AccentChoice.fromName(
    (await SharedPreferences.getInstance()).getString(_accentKey),
  );

  Future<void> setAccent(AccentChoice value) async =>
      (await SharedPreferences.getInstance()).setString(_accentKey, value.name);

  Future<bool> getReduceTransparency() async =>
      (await SharedPreferences.getInstance()).getBool(_reduceTransparencyKey) ??
      false;

  Future<void> setReduceTransparency(bool value) async =>
      (await SharedPreferences.getInstance()).setBool(
        _reduceTransparencyKey,
        value,
      );

  static const _displayScaleKey = 'display_scale';

  Future<double> getDisplayScale() async {
    final v = (await SharedPreferences.getInstance()).getDouble(
      _displayScaleKey,
    );
    return v == null ? 1.0 : clampDisplayScale(v);
  }

  Future<void> setDisplayScale(double value) async =>
      (await SharedPreferences.getInstance()).setDouble(
        _displayScaleKey,
        clampDisplayScale(value),
      );
}
