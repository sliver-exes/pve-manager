import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:pve_manager/core/settings/terminal_font.dart';
import 'package:pve_manager/data/repositories/app_settings_repository.dart';

/// App-wide look settings that must apply live at the app root. Screens write
/// through the setters (persisted), the root listens.
class AppPreferences extends ChangeNotifier {
  AppPreferences({AppSettingsRepository? repository})
    : _repo = repository ?? AppSettingsRepository.instance;

  static final AppPreferences instance = AppPreferences();

  final AppSettingsRepository _repo;

  double _displayScale = 1;

  /// UI scale, 0.85 to 1.30. Does not affect the terminal font size.
  double get displayScale => _displayScale;

  Future<void> load() async {
    try {
      _displayScale = await _repo.getDisplayScale();
    } on Object {
      // Keep the defaults.
    }
    notifyListeners();
  }

  void setDisplayScale(double value) {
    final v = clampDisplayScale(value);
    if (v == _displayScale) {
      return;
    }
    _displayScale = v;
    notifyListeners();
    unawaited(_repo.setDisplayScale(v).catchError((Object _) {}));
  }
}
