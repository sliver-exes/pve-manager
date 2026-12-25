import 'package:flutter/material.dart';

// Design tokens of direction B ("bold minimal dark"): flat near-black
// surfaces, hairline dividers, one accent for the active state. Every colour,
// spacing, radius and duration of the new UI layer lives here. Widgets read
// colours through `context.b` (see b_theme_extensions.dart), never literals.

/// Neutral surface and text colours of one brightness.
@immutable
class BPalette {
  const BPalette({
    required this.bg,
    required this.surf,
    required this.surf2,
    required this.line,
    required this.fg,
    required this.fg2,
    required this.fg3,
    required this.fg3Text,
    required this.track,
    required this.ok,
    required this.warn,
    required this.bad,
  });

  final Color bg;
  final Color surf;
  final Color surf2;
  final Color line;
  final Color fg;
  final Color fg2;

  /// Decorative and hint only (3.7:1 on bg). Small text uses [fg3Text].
  final Color fg3;

  /// Small text drawn in the mockup's fg3 (4.5:1 or better on every surface).
  final Color fg3Text;
  final Color track;
  final Color ok;
  final Color warn;
  final Color bad;

  static const dark = BPalette(
    bg: Color(0xff0a0a0b),
    surf: Color(0xff111113),
    surf2: Color(0xff1a1a1d),
    line: Color(0xff232327),
    fg: Color(0xffececee),
    fg2: Color(0xffa0a0a9),
    fg3: Color(0xff6a6a73),
    fg3Text: Color(0xff85858f),
    track: Color(0xff26262a),
    ok: Color(0xff46c28a),
    warn: Color(0xffe5b33a),
    bad: Color(0xfff0615d),
  );

  /// The inverse of the dark set (decision D4 / Q1: light theme is kept).
  static const light = BPalette(
    bg: Color(0xfff6f6f7),
    surf: Color(0xffffffff),
    surf2: Color(0xffededef),
    line: Color(0xffe4e4e8),
    fg: Color(0xff111113),
    fg2: Color(0xff4e4e57),
    fg3: Color(0xff8d8d96),
    fg3Text: Color(0xff62626b),
    track: Color(0xffe2e2e6),
    ok: Color(0xff17794d),
    warn: Color(0xff8f6200),
    bad: Color(0xffc22f2b),
  );

  static BPalette of(Brightness b) =>
      b == Brightness.dark ? dark : light;
}

/// Accent constants of PVE Manager (the only block that differs from the
/// sibling app).
class AppAccent {
  const AppAccent._();

  static const color = Color(0xffff7a1a);
  static const ink = Color(0xff1a0a00);

  /// Chart series 1 and 2.
  static const chart1 = Color(0xfff0701a);
  static const chart2 = Color(0xff5e9bf0);

  /// Light-theme chart series (deepened for 3:1 on white surfaces).
  static const chart1Light = Color(0xffc2500a);
  static const chart2Light = Color(0xff2f6fd0);
}

/// Spacing scale: 4 / 8 / 12 / 18 / 24. Screen padding is [lg].
class AppSpace {
  const AppSpace._();

  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 18;
  static const double xl = 24;
}

/// Corner radii: chip/kbd 5, key 6, panel/button/input 8, sheet 12.
class AppRadius {
  const AppRadius._();

  static const double chip = 5;
  static const double key = 6;
  static const double sm = 5;
  static const double md = 8;
  static const double card = 8;
  static const double sheet = 12;
}

/// Motion: 150 ms page enter, 90 ms exit, nav marker 150 ms.
class BMotion {
  const BMotion._();

  static const Duration enter = Duration(milliseconds: 150);
  static const Duration exit = Duration(milliseconds: 90);
  static const Duration marker = Duration(milliseconds: 150);
  static const Curve curve = Cubic(0.2, 0, 0, 1);
  static const double nudge = 6;
}

/// Font families bundled in assets/fonts.
const String kSansFamily = 'Inter';
const String kMonoFamily = 'JetBrainsMono';

/// Painted heights; the hit area stays at least 48 dp.
const double kBRowHeight = 48;
const double kBButtonHeight = 38;
const double kBInputHeight = 40;
const double kBTabHeight = 36;
const double kBNavHeight = 78;
const double kBMinHit = 48;
