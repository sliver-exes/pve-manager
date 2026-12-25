import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:pve_manager/ui/b_theme_extensions.dart';

/// App bar of design B: flat, opaque, with a 1 px hairline at the bottom. It
/// wraps [AppBar] so back navigation, semantics and predictive back keep
/// working; the colours come from the theme tokens.
class BAppBar extends StatelessWidget implements PreferredSizeWidget {
  const BAppBar({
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
    final b = context.b;
    final dark = Theme.brightnessOf(context) == Brightness.dark;
    return AppBar(
      toolbarHeight: compact ? compactHeight : null,
      title: title,
      actions: actions,
      leading: leading,
      automaticallyImplyLeading: automaticallyImplyLeading,
      centerTitle: centerTitle,
      bottom: bottom,
      backgroundColor: backgroundColor ?? b.bg,
      systemOverlayStyle: backgroundColor != null
          ? null
          : (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
                .copyWith(statusBarColor: Colors.transparent),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      shape: Border(bottom: BorderSide(color: b.line)),
    );
  }
}
