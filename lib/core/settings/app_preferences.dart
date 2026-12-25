import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:pve_manager/core/settings/terminal_font.dart';
import 'package:pve_manager/core/ui/glass_tokens.dart' show AccentChoice;
import 'package:pve_manager/data/repositories/app_settings_repository.dart';

/// App-wide look settings that must apply live at the app root. Screens write
/// through the setters (persisted), the root listens.
class AppPreferences extends ChangeNotifier {
  AppPreferences({AppSettingsRepository? repository})
    : _repo = repository ?? AppSettingsRepository.instance;

  static final AppPreferences instance = AppPreferences();

  final AppSettingsRepository _repo;

  double _displayScale = 1;

  /// What the UI scales by right now: the committed value, or the value a
  /// slider is previewing while it is dragged. Only the leaf that applies the
  /// scale listens to this; nothing else rebuilds per drag tick.
  final ValueNotifier<double> _previewScale = ValueNotifier<double>(1);
  AccentChoice _accent = AccentChoice.defaultChoice;
  bool _reduceTransparency = false;

  AccentChoice get accent => _accent;

  /// Swaps blur and translucency for solid tinted surfaces.
  bool get reduceTransparency => _reduceTransparency;

  /// UI scale, 0.85 to 1.30. Does not affect the terminal font size.
  double get displayScale => _displayScale;

  /// The live scale (committed or previewed). See [previewDisplayScale].
  ValueListenable<double> get displayScaleListenable => _previewScale;

  Future<void> load() async {
    final before = (_displayScale, _accent, _reduceTransparency);
    try {
      await _repo.migrateLegacyDefaults();
      final values = await Future.wait<Object>([
        _repo.getDisplayScale(),
        _repo.getAccent(),
        _repo.getReduceTransparency(),
      ]);
      _displayScale = values[0] as double;
      _previewScale.value = _displayScale;
      _accent = values[1] as AccentChoice;
      _reduceTransparency = values[2] as bool;
    } on Object {
      // Keep the defaults.
    }
    if (before != (_displayScale, _accent, _reduceTransparency)) {
      notifyListeners();
    }
  }

  /// Applies [value] to the live scale without saving or notifying
  /// [addListener] listeners. For a slider that is being dragged.
  void previewDisplayScale(double value) {
    _previewScale.value = clampDisplayScale(value);
  }

  /// Saves [value] as the display scale (one write) and notifies listeners.
  /// Call it when the drag ends.
  void commitDisplayScale(double value) {
    final v = clampDisplayScale(value);
    _previewScale.value = v;
    if (v == _displayScale) {
      return;
    }
    _displayScale = v;
    notifyListeners();
    unawaited(_repo.setDisplayScale(v).catchError((Object _) {}));
  }

  /// Preview and commit in one step (taps, tests, programmatic changes).
  void setDisplayScale(double value) => commitDisplayScale(value);

  void setAccent(AccentChoice value) {
    if (value == _accent) {
      return;
    }
    _accent = value;
    notifyListeners();
    unawaited(_repo.setAccent(value).catchError((Object _) {}));
  }

  @override
  void dispose() {
    _previewScale.dispose();
    super.dispose();
  }

  void setReduceTransparency(bool value) {
    if (value == _reduceTransparency) {
      return;
    }
    _reduceTransparency = value;
    notifyListeners();
    unawaited(_repo.setReduceTransparency(value).catchError((Object _) {}));
  }
}
