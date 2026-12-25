import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:pve_manager/ui/b_theme_extensions.dart';
import 'package:pve_manager/ui/tokens.dart';
import 'package:pve_manager/ui/transitions.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

/// Moves [fg] toward black or white until it reaches [min]:1 on [bg].
Color _ensure(Color fg, Color bg, double min) {
  if (_contrast(fg, bg) >= min) {
    return fg;
  }
  final target = bg.computeLuminance() > 0.4
      ? const Color(0xff000000)
      : const Color(0xffffffff);
  for (var t = 0.05; t <= 1.0; t += 0.05) {
    final c = Color.lerp(fg, target, t)!;
    if (_contrast(c, bg) >= min) {
      return c;
    }
  }
  return target;
}

/// Label colour on an accent fill: the dark ink or white, whichever reads.
Color onAccentFor(Color accent) {
  const ink = AppAccent.ink;
  const white = Color(0xffffffff);
  return _contrast(ink, accent) >= _contrast(white, accent) ? ink : white;
}

/// Builds the theme of direction B: Material 3 underneath, flat dark surfaces,
/// hairlines, mono labels. [extensions] lets the caller add its own theme
/// extensions (the legacy glass tokens). Never call this from `build`: use
/// [BThemeCache].
ThemeData buildBTheme({
  required Brightness brightness,
  required Color accent,
  ColorScheme? dynamicScheme,
  List<ThemeExtension<dynamic>> extensions = const [],
}) {
  final p = BPalette.of(brightness);
  final dark = brightness == Brightness.dark;
  final isDynamic = dynamicScheme != null;
  // The accent must read on the page (4.5:1) and carry its own label.
  final primary = isDynamic
      ? dynamicScheme.primary
      : _ensure(
          dark ? accent : _deepen(accent),
          p.bg,
          4.5,
        );
  final onPrimary = isDynamic ? dynamicScheme.onPrimary : onAccentFor(primary);
  final soft = Color.alphaBlend(primary.withValues(alpha: 0.14), p.bg);
  final scheme =
      ColorScheme.fromSeed(
        seedColor: primary,
        brightness: brightness,
      ).copyWith(
        primary: primary,
        onPrimary: onPrimary,
        primaryContainer: soft,
        onPrimaryContainer: _ensure(primary, soft, 4.5),
        secondaryContainer: p.surf2,
        onSecondaryContainer: p.fg,
        surface: p.bg,
        onSurface: p.fg,
        onSurfaceVariant: p.fg2,
        surfaceTint: Colors.transparent,
        surfaceContainerLowest: p.bg,
        surfaceContainerLow: p.surf,
        surfaceContainer: p.surf,
        surfaceContainerHigh: p.surf,
        surfaceContainerHighest: p.surf2,
        outline: p.fg3,
        outlineVariant: p.line,
        error: p.bad,
        onError: dark ? const Color(0xff1a0504) : const Color(0xffffffff),
        errorContainer: Color.alphaBlend(p.bad.withValues(alpha: 0.14), p.bg),
        onErrorContainer: p.fg,
        inverseSurface: p.fg,
        onInverseSurface: p.bg,
        shadow: Colors.transparent,
      );

  final colors = BColors(p: p, accent: primary, onAccent: onPrimary);
  final status = StatusColors(ok: p.ok, warn: p.warn, bad: p.bad);
  final charts = ChartColors(
    series1: dark ? AppAccent.chart1 : AppAccent.chart1Light,
    series2: dark ? AppAccent.chart2 : AppAccent.chart2Light,
  );
  final textTheme = buildBTextTheme(p.fg);
  final hairline = BorderSide(color: p.line);
  const r8 = BorderRadius.all(Radius.circular(AppRadius.md));
  const noSplash = NoSplash.splashFactory;

  ButtonStyle button({
    Color? bg,
    Color? fg,
    BorderSide? side,
  }) => ButtonStyle(
    minimumSize: const WidgetStatePropertyAll(Size(64, kBButtonHeight)),
    padding: const WidgetStatePropertyAll(
      EdgeInsets.symmetric(horizontal: AppSpace.md, vertical: AppSpace.sm),
    ),
    shape: const WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: r8)),
    textStyle: WidgetStatePropertyAll(textTheme.labelLarge),
    iconSize: const WidgetStatePropertyAll(18),
    elevation: const WidgetStatePropertyAll(0),
    shadowColor: const WidgetStatePropertyAll(Colors.transparent),
    surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
    splashFactory: noSplash,
    overlayColor: WidgetStatePropertyAll(p.surf2.withValues(alpha: 0.5)),
    visualDensity: VisualDensity.standard,
    tapTargetSize: MaterialTapTargetSize.padded,
    backgroundColor: WidgetStateProperty.resolveWith(
      (s) => s.contains(WidgetState.disabled)
          ? (bg == null ? null : p.surf2)
          : bg,
    ),
    foregroundColor: WidgetStateProperty.resolveWith(
      (s) => s.contains(WidgetState.disabled) ? p.fg3Text : fg,
    ),
    side: side == null
        ? null
        : WidgetStatePropertyAll(side),
  );

  return ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    brightness: brightness,
    fontFamily: kSansFamily,
    textTheme: textTheme,
    primaryTextTheme: textTheme,
    visualDensity: VisualDensity.compact,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    splashFactory: noSplash,
    splashColor: Colors.transparent,
    highlightColor: p.surf2,
    hoverColor: p.surf2.withValues(alpha: 0.5),
    hintColor: p.fg3Text,
    scaffoldBackgroundColor: p.bg,
    canvasColor: p.surf,
    cardColor: p.surf,
    dividerColor: p.line,
    iconTheme: IconThemeData(color: p.fg2, size: 20),
    extensions: [colors, status, charts, ...extensions],
    pageTransitionsTheme: kBPageTransitions,
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: primary,
      selectionColor: primary.withValues(alpha: 0.28),
      selectionHandleColor: primary,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: p.bg,
      foregroundColor: p.fg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      toolbarHeight: 52,
      titleTextStyle: textTheme.titleLarge,
      iconTheme: IconThemeData(color: p.fg, size: 22),
      actionsIconTheme: IconThemeData(color: p.fg, size: 22),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: p.surf,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.transparent,
      clipBehavior: Clip.none,
      shape: RoundedRectangleBorder(borderRadius: r8, side: hairline),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: p.surf,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shadowColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.sheet),
        side: hairline,
      ),
      titleTextStyle: textTheme.titleLarge,
      contentTextStyle: textTheme.bodyMedium,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.surf,
      modalBackgroundColor: p.surf,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shadowColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppRadius.sheet),
        ),
        side: hairline,
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: p.surf,
      elevation: 0,
      shadowColor: Colors.transparent,
      textStyle: textTheme.bodyMedium,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: r8, side: hairline),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: p.fg,
      contentTextStyle: textTheme.bodyMedium?.copyWith(color: p.bg),
      actionTextColor: p.bg,
      elevation: 0,
      shape: const RoundedRectangleBorder(borderRadius: r8),
    ),
    dividerTheme: DividerThemeData(color: p.line, space: 1, thickness: 1),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      isDense: true,
      fillColor: p.surf,
      hintStyle: textTheme.bodyMedium?.copyWith(color: p.fg3Text),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpace.md,
        vertical: 11,
      ),
      border: OutlineInputBorder(borderRadius: r8, borderSide: hairline),
      enabledBorder: OutlineInputBorder(borderRadius: r8, borderSide: hairline),
      disabledBorder: OutlineInputBorder(
        borderRadius: r8,
        borderSide: BorderSide(color: p.line.withValues(alpha: 0.6)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: r8,
        borderSide: BorderSide(color: primary, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: r8,
        borderSide: BorderSide(color: p.bad),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: r8,
        borderSide: BorderSide(color: p.bad, width: 1.5),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: kBNavHeight,
      backgroundColor: p.bg,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.transparent,
      elevation: 0,
      indicatorColor: Colors.transparent,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => textTheme.labelSmall?.copyWith(
          fontSize: 10.5,
          color: s.contains(WidgetState.selected) ? p.fg : p.fg3Text,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(
          size: 22,
          color: s.contains(WidgetState.selected) ? primary : p.fg3Text,
        ),
      ),
    ),
    tabBarTheme: TabBarThemeData(
      indicatorSize: TabBarIndicatorSize.label,
      indicatorColor: primary,
      dividerColor: p.line,
      labelColor: p.fg,
      unselectedLabelColor: p.fg3Text,
      labelStyle: textTheme.labelSmall?.copyWith(fontSize: 12),
      unselectedLabelStyle: textTheme.labelSmall?.copyWith(fontSize: 12),
      splashFactory: noSplash,
      overlayColor: WidgetStatePropertyAll(p.surf2),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: button(side: hairline).copyWith(
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.sm),
        ),
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? soft : Colors.transparent,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? scheme.onPrimaryContainer
              : p.fg,
        ),
      ),
    ),
    chipTheme: ChipThemeData(
      // One label style for every button, segment and chip (polish audit).
      labelStyle: textTheme.labelLarge?.copyWith(color: p.fg),
      labelPadding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.chip),
        side: hairline,
      ),
      backgroundColor: Colors.transparent,
      selectedColor: soft,
      side: hairline,
    ),
    listTileTheme: ListTileThemeData(
      shape: const RoundedRectangleBorder(),
      dense: true,
      minTileHeight: kBRowHeight,
      minVerticalPadding: AppSpace.sm,
      horizontalTitleGap: AppSpace.md,
      minLeadingWidth: 20,
      contentPadding: const EdgeInsets.symmetric(horizontal: AppSpace.lg),
      iconColor: p.fg2,
      textColor: p.fg,
      selectedTileColor: soft,
      titleTextStyle: textTheme.titleMedium,
      subtitleTextStyle: textTheme.bodySmall?.copyWith(color: p.fg3Text),
      leadingAndTrailingTextStyle: textTheme.labelMedium?.copyWith(
        color: p.fg2,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: button(bg: p.fg, fg: p.bg),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: button(fg: p.fg, side: hairline),
    ),
    textButtonTheme: TextButtonThemeData(style: button(fg: p.fg)),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        iconSize: 22,
        visualDensity: VisualDensity.compact,
        splashFactory: noSplash,
        highlightColor: p.surf2,
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? onPrimary : p.fg2,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? primary : p.surf2,
      ),
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? primary : p.fg3,
      ),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: primary,
      inactiveTrackColor: p.track,
      thumbColor: primary,
      overlayColor: primary.withValues(alpha: 0.12),
      trackHeight: 3,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: primary,
      linearTrackColor: p.track,
      circularTrackColor: Colors.transparent,
    ),
    expansionTileTheme: ExpansionTileThemeData(
      tilePadding: const EdgeInsets.symmetric(horizontal: AppSpace.lg),
      iconColor: p.fg2,
      collapsedIconColor: p.fg2,
      shape: const Border(),
      collapsedShape: const Border(),
    ),
  );
}

