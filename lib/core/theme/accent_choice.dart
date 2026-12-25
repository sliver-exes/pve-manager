import 'package:flutter/material.dart';

import 'package:pve_manager/core/theme/app_tokens.dart';

/// Accent colour choices. [dynamic] uses Material You when the device has it.
enum AccentChoice {
  crimson(AppPalette.crimson),
  cyan(AppPalette.cyan),
  purple(AppPalette.purple),
  green(AppPalette.green),
  dynamic(AppPalette.crimson);

  const AccentChoice(this.color);

  final Color color;

  static const defaultChoice = AccentChoice.crimson;

  static AccentChoice fromName(String? name) {
    for (final a in values) {
      if (a.name == name) {
        return a;
      }
    }
    return defaultChoice;
  }
}
