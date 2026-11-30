import 'package:flutter/material.dart';

import 'package:pve_manager/core/theme/app_tokens.dart';
import 'package:pve_manager/core/ui/glass_page_transitions.dart';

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

/// Colours and switches shared by every glass widget. Lives in the theme as an
/// extension; [GlassContext.glass] falls back to sensible values when a plain
/// `MaterialApp` (for example in a test) has none.
@immutable
class GlassTokens extends ThemeExtension<GlassTokens> {
  const GlassTokens({
    required this.brightness,
    required this.accent,
    required this.reduceTransparency,
  });

  final Brightness brightness;
  final Color accent;

  /// Replaces blur and translucency with solid tinted surfaces.
  final bool reduceTransparency;

  bool get dark => brightness == Brightness.dark;

  // Background gradient.
  Color get bgTop => dark ? AppPalette.darkBgTop : AppPalette.lightBgTop;
  Color get bgBottom =>
      dark ? AppPalette.darkBgBottom : AppPalette.lightBgBottom;

  /// Frosted card fill: about 7% white (dark) or 60% white (light).
  Color get cardFill => reduceTransparency
      ? Color.alphaBlend(
          accent.withValues(alpha: 0.05),
          dark ? AppPalette.darkSolidCard : AppPalette.lightSolidCard,
        )
      : (dark
            ? AppPalette.white.withValues(alpha: 0.07)
            : AppPalette.white.withValues(alpha: 0.62));

  Color get cardBorder => dark
      ? AppPalette.white.withValues(alpha: 0.12)
      : AppPalette.white.withValues(alpha: 0.85);

  Color get cardHighlight => AppPalette.white.withValues(alpha: dark ? 0.08 : 0.5);

  Color get shadow => AppPalette.black.withValues(alpha: dark ? 0.35 : 0.08);

  /// Translucent chrome (bars, sheets, dialogs) on top of a real blur, or
  /// solid when transparency is reduced.
  Color get chromeFill => reduceTransparency
      ? (dark ? AppPalette.darkSolidChrome : AppPalette.lightSolidChrome)
      : (dark
            ? AppPalette.darkGlassChrome.withValues(alpha: 0.62)
            : AppPalette.white.withValues(alpha: 0.66));

  double get blurSigma => 24;

  /// Frosted backdrop behind sheets and dialogs (sigma) and its scrim.
  double get overlayBlurSigma => 12;
  Color get scrim => AppPalette.black.withValues(alpha: dark ? 0.45 : 0.30);

  @override
  GlassTokens copyWith({
    Brightness? brightness,
    Color? accent,
    bool? reduceTransparency,
  }) => GlassTokens(
    brightness: brightness ?? this.brightness,
    accent: accent ?? this.accent,
    reduceTransparency: reduceTransparency ?? this.reduceTransparency,
  );

  @override
  GlassTokens lerp(ThemeExtension<GlassTokens>? other, double t) {
    if (other is! GlassTokens) {
      return this;
    }
    return GlassTokens(
      brightness: t < 0.5 ? brightness : other.brightness,
      accent: Color.lerp(accent, other.accent, t) ?? accent,
      reduceTransparency: t < 0.5
          ? reduceTransparency
          : other.reduceTransparency,
    );
  }
}

extension GlassContext on BuildContext {
  GlassTokens get glass {
    final theme = Theme.of(this);
    return theme.extension<GlassTokens>() ??
        GlassTokens(
          brightness: theme.brightness,
          accent: theme.colorScheme.primary,
          reduceTransparency: false,
        );
  }
}