/// The type scale of direction B (Inter; labelSmall in JetBrains Mono).
TextTheme buildBTextTheme(Color onSurface) {
  TextStyle s(double size, double h, FontWeight w, {double ls = 0}) =>
      TextStyle(
        fontFamily: kSansFamily,
        fontSize: size,
        height: h / size,
        fontWeight: w,
        letterSpacing: ls,
        color: onSurface,
      );
  return TextTheme(
    displayLarge: s(32, 38, FontWeight.w600, ls: -0.64),
    displayMedium: s(28, 34, FontWeight.w600, ls: -0.56),
    displaySmall: s(26, 30, FontWeight.w600, ls: -0.52),
    headlineLarge: s(26, 30, FontWeight.w600, ls: -0.52),
    headlineMedium: s(24, 28, FontWeight.w600, ls: -0.48),
    headlineSmall: s(20, 26, FontWeight.w600, ls: -0.2),
    titleLarge: s(17, 24, FontWeight.w600, ls: -0.17),
    titleMedium: s(14.5, 20, FontWeight.w600),
    titleSmall: s(13, 18, FontWeight.w600),
    bodyLarge: s(14.5, 21, FontWeight.w400),
    bodyMedium: s(13.5, 19, FontWeight.w400),
    bodySmall: s(12, 16, FontWeight.w400),
    labelLarge: s(13.5, 18, FontWeight.w600),
    labelMedium: s(12, 16, FontWeight.w500),
    labelSmall: s(11, 14, FontWeight.w600, ls: 0.44)
        .copyWith(fontFamily: kMonoFamily),
  );
}

Color _deepen(Color c) {
  final hsl = HSLColor.fromColor(c);
  return hsl.withLightness((hsl.lightness * 0.78).clamp(0.0, 1.0)).toColor();
}

/// Keeps one [ThemeData] per key. A theme is built once and handed out
/// again, so a preference change that does not touch the theme leaves
/// `identical(Theme.of(context), before)` true and rebuilds nothing.
class BThemeCache {
  BThemeCache();

  static final BThemeCache instance = BThemeCache();

  final Map<Object, ThemeData> _themes = {};

  int get length => _themes.length;

  ThemeData putIfAbsent(Object key, ThemeData Function() build) {
    final hit = _themes[key];
    if (hit != null) {
      return hit;
    }
    if (_themes.length >= 24) {
      _themes.clear();
    }
    return _themes[key] = build();
  }

  void clear() => _themes.clear();
}
