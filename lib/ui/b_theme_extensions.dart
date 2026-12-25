import 'package:flutter/material.dart';

import 'package:pve_manager/ui/tokens.dart';

/// Neutral colours plus the accent, as a theme extension: `context.b`.
@immutable
class BColors extends ThemeExtension<BColors> {
  const BColors({required this.p, required this.accent, required this.onAccent});

  final BPalette p;
  final Color accent;
  final Color onAccent;

  Color get bg => p.bg;
  Color get surf => p.surf;
  Color get surf2 => p.surf2;
  Color get line => p.line;
  Color get fg => p.fg;
  Color get fg2 => p.fg2;
  Color get fg3 => p.fg3;
  Color get fg3Text => p.fg3Text;
  Color get track => p.track;

  /// Accent at 14% (selected row, active chip fill).
  Color get accentSoft => accent.withValues(alpha: 0.14);

  static const fallbackDark = BColors(
    p: BPalette.dark,
    accent: AppAccent.color,
    onAccent: AppAccent.ink,
  );

  @override
  BColors copyWith({BPalette? p, Color? accent, Color? onAccent}) => BColors(
    p: p ?? this.p,
    accent: accent ?? this.accent,
    onAccent: onAccent ?? this.onAccent,
  );

  @override
  BColors lerp(ThemeExtension<BColors>? other, double t) {
    if (other is! BColors) {
      return this;
    }
    return t < 0.5 ? this : other;
  }
}

/// ok / warn / bad.
@immutable
class StatusColors extends ThemeExtension<StatusColors> {
  const StatusColors({required this.ok, required this.warn, required this.bad});

  final Color ok;
  final Color warn;
  final Color bad;

  @override
  StatusColors copyWith({Color? ok, Color? warn, Color? bad}) => StatusColors(
    ok: ok ?? this.ok,
    warn: warn ?? this.warn,
    bad: bad ?? this.bad,
  );

  @override
  StatusColors lerp(ThemeExtension<StatusColors>? other, double t) =>
      other is! StatusColors ? this : (t < 0.5 ? this : other);
}

/// Chart series colours (series 1 and 2).
@immutable
class ChartColors extends ThemeExtension<ChartColors> {
  const ChartColors({required this.series1, required this.series2});

  final Color series1;
  final Color series2;

  @override
  ChartColors copyWith({Color? series1, Color? series2}) => ChartColors(
    series1: series1 ?? this.series1,
    series2: series2 ?? this.series2,
  );

  @override
  ChartColors lerp(ThemeExtension<ChartColors>? other, double t) =>
      other is! ChartColors ? this : (t < 0.5 ? this : other);
}

extension BContext on BuildContext {
  /// Theme colours of direction B. Falls back to the dark set under a plain
  /// `MaterialApp` (tests).
  BColors get b {
    final theme = Theme.of(this);
    return theme.extension<BColors>() ??
        BColors(
          p: BPalette.of(theme.brightness),
          accent: theme.colorScheme.primary,
          onAccent: theme.colorScheme.onPrimary,
        );
  }

  StatusColors get statusColors {
    final theme = Theme.of(this);
    final p = BPalette.of(theme.brightness);
    return theme.extension<StatusColors>() ??
        StatusColors(ok: p.ok, warn: p.warn, bad: p.bad);
  }

  ChartColors get chartColors {
    final theme = Theme.of(this);
    final dark = theme.brightness == Brightness.dark;
    return theme.extension<ChartColors>() ??
        ChartColors(
          series1: dark ? AppAccent.chart1 : AppAccent.chart1Light,
          series2: dark ? AppAccent.chart2 : AppAccent.chart2Light,
        );
  }
}
