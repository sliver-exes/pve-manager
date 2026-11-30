import 'dart:math' as math;

import 'package:flutter/material.dart';

// The single home of design tokens: raw colours, spacing, radii, icon sizes,
// status and gauge colours, and the type scale. Widgets read these (through
// the theme or the helpers below) and never write a colour literal.
// Terminal colour schemes are the one exception and live in
// view/terminal_visuals.dart.

/// Raw palette. Only this file and the terminal visuals hold colour literals.
class AppPalette {
  const AppPalette._();

  // Accent choices.
  static const crimson = Color(0xffdc143c);
  static const cyan = Color(0xff22d3ee);
  static const purple = Color(0xff9b6bff);
  static const green = Color(0xff34d399);

  // Page background gradient.
  static const darkBgTop = Color(0xff07080c);
  static const darkBgBottom = Color(0xff0f1118);
  static const lightBgTop = Color(0xfff4f5f9);
  static const lightBgBottom = Color(0xffe3e6ee);

  // Surfaces (Material 3 container ladder).
  static const darkSurface = Color(0xff0b0d12);
  static const darkSurfaceLowest = Color(0xff090a0f);
  static const darkSurfaceLow = Color(0xff10121a);
  static const darkSurfaceContainer = Color(0xff161922);
  static const darkSurfaceHigh = Color(0xff1c202a);
  static const darkSurfaceHighest = Color(0xff232834);
  static const lightSurface = Color(0xffeef0f5);
  static const lightSurfaceLowest = Color(0xfff8f9fc);
  static const lightSurfaceLow = Color(0xfff2f4f8);
  static const lightSurfaceContainer = Color(0xffeceff4);
  static const lightSurfaceHigh = Color(0xffe6e9f0);
  static const lightSurfaceHighest = Color(0xffdfe3eb);

  // Solid fills used when transparency is reduced, and for menus.
  static const darkSolidCard = Color(0xff181b23);
  static const lightSolidCard = Color(0xfffbfbfd);
  static const darkSolidChrome = Color(0xff13151c);
  static const lightSolidChrome = Color(0xfff6f7fa);
  static const darkGlassChrome = Color(0xff0d0f15);
  static const darkMenu = Color(0xff171a23);
  static const lightMenu = Color(0xfffbfbfd);
  static const darkSnack = Color(0xff222633);
  static const lightSnack = Color(0xff2b2f3a);

  // Text and outline.
  static const darkOnSurface = Color(0xffe8eaf0);
  static const lightOnSurface = Color(0xff14161c);
  static const darkOnSurfaceVariant = Color(0xffa9aebb);
  static const lightOnSurfaceVariant = Color(0xff4a4f5c);
  static const darkOutline = Color(0xff6f7585);
  static const lightOutline = Color(0xff6a6f7d);

  // Status.
  static const success = Color(0xff3ddc84);
  static const stopped = Color(0xff8a90a0);
  static const warning = Color(0xffffb020);
  static const danger = Color(0xffff5470);

  // Neutral overlays.
  static const black = Color(0xff000000);
  static const white = Color(0xffffffff);
  static const scrim = Color(0x3d000000);
  static const imageShade = Color(0x33000000);
}

/// Spacing scale: 4 / 8 / 12 / 16.
class AppSpace {
  const AppSpace._();

  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
}

class AppRadius {
  const AppRadius._();

  static const double sm = 10;
  static const double md = 14;
  static const double card = 16;
  static const double sheet = 24;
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

  static Color track(Brightness b) => b == Brightness.dark
      ? AppPalette.white.withValues(alpha: 0.12)
      : AppPalette.black.withValues(alpha: 0.10);

  /// Fill tone for a 0..1 value: accent normally, warning from 75 %, danger
  /// from 90 %.
  static Color fill(Color accent, double value) {
    if (value >= 0.9) {
      return AppTone.danger.fill;
    }
    if (value >= 0.75) {
      return AppTone.warning.fill;
    }
    return accent;
  }
}

/// Inter text theme with a compact type scale (sizes in dp, before the user's
/// display scale).
TextTheme buildAppTextTheme(Color onSurface) {
  TextStyle s(double size, double height, FontWeight w, {double ls = 0}) =>
      TextStyle(
        fontFamily: 'Inter',
        fontSize: size,
        height: height / size,
        fontWeight: w,
        letterSpacing: ls,
        color: onSurface,
      );
  return TextTheme(
    displayLarge: s(32, 40, FontWeight.w700, ls: -0.5),
    displayMedium: s(28, 36, FontWeight.w700, ls: -0.4),
    displaySmall: s(24, 32, FontWeight.w600, ls: -0.3),
    headlineLarge: s(24, 32, FontWeight.w600, ls: -0.3),
    headlineMedium: s(22, 28, FontWeight.w600, ls: -0.2),
    headlineSmall: s(20, 28, FontWeight.w600, ls: -0.2),
    titleLarge: s(18, 24, FontWeight.w600, ls: -0.1),
    titleMedium: s(15, 20, FontWeight.w600),
    titleSmall: s(13, 18, FontWeight.w600),
    bodyLarge: s(15, 22, FontWeight.w400),
    bodyMedium: s(14, 20, FontWeight.w400),
    bodySmall: s(12, 16, FontWeight.w400, ls: 0.1),
    labelLarge: s(14, 20, FontWeight.w600),
    labelMedium: s(12, 16, FontWeight.w500, ls: 0.1),
    labelSmall: s(11, 16, FontWeight.w600, ls: 0.2),
  );
}
