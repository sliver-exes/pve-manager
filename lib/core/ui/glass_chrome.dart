import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:pve_manager/core/theme/app_tokens.dart';
import 'package:pve_manager/core/ui/glass_tokens.dart';

/// A real backdrop blur with a translucent tint. Used only on app bars,
/// sheets and dialogs; with "Reduce transparency" it is a solid surface.
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.borderRadius = BorderRadius.zero,
    this.border,
    this.blur = true,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final BoxBorder? border;

  /// False draws a near-opaque fill with no backdrop blur. A blur over
  /// scrolling content re-runs every frame, so only modals use it.
  final bool blur;

  @override
  Widget build(BuildContext context) {
    final glass = context.glass;
    final decorated = DecoratedBox(
      decoration: BoxDecoration(
        color: glass.chromeFill,
        borderRadius: borderRadius,
        border: border,
      ),
      child: child,
    );
    if (glass.reduceTransparency) {
      return ClipRRect(borderRadius: borderRadius, child: decorated);
    }
    if (!blur) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: (glass.dark
                  ? AppPalette.darkSolidChrome
                  : AppPalette.lightSolidChrome)
              .withValues(alpha: 0.94),
          borderRadius: borderRadius,
          border: border,
        ),
        child: child,
      );
    }
    return ClipRRect(
      borderRadius: borderRadius,
      child: BackdropFilter(
        filter: ImageFilter.blur(
          sigmaX: glass.blurSigma,
          sigmaY: glass.blurSigma,
        ),
        child: decorated,
      ),
    );
  }
}

/// Drop-in for [AppBar]: translucent, blurred, with a hairline at the bottom.
class GlassAppBar extends StatelessWidget implements PreferredSizeWidget {
  const GlassAppBar({
    super.key,
    this.title,
    this.actions,
    this.leading,
    this.automaticallyImplyLeading = true,
    this.centerTitle = false,
    this.bottom,
    this.backgroundColor,
    this.compact = false,
  });

  /// Slim bar for a detail pane that sits under another app bar (landscape
  /// master-detail), so two toolbars do not eat the screen.
  final bool compact;

  static const double compactHeight = 44;

  final Widget? title;
  final List<Widget>? actions;
  final Widget? leading;
  final bool automaticallyImplyLeading;
  final bool centerTitle;
  final PreferredSizeWidget? bottom;

  /// Opaque override (the terminal screen keeps its own background).
  final Color? backgroundColor;

  @override
  Size get preferredSize =>
      Size.fromHeight(
    (compact ? compactHeight : kToolbarHeight) + (bottom?.preferredSize.height ?? 0));

  @override
  Widget build(BuildContext context) {
    final glass = context.glass;
    return AppBar(
      toolbarHeight: compact ? compactHeight : null,
      title: title,
      actions: actions,
      leading: leading,
      automaticallyImplyLeading: automaticallyImplyLeading,
      centerTitle: centerTitle,
      bottom: bottom,
      backgroundColor: backgroundColor ?? Colors.transparent,
      // A transparent bar can't infer icon colour: follow the theme so the
      // clock and icons stay readable on light pages. An opaque override
      // (terminal) keeps the framework default.
      systemOverlayStyle: backgroundColor != null
          ? null
          : (glass.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
                .copyWith(statusBarColor: Colors.transparent),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      flexibleSpace: backgroundColor != null
          ? null
          : GlassSurface(
              blur: false,
              border: Border(bottom: BorderSide(color: glass.cardBorder)),
              child: const SizedBox.expand(),
            ),
    );
  }
}

/// Modal sheet route whose barrier is a frosted blur plus a scrim.
class _GlassSheetRoute<T> extends ModalBottomSheetRoute<T> {
  _GlassSheetRoute({
    required super.builder,
    required super.capturedThemes,
    required super.isScrollControlled,
    required super.barrierLabel,
    required super.barrierOnTapHint,
    required super.modalBarrierColor,
    required super.isDismissible,
    required super.enableDrag,
    required super.useSafeArea,
    required this.sigma,
  });

  final double sigma;

  @override
  Widget buildModalBarrier() {
    final barrier = super.buildModalBarrier();
    if (sigma <= 0) return barrier;
    return Stack(
      fit: StackFit.expand,
      children: [
        IgnorePointer(
          child: AnimatedBuilder(
            animation: animation!,
            builder: (_, _) {
              final s = sigma * animation!.value.clamp(0.0, 1.0);
              return BackdropFilter(
                filter: ImageFilter.blur(sigmaX: s, sigmaY: s),
                child: const SizedBox.expand(),
              );
            },
          ),
        ),
        barrier,
      ],
    );
  }
}

/// Bottom sheet: opaque solid surface (28 dp top radius, drag handle, subtle
/// top border) over a frosted, blurred backdrop with a scrim.
Future<T?> showGlassSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool showDragHandle = false,
  bool useRootNavigator = false,
  bool isScrollControlled = false,
  bool useSafeArea = false,
  bool isDismissible = true,
  bool enableDrag = true,
}) {
  final navigator = Navigator.of(context, rootNavigator: useRootNavigator);
  final glass = context.glass;
  final loc = MaterialLocalizations.of(context);
  return navigator.push(
    _GlassSheetRoute<T>(
      capturedThemes: InheritedTheme.capture(
        from: context,
        to: navigator.context,
      ),
      isScrollControlled: isScrollControlled,
      barrierLabel: loc.scrimLabel,
      barrierOnTapHint: loc.scrimOnTapHint(loc.bottomSheetLabel),
      modalBarrierColor: glass.scrim,
      isDismissible: isDismissible,
      enableDrag: enableDrag,
      useSafeArea: useSafeArea,
      sigma: glass.reduceTransparency ? 0 : glass.overlayBlurSigma,
      builder: (sheetContext) {
        final scheme = Theme.of(sheetContext).colorScheme;
        return Material(
          key: const Key('glassSheetSurface'),
          color: scheme.surfaceContainerHigh,
          elevation: 0,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(28),
            ),
            side: BorderSide(color: scheme.outlineVariant),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showDragHandle)
                Padding(
                  padding: const EdgeInsets.only(top: 10, bottom: 6),
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: scheme.onSurfaceVariant.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              Flexible(child: builder(sheetContext)),
            ],
          ),
        );
      },
    ),
  );
}

/// Dialog: opaque themed surface over a frosted, blurred scrim.
Future<T?> showGlassDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  final glass = context.glass;
  return showDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierColor: glass.scrim,
    builder: (dialogContext) {
      final dialog = builder(dialogContext);
      if (glass.reduceTransparency) {
        return dialog;
      }
      final sigma = glass.overlayBlurSigma;
      return Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
                child: const SizedBox.expand(),
              ),
            ),
          ),
          dialog,
        ],
      );
    },
  );
}
