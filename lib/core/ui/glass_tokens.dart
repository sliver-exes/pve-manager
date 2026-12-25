import 'package:flutter/material.dart';

import 'package:pve_manager/core/theme/app_tokens.dart';
import 'package:pve_manager/ui/theme.dart';
import 'package:pve_manager/ui/tokens.dart';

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

/// Compatibility tokens: the old glass names over the flat B surfaces. Lives
/// in the theme as an extension; [GlassContext.glass] falls back to sensible
/// values when a plain `MaterialApp` (for example in a test) has none. New code
/// reads `context.b` (lib/ui/b_theme_extensions.dart) instead.
@immutable
class GlassTokens extends ThemeExtension<GlassTokens> {
  const GlassTokens({
    required this.brightness,
    required this.accent,
  });

  final Brightness brightness;
  final Color accent;

  bool get dark => brightness == Brightness.dark;

  BPalette get _p => BPalette.of(brightness);

  // Flat page background.
  Color get bgTop => _p.bg;
  Color get bgBottom => _p.bg;

  /// Panel fill (surf).
  Color get cardFill => _p.surf;
  Color get cardBorder => _p.line;
  Color get cardHighlight => Colors.transparent;
  Color get shadow => Colors.transparent;
  Color get chromeFill => _p.bg;

  /// No blur anywhere in B.
  double get blurSigma => 0;
  double get overlayBlurSigma => 0;
  Color get scrim => AppPalette.black.withValues(
    alpha: dark ? 0.6 : 0.4,
  );

  @override
  GlassTokens copyWith({
    Brightness? brightness,
    Color? accent,
  }) => GlassTokens(
    brightness: brightness ?? this.brightness,
    accent: accent ?? this.accent,
  );

  @override
  GlassTokens lerp(ThemeExtension<GlassTokens>? other, double t) {
    if (other is! GlassTokens) {
      return this;
    }
    return t < 0.5 ? this : other;
  }
}

extension GlassContext on BuildContext {
  GlassTokens get glass {
    final theme = Theme.of(this);
    return theme.extension<GlassTokens>() ??
        GlassTokens(
          brightness: theme.brightness,
          accent: theme.colorScheme.primary,
        );
  }
}

/// The app theme (direction B). Cached per (brightness, accent, dynamic
/// scheme): calling this again with the same arguments
/// returns the identical [ThemeData].
ThemeData buildGlassTheme({
  required Brightness brightness,
  required AccentChoice accent,
  ColorScheme? dynamicScheme,
}) {
  final scheme = accent == AccentChoice.dynamic ? dynamicScheme : null;
  return BThemeCache.instance.putIfAbsent(
    (brightness, accent, scheme),
    () {
      final built = buildBTheme(
        brightness: brightness,
        accent: accent.color,
        dynamicScheme: scheme,
      );
      return built.copyWith(
        extensions: [
          ...built.extensions.values,
          GlassTokens(
            brightness: brightness,
            accent: built.colorScheme.primary,
          ),
        ],
      );
    },
  );
}
