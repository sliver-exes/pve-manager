import 'package:shared_preferences/shared_preferences.dart';

import 'package:pve_manager/core/settings/auto_refresh_settings.dart';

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
    await preferences.setInt(_autoRefreshSecondsKey, interval.inSeconds);
  }

  static String preferDisplayKey(String serverId, int vmid) =>
      'prefer_display:$serverId:$vmid';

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
}