/// Builds the app theme: Material 3 underneath, glass on top.
ThemeData buildGlassTheme({
  required Brightness brightness,
  required AccentChoice accent,
  required bool reduceTransparency,
  ColorScheme? dynamicScheme,
}) {
  final dark = brightness == Brightness.dark;
  final base = (accent == AccentChoice.dynamic && dynamicScheme != null)
      ? dynamicScheme
      : ColorScheme.fromSeed(
          seedColor: accent.color,
          brightness: brightness,
        ).copyWith(
          primary: dark ? accent.color : _deepen(accent.color),
          onPrimary: dark ? AppPalette.black : AppPalette.white,
        );
  final surface = dark ? AppPalette.darkSurface : AppPalette.lightSurface;
  final onSurface = dark ? AppPalette.darkOnSurface : AppPalette.lightOnSurface;
  final onSurfaceVariant = dark
      ? AppPalette.darkOnSurfaceVariant
      : AppPalette.lightOnSurfaceVariant;
  final isDynamic = accent == AccentChoice.dynamic && dynamicScheme != null;
  final scheme = base.copyWith(
    // AA: the accent must read on the surface and carry its own label.
    primary: isDynamic
        ? base.primary
        : ensureContrast(base.primary, surface, min: 4.5),
    surface: surface,
    onSurface: onSurface,
    onSurfaceVariant: onSurfaceVariant,
    outline: dark ? AppPalette.darkOutline : AppPalette.lightOutline,
    surfaceContainerLowest: dark
        ? AppPalette.darkSurfaceLowest
        : AppPalette.lightSurfaceLowest,
    surfaceContainerLow: dark
        ? AppPalette.darkSurfaceLow
        : AppPalette.lightSurfaceLow,
    surfaceContainer: dark
        ? AppPalette.darkSurfaceContainer
        : AppPalette.lightSurfaceContainer,
    surfaceContainerHigh: dark
        ? AppPalette.darkSurfaceHigh
        : AppPalette.lightSurfaceHigh,
    surfaceContainerHighest: dark
        ? AppPalette.darkSurfaceHighest
        : AppPalette.lightSurfaceHighest,
    outlineVariant: dark
        ? AppPalette.white.withValues(alpha: 0.12)
        : AppPalette.black.withValues(alpha: 0.10),
  );

  final accentColor = scheme.primary;
  final tokens = GlassTokens(
    brightness: brightness,
    accent: accentColor,
    reduceTransparency: reduceTransparency,
  );
  const radius = BorderRadius.all(Radius.circular(AppRadius.card));
  final textTheme = buildAppTextTheme(onSurface);

  return ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    fontFamily: 'Inter',
    textTheme: textTheme,
    primaryTextTheme: textTheme,
    visualDensity: VisualDensity.compact,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    iconTheme: IconThemeData(color: onSurfaceVariant, size: AppIconSize.list),
    extensions: [tokens],
    scaffoldBackgroundColor: Colors.transparent,
    canvasColor: scheme.surfaceContainer,
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: GlassPageTransitionsBuilder(),
        TargetPlatform.iOS: GlassPageTransitionsBuilder(),
        TargetPlatform.linux: GlassPageTransitionsBuilder(),
        TargetPlatform.macOS: GlassPageTransitionsBuilder(),
        TargetPlatform.windows: GlassPageTransitionsBuilder(),
      },
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      toolbarHeight: 52,
      titleTextStyle: textTheme.titleLarge?.copyWith(fontSize: 19),
      iconTheme: IconThemeData(color: onSurface, size: 22),
      actionsIconTheme: IconThemeData(color: onSurface, size: 22),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: tokens.cardFill,
      surfaceTintColor: Colors.transparent,
      shadowColor: tokens.shadow,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: tokens.cardBorder),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: scheme.surfaceContainerHigh,
      surfaceTintColor: Colors.transparent,
      elevation: 6,
      shadowColor: tokens.shadow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.sheet),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      titleTextStyle: textTheme.titleLarge,
      contentTextStyle: textTheme.bodyMedium,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: Colors.transparent,
      modalBackgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: scheme.surfaceContainerHigh,
      elevation: 8,
      shadowColor: tokens.shadow,
      textStyle: textTheme.bodyMedium,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(color: scheme.outlineVariant),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: dark ? AppPalette.darkSnack : AppPalette.lightSnack,
      contentTextStyle: textTheme.bodyMedium?.copyWith(
        color: AppPalette.white,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    dividerTheme: DividerThemeData(
      color: dark
          ? AppPalette.white.withValues(alpha: 0.08)
          : AppPalette.black.withValues(alpha: 0.08),
      space: 1,
      thickness: 1,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpace.md,
        vertical: AppSpace.md,
      ),
      fillColor: dark
          ? AppPalette.white.withValues(alpha: 0.05)
          : AppPalette.white.withValues(alpha: 0.6),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: tokens.cardBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: tokens.cardBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: accentColor, width: 1.5),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 64,
      labelTextStyle: WidgetStatePropertyAll(textTheme.labelMedium),
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      indicatorColor: accentColor.withValues(alpha: 0.22),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: _buttonStyle(textTheme).copyWith(
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.sm),
        ),
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? scheme.primaryContainer
              : Colors.transparent,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? scheme.onPrimaryContainer
              : scheme.onSurface,
        ),
      ),
    ),
    chipTheme: ChipThemeData(
      labelStyle: _buttonLabel(textTheme),
      labelPadding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(999),
        side: BorderSide(color: tokens.cardBorder),
      ),
      backgroundColor: Colors.transparent,
    ),
    listTileTheme: ListTileThemeData(
      shape: const RoundedRectangleBorder(borderRadius: radius),
      dense: true,
      minTileHeight: kAppRowHeight,
      minVerticalPadding: AppSpace.xs,
      horizontalTitleGap: AppSpace.md,
      minLeadingWidth: AppIconSize.list,
      contentPadding: const EdgeInsets.symmetric(horizontal: AppSpace.lg),
      iconColor: onSurfaceVariant,
      titleTextStyle: textTheme.bodyLarge,
      subtitleTextStyle: textTheme.bodySmall?.copyWith(
        color: onSurfaceVariant,
      ),
      leadingAndTrailingTextStyle: textTheme.labelMedium,
    ),
    filledButtonTheme: FilledButtonThemeData(style: _buttonStyle(textTheme)),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: _buttonStyle(textTheme),
    ),
    textButtonTheme: TextButtonThemeData(style: _buttonStyle(textTheme)),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        iconSize: 22,
        visualDensity: VisualDensity.compact,
      ),
    ),
    expansionTileTheme: ExpansionTileThemeData(
      tilePadding: const EdgeInsets.symmetric(horizontal: AppSpace.lg),
      iconColor: onSurfaceVariant,
      collapsedIconColor: onSurfaceVariant,
    ),
  );
}

/// The one label style of every button, segment and chip.
TextStyle? _buttonLabel(TextTheme t) =>
    t.labelLarge?.copyWith(fontSize: 14, fontWeight: FontWeight.w600);

/// One box for every button: 40 dp high (grows when a label wraps), 16 dp
/// side padding, 12 dp radius.
ButtonStyle _buttonStyle(TextTheme t) => ButtonStyle(
  minimumSize: const WidgetStatePropertyAll(Size(64, 40)),
  padding: const WidgetStatePropertyAll(
    EdgeInsets.symmetric(horizontal: AppSpace.lg, vertical: AppSpace.sm),
  ),
  shape: WidgetStatePropertyAll(
    RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
  ),
  textStyle: WidgetStatePropertyAll(_buttonLabel(t)),
  iconSize: const WidgetStatePropertyAll(AppIconSize.list),
  visualDensity: VisualDensity.standard,
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
);

Color _deepen(Color c) {
  final hsl = HSLColor.fromColor(c);
  return hsl.withLightness((hsl.lightness * 0.78).clamp(0.0, 1.0)).toColor();
}
