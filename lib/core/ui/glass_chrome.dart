import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:pve_manager/core/ui/glass_tokens.dart';
import 'package:pve_manager/ui/widgets/b_dialog.dart';
import 'package:pve_manager/ui/widgets/b_sheet.dart';

/// Drop-in for [AppBar]: flat, opaque, with a hairline at the bottom.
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
  Size get preferredSize => Size.fromHeight(
    (compact ? compactHeight : kToolbarHeight) +
        (bottom?.preferredSize.height ?? 0),
  );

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
      backgroundColor: backgroundColor ?? glass.bgTop,
      systemOverlayStyle: backgroundColor != null
          ? null
          : (glass.dark
                    ? SystemUiOverlayStyle.light
                    : SystemUiOverlayStyle.dark)
                .copyWith(statusBarColor: Colors.transparent),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      shape: Border(bottom: BorderSide(color: glass.cardBorder)),
    );
  }
}

/// Bottom sheet: solid surface, 12 dp top radius, hairline border, optional
/// drag handle, over a plain scrim (no blur). See `showBSheet`.
Future<T?> showGlassSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool showDragHandle = false,
  bool useRootNavigator = false,
  bool isScrollControlled = false,
  bool useSafeArea = false,
  bool isDismissible = true,
  bool enableDrag = true,
}) => showBSheet<T>(
  context: context,
  builder: builder,
  showDragHandle: showDragHandle,
  useRootNavigator: useRootNavigator,
  isScrollControlled: isScrollControlled,
  useSafeArea: useSafeArea,
  isDismissible: isDismissible,
  enableDrag: enableDrag,
  barrierColor: context.glass.scrim,
  surfaceKey: const Key('glassSheetSurface'),
);

/// Dialog: themed solid surface over a plain scrim, 150 ms fade in. See
/// `showBDialog`.
Future<T?> showGlassDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) => showBDialog<T>(
  context: context,
  builder: builder,
  barrierDismissible: barrierDismissible,
  barrierColor: context.glass.scrim,
);
