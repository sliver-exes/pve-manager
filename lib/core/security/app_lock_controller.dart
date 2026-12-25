import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

import 'package:pve_manager/core/security/app_lock_policy.dart';
import 'package:pve_manager/data/repositories/app_settings_repository.dart';

/// Holds the app lock and privacy settings and talks to local_auth and the
/// small "pve_manager/privacy" channel. Everything stays on this device.
class AppLockController extends ChangeNotifier {
  AppLockController({
    AppSettingsRepository? settings,
    LocalAuthentication? auth,
    MethodChannel? privacyChannel,
  }) : _settings = settings ?? AppSettingsRepository.instance,
       _auth = auth ?? LocalAuthentication(),
       _privacy = privacyChannel ?? const MethodChannel('pve_manager/privacy');

  static final AppLockController instance = AppLockController();

  final AppSettingsRepository _settings;
  final LocalAuthentication _auth;
  final MethodChannel _privacy;

  bool loaded = false;
  bool enabled = false;
  bool hideInRecents = false;
  AppLockTimeout timeout = AppLockTimeout.immediately;

  Future<void> load() async {
    try {
      enabled = await _settings.getAppLockEnabled();
    } on Object {
      // The stored choice is unreadable: stay locked rather than open.
      enabled = true;
    }
    try {
      timeout = await _settings.getAppLockTimeout();
      hideInRecents = await _settings.getHideInRecents();
    } on Object {
      // Keep the defaults for the timeout and recents privacy.
    }
    loaded = true;
    await _applySecureFlag();
    notifyListeners();
  }

  /// Whether the device has a PIN, pattern, password or biometrics set up.
  /// Throws when the check itself fails, so callers can tell that apart from
  /// a clean "no".
  Future<bool> isAuthAvailable() => _auth.isDeviceSupported();

  /// Prompts for device credentials (biometrics or PIN/pattern/password).
  Future<bool> authenticate(String reason) async {
    try {
      return await _auth.authenticate(
        localizedReason: reason,
        persistAcrossBackgrounding: true,
      );
    } on Object {
      return false;
    }
  }

  /// Turns the lock on only after the user proves they can authenticate.
  /// Returns false (and leaves it off) when that is not possible.
  Future<bool> enable(String reason) async {
    try {
      if (!await isAuthAvailable() || !await authenticate(reason)) {
        return false;
      }
    } on Object {
      return false;
    }
    // Persist first: when the write fails the lock stays off in memory too,
    // so the screen never claims a lock that would be gone after a restart.
    try {
      await _settings.setAppLockEnabled(true);
    } on Object {
      return false;
    }
    enabled = true;
    notifyListeners();
    return true;
  }

  // The setters below persist before touching memory; a failed write keeps
  // the old, still-stored value instead of letting state and storage diverge.
  Future<void> disable() async {
    try {
      await _settings.setAppLockEnabled(false);
    } on Object {
      return;
    }
    enabled = false;
    notifyListeners();
  }

  Future<void> setTimeout(AppLockTimeout value) async {
    try {
      await _settings.setAppLockTimeout(value);
    } on Object {
      return;
    }
    timeout = value;
    notifyListeners();
  }

  Future<void> setHideInRecents(bool value) async {
    try {
      await _settings.setHideInRecents(value);
    } on Object {
      return;
    }
    hideInRecents = value;
    await _applySecureFlag();
    notifyListeners();
  }

  Future<void> _applySecureFlag() async {
    try {
      await _privacy.invokeMethod<void>('setSecure', {'secure': hideInRecents});
    } on MissingPluginException {
      // Not running on Android (tests).
    } on PlatformException {
      // Best effort.
    }
  }
}
