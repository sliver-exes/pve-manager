import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:pve_manager/ui/theme.dart' show buildBTextTheme;
import 'package:pve_manager/ui/tokens.dart';

export 'package:pve_manager/ui/tokens.dart' show AppRadius, AppSpace;

// The single home of design tokens: raw colours, spacing, radii, icon sizes,
// status and gauge colours, and the type scale. Widgets read these (through
// the theme or the helpers below) and never write a colour literal.
// Terminal colour schemes are the one exception and live in
// view/terminal_visuals.dart.

/// Raw palette of the compatibility layer. The neutral set of direction B is
/// `BPalette` in lib/ui/tokens.dart; this keeps the names screens still use
/// and maps them to B values. Only this file, lib/ui/ and the terminal
/// visuals hold colour literals.
class AppPalette {
  const AppPalette._();

  // Accent choices. Crimson is the default slot and carries the PVE brand
  // orange (decision Q2); the other three stay as user choices.
  static const crimson = AppAccent.color;
  static const cyan = Color(0xff22d3ee);
  static const purple = Color(0xff9b6bff);
  static const green = Color(0xff34d399);

  // Flat page background (no gradient in B).
  static const darkBgTop = Color(0xff0a0a0b);
  static const darkBgBottom = Color(0xff0a0a0b);
  static const lightBgTop = Color(0xfff6f6f7);
  static const lightBgBottom = Color(0xfff6f6f7);

  // Surfaces (Material 3 container ladder mapped to bg / surf / surf2).
  static const darkSurface = Color(0xff0a0a0b);
  static const darkSurfaceLowest = Color(0xff0a0a0b);
  static const darkSurfaceLow = Color(0xff111113);
  static const darkSurfaceContainer = Color(0xff111113);
  static const darkSurfaceHigh = Color(0xff111113);
  static const darkSurfaceHighest = Color(0xff1a1a1d);
  static const lightSurface = Color(0xfff6f6f7);
  static const lightSurfaceLowest = Color(0xfff6f6f7);
  static const lightSurfaceLow = Color(0xffffffff);
  static const lightSurfaceContainer = Color(0xffffffff);
  static const lightSurfaceHigh = Color(0xffffffff);
  static const lightSurfaceHighest = Color(0xffededef);

  // Solid fills for menus and snack bars.
  static const darkSolidCard = Color(0xff111113);
  static const lightSolidCard = Color(0xffffffff);
  static const darkSolidChrome = Color(0xff0a0a0b);
  static const lightSolidChrome = Color(0xfff6f6f7);
  static const darkGlassChrome = Color(0xff0a0a0b);
  static const darkMenu = Color(0xff111113);
  static const lightMenu = Color(0xffffffff);
  static const darkSnack = Color(0xffececee);
  static const lightSnack = Color(0xff111113);

  // Text and outline.
  static const darkOnSurface = Color(0xffececee);
  static const lightOnSurface = Color(0xff111113);
  static const darkOnSurfaceVariant = Color(0xffa0a0a9);
  static const lightOnSurfaceVariant = Color(0xff4e4e57);
  static const darkOutline = Color(0xff6a6a73);
  static const lightOutline = Color(0xff8d8d96);
  static const darkLine = Color(0xff232327);
  static const lightLine = Color(0xffe4e4e8);

  // Status (dark-theme values; widgets that adapt read StatusColors).
  static const success = Color(0xff46c28a);
  static const stopped = Color(0xff8f8f99);
  static const warning = Color(0xffe5b33a);
  static const danger = Color(0xfff0615d);

  // Neutral overlays.
  static const black = Color(0xff000000);
  static const white = Color(0xffffffff);
  static const scrim = Color(0x3d000000);
  static const imageShade = Color(0x33000000);
}

class AppIconSize {
  const AppIconSize._();

  /// Leading icon on list, settings and action rows.
  static const double list = 20;

  /// Icon on popup-menu items.
  static const double menu = 18;

  /// Icon inside a status chip.
  static const double chip = 14;

  /// Icon on an empty or error state.
  static const double empty = 36;
}

/// Row height: 56 dp down to 48 dp.
const double kAppRowHeight = 48;

/// WCAG relative-luminance contrast ratio of two opaque colours.
double contrastRatio(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = math.max(la, lb);
  final lo = math.min(la, lb);
  return (hi + 0.05) / (lo + 0.05);
}

/// Moves [fg] toward black or white (whichever [bg] is farther from) until it
/// reaches [min] contrast on [bg]. Opaque [bg] only.
Color ensureContrast(Color fg, Color bg, {double min = 4.5}) {
  if (contrastRatio(fg, bg) >= min) {
    return fg;
  }
  final target = bg.computeLuminance() > 0.4
      ? AppPalette.black
      : AppPalette.white;
  for (var t = 0.05; t <= 1.0; t += 0.05) {
    final c = Color.lerp(fg, target, t)!;
    if (contrastRatio(c, bg) >= min) {
      return c;
    }
  }
  return target;
}

/// Status tones. [fill] is the vivid colour for dots, glows and bars;
/// [text] is the same hue adjusted to AA (4.5:1) on [background].
enum AppTone {
  running(AppPalette.success),
  stopped(AppPalette.stopped),
  warning(AppPalette.warning),
  danger(AppPalette.danger);

  const AppTone(this.fill);

  final Color fill;

  Color text(Color background) => ensureContrast(fill, background);
}

/// Gauge (progress bar) colours.
class AppGauge {
  const AppGauge._();

  static Color track(Brightness b) => BPalette.of(b).track;

  /// Fill tone for a 0..1 value: accent normally, warning from 75 %, danger
  /// from 90 %. [warn] and [bad] come from the active theme so the bar keeps
  /// 3:1 against the track in both brightnesses.
  static Color fill(Color accent, double value, BPalette p) {
    if (value >= 0.9) {
      return p.bad;
    }
    if (value >= 0.75) {
      return p.warn;
    }
    return accent;
  }
}

/// Inter text theme of direction B (sizes in dp, before the user's display
/// scale). The scale itself lives in lib/ui/theme.dart.
TextTheme buildAppTextTheme(Color onSurface) => buildBTextTheme(onSurface);
