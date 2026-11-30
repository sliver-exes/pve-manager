import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:pve_manager/core/ui/glass_tokens.dart';

/// A real backdrop blur with a translucent tint. Used only on app bars,
/// sheets and dialogs; with "Reduce transparency" it is a solid surface.
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.borderRadius = BorderRadius.zero,
    this.border,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final BoxBorder? border;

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
              border: Border(bottom: BorderSide(color: glass.cardBorder)),
              child: const SizedBox.expand(),
            ),
    );
  }
}

/// Bottom sheet with a blurred, translucent surface and rounded top.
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
  return showModalBottomSheet<T>(
    context: context,
    useRootNavigator: useRootNavigator,
    backgroundColor: Colors.transparent,
    isScrollControlled: isScrollControlled,
    useSafeArea: useSafeArea,
    isDismissible: isDismissible,
    enableDrag: enableDrag,
    builder: (sheetContext) {
      final glass = sheetContext.glass;
      return GlassSurface(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border(top: BorderSide(color: glass.cardBorder)),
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
                    color: Theme.of(
                      sheetContext,
                    ).colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            Flexible(child: builder(sheetContext)),
          ],
        ),
      );
    },
  );
}

/// Dialog over a frosted, blurred scrim.
Future<T?> showGlassDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  return showDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    builder: (dialogContext) {
      final glass = dialogContext.glass;
      final dialog = builder(dialogContext);
      if (glass.reduceTransparency) {
        return dialog;
      }
      return Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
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
